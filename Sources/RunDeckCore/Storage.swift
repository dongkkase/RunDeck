import Foundation
import Darwin

struct DeckData: Codable, Equatable {
    var commands: [DeckCommand]
    var runs: [RunRecord]
    // Optional for libraries created before groups were introduced.
    var groups: [DeckGroup]?
    var layout: DeckLayout?
    var historyLayout: DeckLayout?
    var commandOrderVersion: Int?
    var recentDirectories: [String]?

    var iconIDs: Set<UUID> {
        Set(commands.compactMap(\.customIconID))
            .union((groups ?? []).compactMap(\.customIconID))
            .union(runs.compactMap { $0.command.customIconID })
    }

    mutating func rememberDirectory(_ command: DeckCommand) {
        let path = URL(fileURLWithPath: command.path, isDirectory: true).standardizedFileURL.path
        let display = (path as NSString).abbreviatingWithTildeInPath
        recentDirectories = [display] + (recentDirectories ?? []).filter { $0 != display }.prefix(9)
    }
}

final class Storage {
    let root: URL
    private let lock: FileHandle
    private var index: URL { root.appendingPathComponent("Deck.json") }
    private var icons: URL { root.appendingPathComponent("Icons", isDirectory: true) }
    private var previousIcons = Set<UUID>()

    init(root: URL) throws {
        self.root = root
        let logs = root.appendingPathComponent("Logs", isDirectory: true)
        try FileManager.default.createDirectory(at: logs, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let fd = open(root.appendingPathComponent(".lock").path, O_RDWR | O_CREAT | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw LaunchFailure.system(errno) }
        lock = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            throw LaunchFailure.invalid(localized("Another copy of RunDeck is using this library."))
        }
    }

    func load() throws -> DeckData {
        guard FileManager.default.fileExists(atPath: index.path) else {
            let mac = DeckGroup(name: "Mac")
            let tools = DeckGroup(name: localized("Developer Tools"))
            var commands = DeckCommand.starters
            for index in commands.indices {
                commands[index].groupID = [.mac, .server].contains(commands[index].icon) ? mac.id : tools.id
            }
            return DeckData(commands: commands, runs: [], groups: [mac, tools], commandOrderVersion: 1, recentDirectories: [])
        }

        var data = try JSONDecoder().decode(DeckData.self, from: Data(contentsOf: index))
        guard Set(data.commands.map(\.id)).count == data.commands.count,
              Set((data.groups ?? []).map(\.id)).count == (data.groups ?? []).count,
              Set(data.runs.map(\.id)).count == data.runs.count else {
            throw LaunchFailure.invalid(localized("The library contains duplicate IDs."))
        }
        if data.recentDirectories == nil {
            data.recentDirectories = []
            for command in data.commands.reversed() where command.shortPath != "~" {
                data.rememberDirectory(command)
            }
        }
        if data.commandOrderVersion == nil {
            // Materialize the old favorites-first display order once, before any manual moves.
            data.commands = data.commands.filter(\.pinned) + data.commands.filter { !$0.pinned }
            data.commandOrderVersion = 1
        }
        for i in data.runs.indices where data.runs[i].status == .running {
            data.runs[i].status = .interrupted
            data.runs[i].unread = true
            data.runs[i].detail = localized("The previous session ended before the result was recorded.")
        }
        return data
    }

    func logURL(_ id: UUID) -> URL {
        root.appendingPathComponent("Logs").appendingPathComponent("\(id.uuidString).log")
    }

    func makeLog(_ id: UUID) throws -> FileHandle {
        let fd = open(logURL(id).path, O_CREAT | O_EXCL | O_WRONLY | O_APPEND | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw LaunchFailure.system(errno) }
        return FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    }

    func iconURL(_ id: UUID) -> URL {
        icons.appendingPathComponent("\(id.uuidString).png")
    }

    func save(_ data: DeckData, importing icon: ImportedIcon? = nil) throws {
        let referenced = data.iconIDs
        if let icon, referenced.contains(icon.id), !previousIcons.contains(icon.id) {
            try FileManager.default.createDirectory(at: icons, withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions: 0o700])
            try icon.png.write(to: iconURL(icon.id), options: .atomic)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(data).write(to: index, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: index.path)
        // Only remove files the previous index owned and no command, group or log still uses.
        for id in previousIcons.subtracting(referenced) {
            try? FileManager.default.removeItem(at: iconURL(id))
        }
        previousIcons = referenced
    }

    func removeLog(_ id: UUID) throws {
        let url = logURL(id)
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }
}
