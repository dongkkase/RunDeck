import Foundation

public enum Shell: String, Codable, CaseIterable, Sendable {
    case zsh
    case bash
    case zshInteractive

    public static var preferred: Shell {
        ProcessInfo.processInfo.environment["SHELL"] == "/bin/bash" ? .bash : .zsh
    }

    public var displayName: String {
        switch self {
        case .zsh: "zsh"
        case .bash: "bash"
        case .zshInteractive: "zsh (.zshrc)"
        }
    }

    var executable: String { self == .bash ? "/bin/bash" : "/bin/zsh" }
    var flags: String { self == .zshInteractive ? "-lic" : "-lc" }
}

public struct DeckCommand: Codable, Identifiable, Equatable, Sendable {
    public var id = UUID()
    public var groupID: UUID?
    public var name: String
    public var directory: String
    public var script: String
    public var shell: Shell
    private var baseIcon: CommandIcon = .terminal
    private var iconVariant: String?
    public var icon: CommandIcon {
        get { iconVariant.flatMap(CommandIcon.init(rawValue:)) ?? baseIcon }
        set {
            baseIcon = newValue.isOriginal ? newValue : .terminal
            iconVariant = newValue.isOriginal ? nil : newValue.rawValue
        }
    }
    public var iconTint: IconTint?
    public var customIconID: UUID?
    public var subIcon: IconBadge?
    public var pinned: Bool
    public var confirm: Bool
    // nil keeps older libraries in automatic mode.
    public var terminalInput: Bool?

    private enum CodingKeys: String, CodingKey {
        case id, groupID, name, directory, script, shell, customIconID, pinned, confirm, terminalInput
        case baseIcon = "icon"
        case iconVariant, iconTint, subIcon
    }

    public init(name: String = "", directory: String = "~", script: String = "",
                shell: Shell = .preferred, icon: CommandIcon = .terminal,
                pinned: Bool = false, confirm: Bool = false) {
        self.name = name
        self.directory = directory
        self.script = script
        self.shell = shell
        self.pinned = pinned
        self.confirm = confirm
        self.icon = icon
    }

    public var path: String { (directory as NSString).expandingTildeInPath }
    public var shortPath: String { (path as NSString).abbreviatingWithTildeInPath }

    public var usesTerminal: Bool {
        if let terminalInput { return terminalInput }
        return Self.interactiveScript.firstMatch(in: script, range: NSRange(script.startIndex..., in: script)) != nil
    }

    private static let interactiveScript = try! NSRegularExpression(
        pattern: #"(?i)\.(?:command|sh|bash|zsh|py)(?=["'\s;&|)]|$)|(?:^|[\s;&|])(?:read|select)\s|\b(?:input|getpass)\s*\("#
    )

    public var project: String {
        if shortPath == "~" { return localized("Home") }
        return (path as NSString).lastPathComponent
    }

    public var validationError: String? {
        let spaces = CharacterSet.whitespacesAndNewlines
        if name.trimmingCharacters(in: spaces).isEmpty { return localized("Enter a command name.") }
        if script.trimmingCharacters(in: spaces).isEmpty { return localized("Enter a command to run.") }
        if [script, directory, name].contains(where: { $0.utf8.contains(0) }) {
            return localized("The input contains an unsupported character.")
        }
        if !path.hasPrefix("/") { return localized("Start the working directory path with / or ~/.") }
        var isFolder = ObjCBool(false)
        if !FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) || !isFolder.boolValue {
            return localized("Working directory not found. \(directory)")
        }
        return nil
    }

    public func matches(_ search: String, groupName: String? = nil) -> Bool {
        let fields = [name, directory, path, script, shell.displayName, project, groupName ?? ""]
        return search.split(whereSeparator: { $0.isWhitespace }).allSatisfy { word in
            fields.contains { $0.localizedStandardContains(String(word)) }
        }
    }

    public static func forFile(_ url: URL) -> DeckCommand? {
        let name = url.deletingPathExtension().lastPathComponent
        let directory = url.deletingLastPathComponent().path
        // A relative path starting with ./ also handles filenames beginning with a dash.
        let argument = "'./" + url.lastPathComponent.replacingOccurrences(of: "'", with: "'\\''") + "'"
        switch url.pathExtension.lowercased() {
        case "py", "pyw":
            return DeckCommand(name: name, directory: directory, script: "python3 \(argument)", icon: .python)
        case "app":
            return DeckCommand(name: name, directory: directory, script: "open \(argument)", icon: .app)
        case "sh", "command", "bash", "zsh":
            let interpreter = url.pathExtension.lowercased() == "zsh" ? "zsh" : "bash"
            let script = FileManager.default.isExecutableFile(atPath: url.path) ? argument : "\(interpreter) \(argument)"
            return DeckCommand(name: name, directory: directory, script: script, confirm: true)
        default:
            guard FileManager.default.isExecutableFile(atPath: url.path) else { return nil }
            return DeckCommand(name: name, directory: directory, script: argument, confirm: true)
        }
    }

    public static var starters: [DeckCommand] {
        [
            DeckCommand(name: localized("Mac System Info"), script: "sw_vers && uname -m && uptime", icon: .mac, pinned: true),
            DeckCommand(name: localized("Apple Devices"), script: "xcrun xctrace list devices", icon: .phone),
            DeckCommand(name: localized("Xcode Version"), script: "xcodebuild -version && xcode-select -p", icon: .build),
            DeckCommand(name: localized("Python Environment"), script: "python3 -c 'import sys; print(sys.executable); print(sys.version)'", icon: .python),
            DeckCommand(name: localized("Free Disk Space"), script: "df -h /", icon: .server)
        ]
    }
}

public enum RunStatus: String, Codable, Sendable {
    case running, succeeded, failed, stopped, interrupted

    public var title: String {
        switch self {
        case .running: localized("Running")
        case .succeeded: localized("Succeeded")
        case .failed: localized("Failed")
        case .stopped: localized("Stopped")
        case .interrupted: localized("Interrupted")
        }
    }

    public var isFailure: Bool { self == .failed || self == .interrupted }
}

public struct RunRecord: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let command: DeckCommand
    public let groupName: String?
    public let startedAt: Date
    public var endedAt: Date?
    public var status: RunStatus
    public var exitCode: Int32?
    public var signal: Int32?
    public var detail: String?
    public var unread: Bool

    public init(command: DeckCommand, groupName: String? = nil, startedAt: Date = Date()) {
        self.id = UUID()
        self.command = command
        self.groupName = groupName
        self.startedAt = startedAt
        self.status = .running
        self.unread = false
    }

    public var startTimeText: String {
        startedAt.formatted(.dateTime.month().day().hour().minute().second().locale(AppLanguage.current.locale))
    }

    public var resultText: String {
        if let signal { return localized("Signal \(Int(signal))") }
        if let exitCode { return localized("Exit code \(Int(exitCode))") }
        return status.title
    }

    public func duration(at now: Date = Date()) -> String {
        let seconds = max(0, (endedAt ?? now).timeIntervalSince(startedAt))
        if seconds < 60 {
            let value = String(format: "%.1f", seconds)
            return localized("\(value)s")
        }
        let total = Int(seconds)
        if total < 3600 { return localized("\(total / 60)m \(total % 60)s") }
        return localized("\(total / 3600)h \(total % 3600 / 60)m")
    }
}
