import CDeckProcess
import Darwin
import Foundation

// All reads, key writes and prompt detection run in order on the same queue.
// Closing the launcher window has no effect on the terminal or its log.
final class TerminalSession: @unchecked Sendable {
    typealias InputHandler = @MainActor (InputRequest?) -> Void
    private let io = DispatchQueue(label: "RunDeck.terminal", qos: .userInitiated)
    private let source: DispatchSourceRead
    private let master: Int32
    private let log: FileHandle
    private let decoder = TerminalDecoder()
    private let onInput: InputHandler
    private var transcriptTail = Data()
    private var request: InputRequest?
    private var pending: DispatchWorkItem?
    private var closed = false
    private var writeError: String?

    init(master: Int32, log: FileHandle, onInput: @escaping InputHandler) {
        self.master = master
        self.log = log
        self.onInput = onInput
        source = DispatchSource.makeReadSource(fileDescriptor: master, queue: io)
        source.setEventHandler { [weak self] in self?.drain() }
        source.setCancelHandler { close(master) }
        source.resume()
    }

    deinit { source.cancel() }

    private func drain() {
        guard !closed else { return }
        var buffer = [UInt8](repeating: 0, count: 32 * 1024)
        var total = 0
        while total < 512 * 1024 {
            let count = Darwin.read(master, &buffer, buffer.count)
            if count < 0 && errno == EINTR { continue }
            if count < 0 && (errno == EWOULDBLOCK || errno == EAGAIN) { break }
            if count <= 0 {
                closeTerminal()
                break
            }
            total += count
            let transcript = decoder.consume(Data(buffer.prefix(count)))
            if !transcript.isEmpty {
                if writeError == nil {
                    do { try log.write(contentsOf: transcript) }
                    catch { writeError = error.localizedDescription }
                }
                transcriptTail.append(transcript.suffix(2048))
                if transcriptTail.count > 2048 { transcriptTail = Data(transcriptTail.suffix(2048)) }
            }
        }
        if total > 0 && !closed { checkInput() }
    }

    private func closeTerminal() {
        guard !closed else { return }
        closed = true
        pending?.cancel()
        publish(nil)
        source.cancel()
    }

    func finish(_ completed: @escaping @MainActor (String?) -> Void) {
        io.async { [self] in
            // Drain the kernel's pending output even if waitpid won the race.
            drain()
            closeTerminal()
            try? log.close()
            let failure = writeError
            DispatchQueue.main.async { completed(failure) }
        }
    }

    private func publish(_ next: InputRequest?) {
        guard next != request else { return }
        request = next
        DispatchQueue.main.async { [onInput] in onInput(next) }
    }

    private func checkInput() {
        pending?.cancel()
        if let screen = decoder.screen {
            if screen.lines.contains(where: { !$0.text.isEmpty }) {
                publish(.menu(screen))
            }
            return
        }
        if request?.isMenu == true { publish(nil) }
        let work = DispatchWorkItem { [weak self] in
            guard let self, !closed, decoder.screen == nil else { return }
            let text = LogReader.clean(String(decoding: transcriptTail, as: UTF8.self))
            if Self.isExitPrompt(text) {
                writeLine("")
                return
            }
            publish(Self.detectPrompt(text, mode: rd_terminal_mode(master)))
        }
        pending = work
        io.asyncAfter(deadline: .now() + .milliseconds(450), execute: work)
    }

    static func isExitPrompt(_ text: String) -> Bool {
        // A script can print the exit prompt on its own line before calling read.
        let tail = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let line = tail.components(separatedBy: .newlines).last ?? ""
        let prompt = #"(?i)^\s*Enter\s*키를\s+누르면\s+종료합니다[.…:：]*$"#
        return line.range(of: prompt, options: .regularExpression) != nil
    }

    static func detectPrompt(_ text: String, mode: Int32) -> InputRequest? {
        let tail = text.trimmingCharacters(in: .whitespaces)
        let line = tail.components(separatedBy: .newlines).last ?? ""
        let hidden = mode & 2 != 0
        if mode & 1 != 0 { return .keys }
        if hidden { return .line(secure: true) }
        guard !line.isEmpty, line.count < 512 else { return nil }
        if line.range(of: #"(?i)(password|passphrase|비밀번호|암호|token|토큰|secret|api key)"#, options: .regularExpression) != nil {
            return .line(secure: true)
        }
        let prompt = #"(?i)([:：?？>]\s*|\b(?:yes/no|y/n|n/y)\b[\]) ]*|(?:선택|입력)(?:하세요|해\s*주세요)?[\s.]*|\bpress (?:enter|return|any key).*)$"#
        return line.range(of: prompt, options: .regularExpression) == nil ? nil : .line(secure: false)
    }

    func send(_ key: TerminalKey) {
        io.async { [self] in
            guard !closed else { return }
            if case .eof = key {
                writeInput("\u{4}")
                return
            }
            guard request?.isMenu == true || request == .keys else { return }
            writeInput(key.sequence(application: decoder.applicationKeys))
        }
    }

    func sendLine(_ text: String) {
        io.async { [self] in
            guard !closed, request?.isMenu != true, request != .keys else { return }
            pending?.cancel()
            let hidden = request == .line(secure: true) || (rd_terminal_mode(master) & 2 != 0)
            writeLine(text, hidden: hidden)
        }
    }

    private func writeLine(_ text: String, hidden: Bool = false) {
        guard writeInput(text + "\r", hidden: hidden) else { return }
        transcriptTail = Data()
        publish(nil)
    }

    @discardableResult
    private func writeInput(_ text: String, hidden: Bool = false) -> Bool {
        let result = text.utf8CString.withUnsafeBufferPointer { bytes in
            if hidden { return rd_write_hidden(master, bytes.baseAddress, bytes.count - 1) }
            return Darwin.write(master, bytes.baseAddress, bytes.count - 1)
        }
        guard result == text.utf8.count else {
            writeError = localized("Couldn’t send input to the terminal.")
            return false
        }
        return true
    }
}
