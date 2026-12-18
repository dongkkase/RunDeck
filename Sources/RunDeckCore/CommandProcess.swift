import CDeckProcess
import Darwin
import Foundation

enum LaunchFailure: LocalizedError {
    case invalid(String)
    case system(Int32)

    var errorDescription: String? {
        switch self {
        case .invalid(let reason): reason
        case .system(let code): String(cString: strerror(code))
        }
    }
}

@MainActor
final class CommandProcess {
    private let pid: pid_t
    let terminal: TerminalSession?
    private var reaped = false
    private(set) var stopping = false

    init(command: DeckCommand, output: FileHandle, onInput: @escaping TerminalSession.InputHandler) throws {
        if let problem = command.validationError { throw LaunchFailure.invalid(problem) }
        var environment = ProcessInfo.processInfo.environment
        let searchPaths = ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"]
        var paths = (environment["PATH"] ?? "").split(separator: ":").map(String.init)
        for path in searchPaths where !paths.contains(path) { paths.append(path) }
        environment["PATH"] = paths.joined(separator: ":")
        environment["PWD"] = command.path
        environment["SHELL"] = command.shell.executable
        environment["PYTHONUNBUFFERED"] = "1"
        environment["NO_COLOR"] = "1"
        if environment["LANG"] == nil { environment["LANG"] = "en_US.UTF-8" }

        var master: Int32 = -1
        var slave: Int32 = -1
        var terminalLog: FileHandle?
        defer {
            if master >= 0 { close(master) }
            if slave >= 0 { close(slave) }
        }
        if command.usesTerminal {
            let result = rd_open_terminal(&master, &slave, UInt16(TerminalDecoder.rows), UInt16(TerminalDecoder.columns))
            guard result == 0 else { throw LaunchFailure.system(result) }
            let logFD = fcntl(output.fileDescriptor, F_DUPFD_CLOEXEC, 3)
            guard logFD >= 0 else { throw LaunchFailure.system(errno) }
            terminalLog = FileHandle(fileDescriptor: logFD, closeOnDealloc: true)
            environment["TERM"] = "xterm-256color"
            environment["LC_CTYPE"] = "en_US.UTF-8"
            environment.removeValue(forKey: "LINES")
            environment.removeValue(forKey: "COLUMNS")
        }
        let entries = environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer { entries.forEach { free($0) } }
        var child: pid_t = 0
        let error = rd_spawn(&child, command.shell.executable, command.shell.flags,
                             command.script, command.path, output.fileDescriptor, slave, entries)
        guard error == 0 else { throw LaunchFailure.system(error) }
        pid = child
        if let terminalLog {
            terminal = TerminalSession(master: master, log: terminalLog, onInput: onInput)
            master = -1
        } else {
            terminal = nil
        }
    }

    func monitor(_ finished: @escaping @MainActor (Int32?, Int32?, String?) -> Void) {
        let child = pid
        DispatchQueue.global(qos: .utility).async {
            let error = rd_wait_for_exit(child)
            DispatchQueue.main.async {
                self.reaped = true
                if self.stopping && error == 0 {
                    // The shell can exit before a child that ignores SIGTERM.
                    kill(-child, SIGKILL)
                }
                var code: Int32 = -1
                var signal: Int32 = 0
                let result = rd_reap(child, &code, &signal)
                let message = result == 0 ? nil : LaunchFailure.system(result).localizedDescription
                let exitCode = code >= 0 ? code : nil
                let signalNumber = signal > 0 ? signal : nil
                if let terminal = self.terminal {
                    terminal.finish { failure in finished(exitCode, signalNumber, message ?? failure) }
                } else {
                    finished(exitCode, signalNumber, message)
                }
            }
        }
    }

    func stop() {
        guard !stopping, !reaped else { return }
        stopping = true
        kill(-pid, SIGTERM)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self, !self.reaped else { return }
            kill(-self.pid, SIGKILL)
        }
    }
}
