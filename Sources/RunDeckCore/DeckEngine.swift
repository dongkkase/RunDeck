import Combine
import Foundation

public enum DeckLayout: String, Codable, Sendable {
    case list, grid, smallGrid
}

@MainActor
public final class DeckEngine: ObservableObject {
    public static var defaultRoot: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("RunDeck", isDirectory: true)
    }

    @Published private var data: DeckData
    @Published public private(set) var stopping = Set<UUID>()
    @Published public private(set) var inputRequests: [UUID: InputRequest] = [:]
    @Published public var warning: String?
    public var onFinish: ((RunRecord) -> Void)?
    public var onInputChange: ((RunRecord, InputRequest?) -> Void)?
    public var commands: [DeckCommand] { data.commands }
    public var groups: [DeckGroup] { data.groups ?? [] }
    public var recentDirectories: [String] { data.recentDirectories ?? [] }
    public var layout: DeckLayout { data.layout ?? .list }
    public var historyLayout: DeckLayout { data.historyLayout ?? .list }
    public var runs: [RunRecord] { data.runs }
    public var active: [RunRecord] { runs.filter { $0.status == .running } }
    public var waiting: [RunRecord] { active.filter { inputRequests[$0.id] != nil } }
    public var unreadFailures: [RunRecord] { runs.filter { $0.unread && $0.status.isFailure } }
    public var root: URL { storage.root }
    private var processes: [UUID: CommandProcess] = [:]
    private var menuCancellations: Set<UUID> = []
    private let storage: Storage
    private let historyLimit: Int

    public init(root: URL, historyLimit: Int = 200) throws {
        let storage = try Storage(root: root)
        self.storage = storage
        self.historyLimit = max(1, historyLimit)
        data = try storage.load()
        try storage.save(data)
    }

    public func logURL(_ id: UUID) -> URL { storage.logURL(id) }
    public func iconURL(_ id: UUID) -> URL { storage.iconURL(id) }
    public func command(_ id: UUID) -> DeckCommand? { commands.first { $0.id == id } }
    public func run(_ id: UUID) -> RunRecord? { runs.first { $0.id == id } }
    public func latest(for commandID: UUID) -> RunRecord? {
        runs.first { $0.command.id == commandID }
    }

    public func group(_ id: UUID?) -> DeckGroup? { groups.first { $0.id == id } }

    public func setLayout(_ layout: DeckLayout, history: Bool = false) throws {
        var next = data
        if history { next.historyLayout = layout } else { next.layout = layout }
        try storage.save(next)
        data = next
    }

    public func clearRecentDirectories() throws {
        var next = data
        next.recentDirectories = []
        try storage.save(next)
        data = next
    }

    public func save(_ command: DeckCommand, groupName: String? = nil, rememberDirectory: Bool = true,
                     importing icon: ImportedIcon? = nil) throws {
        var next = data
        var command = command
        if let groupName {
            let name = groupName.trimmingCharacters(in: .whitespacesAndNewlines)
            if name.isEmpty {
                command.groupID = nil
            } else if let group = groups.first(where: { $0.hasName(name) }) {
                command.groupID = group.id
                if let index = groups.firstIndex(of: group) { next.groups?[index].collapsed = false }
            } else {
                let group = DeckGroup(name: name)
                next.groups = groups + [group]
                command.groupID = group.id
            }
        }
        if rememberDirectory { next.rememberDirectory(command) }
        if let index = next.commands.firstIndex(where: { $0.id == command.id }),
           next.commands[index].pinned == command.pinned && next.commands[index].groupID == command.groupID {
            next.commands[index] = command
        } else {
            next.commands.removeAll { $0.id == command.id }
            let firstRegular = next.commands.firstIndex { !$0.pinned } ?? next.commands.endIndex
            next.commands.insert(command, at: command.pinned ? 0 : firstRegular)
        }
        try storage.save(next, importing: icon)
        data = next
    }

    public func moveCommand(_ id: UUID, to placement: CommandPlacement, favoritesOnly: Bool = false) throws {
        guard let source = commands.firstIndex(where: { $0.id == id }) else { return }
        var next = data
        var moving = next.commands.remove(at: source)
        let insertion: Int
        switch placement {
        case .before(let anchorID), .after(let anchorID):
            guard let index = next.commands.firstIndex(where: { $0.id == anchorID }) else { return }
            let anchor = next.commands[index]
            if favoritesOnly {
                guard moving.pinned && anchor.pinned else { return }
            } else {
                moving.groupID = anchor.groupID
            }
            insertion = placement == .before(anchorID) ? index : index + 1
        case .endOfGroup(let groupID):
            guard !favoritesOnly, groupID == nil || group(groupID) != nil else { return }
            moving.groupID = groupID
            insertion = next.commands.lastIndex { $0.groupID == groupID }.map { $0 + 1 } ?? next.commands.endIndex
        }
        next.commands.insert(moving, at: insertion)
        guard next.commands != commands else { return }
        try storage.save(next)
        data = next
    }

    public func saveGroup(_ group: DeckGroup, members: Set<UUID>, importing icon: ImportedIcon? = nil) throws {
        var next = data
        var group = group
        group.name = group.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !group.name.isEmpty else { throw LaunchFailure.invalid(localized("Enter a group name.")) }
        guard !groups.contains(where: { $0.id != group.id && $0.hasName(group.name) }) else {
            throw LaunchFailure.invalid(localized("A group with this name already exists."))
        }
        if let index = groups.firstIndex(where: { $0.id == group.id }) {
            next.groups?[index] = group
        } else {
            next.groups = groups + [group]
        }
        for index in next.commands.indices {
            if members.contains(next.commands[index].id) {
                next.commands[index].groupID = group.id
            } else if next.commands[index].groupID == group.id {
                next.commands[index].groupID = nil
            }
        }
        try storage.save(next, importing: icon)
        data = next
    }

    public func deleteGroup(_ id: UUID) throws {
        var next = data
        next.groups?.removeAll { $0.id == id }
        for index in next.commands.indices where next.commands[index].groupID == id {
            next.commands[index].groupID = nil
        }
        try storage.save(next)
        data = next
    }

    public func moveGroup(_ id: UUID, by offset: Int) throws {
        guard let index = groups.firstIndex(where: { $0.id == id }),
              groups.indices.contains(index + offset) else { return }
        var next = data
        var reordered = groups
        let group = reordered.remove(at: index)
        reordered.insert(group, at: index + offset)
        next.groups = reordered
        try storage.save(next)
        data = next
    }

    public func setCollapsed(_ collapsed: Bool, groupID: UUID? = nil) throws {
        var next = data
        for index in groups.indices where groupID == nil || groups[index].id == groupID {
            next.groups?[index].collapsed = collapsed
        }
        try storage.save(next)
        data = next
    }

    public func deleteCommand(_ id: UUID) throws {
        guard latest(for: id)?.status != .running else {
            throw LaunchFailure.invalid(localized("Stop the running command before deleting it."))
        }
        var next = data
        next.commands.removeAll { $0.id == id }
        try storage.save(next)
        data = next
    }

    public func deleteHistory(_ ids: Set<UUID>) throws {
        var next = data
        let removed = runs.filter { ids.contains($0.id) && $0.status != .running }
        next.runs.removeAll { ids.contains($0.id) && $0.status != .running }
        try storage.save(next)
        data = next
        for record in removed { try storage.removeLog(record.id) }
    }

    public func markRead(_ id: UUID) {
        guard let index = runs.firstIndex(where: { $0.id == id && $0.unread }) else { return }
        data.runs[index].unread = false
        persist()
    }

    @discardableResult
    public func start(_ command: DeckCommand) throws -> UUID {
        if let existing = active.first(where: { $0.command.id == command.id }) { return existing.id }
        let record = RunRecord(command: command, groupName: group(command.groupID)?.name)
        let file = try storage.makeLog(record.id)
        defer { try? file.close() }
        var next = data
        next.runs.insert(record, at: 0)
        do {
            // Persist the snapshot before executing any user code.
            try storage.save(next)
        } catch {
            try? storage.removeLog(record.id)
            throw error
        }
        data = next
        do {
            let process = try CommandProcess(command: command, output: file) { [weak self] input in
                self?.updateInput(input, for: record.id)
            }
            processes[record.id] = process
            process.monitor { [self] code, signal, detail in
                finish(record.id, code: code, signal: signal, detail: detail)
            }
        } catch {
            let message = localized("Couldn’t run the command. \(error.localizedDescription)")
            try? file.write(contentsOf: Data((message + "\n").utf8))
            finish(record.id, code: nil, signal: nil, detail: message)
        }
        return record.id
    }

    public func stop(_ id: UUID) {
        guard let process = processes[id] else { return }
        stopping.insert(id)
        updateInput(nil, for: id)
        process.stop()
    }

    private func updateInput(_ request: InputRequest?, for id: UUID) {
        guard let record = run(id), record.status == .running,
              request == nil || !stopping.contains(id) else { return }
        let previous = inputRequests[id]
        guard previous != request else { return }
        inputRequests[id] = request
        // Cursor movement updates the screen but is still the same question.
        if previous?.isMenu != request?.isMenu { onInputChange?(record, request) }
    }

    public func sendKey(_ key: TerminalKey, to id: UUID) {
        guard !stopping.contains(id) else { return }
        if inputRequests[id]?.isMenu == true {
            switch key {
            case .escape, .character("q"), .character("Q"), .character("\u{3}"): menuCancellations.insert(id)
            default: menuCancellations.remove(id)
            }
        }
        processes[id]?.terminal?.send(key)
    }

    public func highlight(_ row: Int, in screen: TerminalScreen, for id: UUID) {
        guard inputRequests[id] == .menu(screen), let steps = screen.steps(to: row) else { return }
        for _ in 0..<abs(steps) { sendKey(steps > 0 ? .down : .up, to: id) }
    }

    public func sendLine(_ line: String, to id: UUID) throws {
        guard let terminal = processes[id]?.terminal, !stopping.contains(id) else {
            throw LaunchFailure.invalid(localized("The terminal session has ended."))
        }
        guard line.utf8.count <= 900, !line.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
            throw LaunchFailure.invalid(localized("Enter a single line of up to 900 bytes without control characters."))
        }
        terminal.sendLine(line)
    }

    private func finish(_ id: UUID, code: Int32?, signal: Int32?, detail: String?) {
        guard let index = runs.firstIndex(where: { $0.id == id }) else { return }
        updateInput(nil, for: id)
        processes[id] = nil
        var record = runs[index]
        record.endedAt = Date()
        record.exitCode = code
        record.signal = signal
        record.detail = detail
        let cancelled = menuCancellations.remove(id) != nil && (code == 130 || signal == SIGINT)
        record.status = stopping.remove(id) != nil || cancelled ? .stopped : (code == 0 ? .succeeded : .failed)
        record.unread = record.status.isFailure
        data.runs[index] = record
        // Keep unseen failures available even after many successful builds.
        let expired = Set(runs.filter { $0.status != .running && $0.id != id }
            .dropFirst(historyLimit - 1).filter { !$0.unread }.map(\.id))
        if expired.isEmpty {
            persist()
        } else {
            do {
                try deleteHistory(expired)
            } catch {
                warning = error.localizedDescription
            }
        }
        onFinish?(record)
    }

    private func persist() {
        do {
            try storage.save(data)
        } catch {
            warning = localized("Couldn’t save the run history. \(error.localizedDescription)")
        }
    }
}
