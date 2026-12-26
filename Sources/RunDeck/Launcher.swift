import AppKit
import Combine
import RunDeckCore

enum Screen: Equatable {
    case list, editor, groupEditor, log(UUID)

    var editing: Bool { self == .editor || self == .groupEditor }
}

enum HistoryFilter: CaseIterable {
    case all, failed, running, waiting

    var title: String {
        switch self {
        case .all: localized("All")
        case .failed: localized("Failed")
        case .running: localized("Running")
        case .waiting: localized("Input Needed")
        }
    }

    func includes(_ record: RunRecord, waiting: Bool) -> Bool {
        switch self {
        case .all: true
        case .failed: record.status.isFailure
        case .running: record.status == .running
        case .waiting: waiting
        }
    }
}

struct DeckRow: Identifiable {
    let command: DeckCommand
    let run: RunRecord?
    let history: Bool
    var id: UUID { history ? run!.id : command.id }
}

struct DeckSection: Identifiable {
    let title: String
    let rows: [DeckRow]
    var group: DeckGroup?
    var collapsed = false
    var visibleRows: [DeckRow] { collapsed ? [] : rows }
    var id: String { group?.id.uuidString ?? title }
}

struct ActionItem: Identifiable {
    let title: String
    let icon: String
    var keys = ""
    var destructive = false
    var perform: () -> Void
    var id: String { title }
}

struct Prompt {
    let title: String
    let message: String
    let button: String
    var destructive = true
    let perform: () -> Void
}

@MainActor
final class Launcher: ObservableObject {
    let engine: DeckEngine
    let drag = DeckDrag()
    @Published var screen: Screen = .list
    @Published var visible = false
    @Published var panelSize = PanelView.size
    @Published var theme = PanelTheme.dark
    var panelHeight: CGFloat { panelSize.height }
    var narrow: Bool { panelSize.width < 620 }
    @Published var history = false
    @Published var filter: HistoryFilter = .all
    @Published var groupFilter: GroupFilter = .all
    @Published var query = ""
    @Published var selection: UUID?
    @Published var draft = DeckCommand()
    @Published var draftGroupName = ""
    @Published var groupDraft = DeckGroup()
    @Published var namingGroup = false
    @Published var iconPickerOpen = false
    @Published var iconPicker = IconPickerState()
    @Published var iconError: String?
    private var pendingIcon: ImportedIcon?
    private let iconCache = NSCache<NSUUID, NSImage>()
    @Published var revealGroup: UUID?
    @Published var members: Set<UUID> = []
    @Published var editError: String?
    @Published var prompt: Prompt?
    @Published var actionAnchor: ActionAnchor?
    #if DEBUG
    @Published var previewHoveredRow: UUID?
    #endif
    var actionsOpen: Bool { actionAnchor != nil }
    var actionFrame = CGRect.null
    @Published var actionIndex = 0
    @Published var focusToken = 0
    @Published var findingLog = false
    @Published var toast: String?
    private var original = DeckCommand()
    private var originalGroupName = ""
    private var originalGroup = DeckGroup()
    private var initialMembers: Set<UUID> = []
    private var toastTimer: Task<Void, Never>?

    var choosingFolder = false
    var hide: () -> Void = {}
    var didSwitchLayout: () -> Void = {}
    var openSettings: (CGRect) -> Void = { _ in }
    var openInBrowser: (URL) -> Bool = { NSWorkspace.shared.open($0) }
    var willExecute: () -> Void = {}

    init(_ engine: DeckEngine) {
        self.engine = engine
        iconCache.countLimit = 128
    }

    var isNew: Bool { engine.command(draft.id) == nil }
    var layout: DeckLayout { history ? engine.historyLayout : engine.layout }

    func switchLayout(_ newLayout: DeckLayout) {
        guard layout != newLayout else { return }
        attempt {
            try engine.setLayout(newLayout, history: history)
            didSwitchLayout()
        }
    }

    var hasUnsavedDraft: Bool {
        switch screen {
        case .editor: return original != draft || draftGroupName != originalGroupName
        case .groupEditor: return groupDraft != originalGroup || members != initialMembers
        default: return false
        }
    }

    var sections: [DeckSection] {
        if history {
            let rows = engine.runs.filter {
                filter.includes($0, waiting: engine.inputRequests[$0.id] != nil) && $0.command.matches(query, groupName: $0.groupName)
            }
                .map { DeckRow(command: $0.command, run: $0, history: true) }
            let calendar = Calendar.current
            let today = rows.prefix { calendar.isDateInToday($0.run!.startedAt) }
            return [
                DeckSection(title: localized("Today"), rows: Array(today)),
                DeckSection(title: localized("Earlier"), rows: Array(rows.dropFirst(today.count)))
            ].filter { !$0.rows.isEmpty }
        }

        return engine.sections(matching: query, filter: groupFilter).map { section in
            let rows = section.commands.map {
                DeckRow(command: $0, run: engine.latest(for: $0.id), history: false)
            }
            return DeckSection(title: section.title, rows: rows, group: section.group, collapsed: section.collapsed)
        }
    }

    var currentRow: DeckRow? {
        if case .log(let id) = screen, let run = engine.run(id) {
            return DeckRow(command: run.command, run: run, history: true)
        }
        let rows = sections.flatMap(\.visibleRows)
        return rows.first { $0.id == selection } ?? rows.first
    }

    func showList(history: Bool, filter: HistoryFilter = .all) {
        iconPickerOpen = false
        pendingIcon = nil
        actionAnchor = nil
        self.history = history
        self.filter = filter
        groupFilter = .all
        query = ""
        selection = nil
        screen = .list
        focusToken += 1
    }

    func back() {
        if iconPickerOpen { iconPickerOpen = false; return }
        if actionsOpen { actionAnchor = nil; return }
        if prompt != nil { prompt = nil; return }
        if case .log = screen, findingLog { findingLog = false; return }
        switch screen {
        case .groupEditor where namingGroup:
            returnToList()
        case _ where hasUnsavedDraft:
            prompt = Prompt(title: localized("Discard changes?"), message: localized("Your unsaved changes will be lost."),
                            button: localized("Discard")) { [weak self] in self?.returnToList() }
        case .editor, .groupEditor, .log:
            returnToList()
        case .list where !query.isEmpty:
            query = ""
            selection = nil
        case .list where history:
            showList(history: false)
        case .list where groupFilter != .all:
            chooseGroup(.all)
        case .list:
            hide()
        }
    }

    private func returnToList() {
        pendingIcon = nil
        editError = nil
        screen = .list
        focusToken += 1
    }

    func showLog(_ id: UUID) {
        guard engine.run(id) != nil else { showList(history: true); return }
        iconPickerOpen = false
        pendingIcon = nil
        actionAnchor = nil
        findingLog = false
        screen = .log(id)
        if visible { engine.markRead(id) }
    }

    func showWaiting() {
        let runs = engine.waiting
        if runs.count == 1, let first = runs.first {
            showLog(first.id)
        } else {
            showList(history: !runs.isEmpty, filter: .waiting)
        }
    }

    var showingWaiting: Bool {
        if case .log(let id) = screen {
            return engine.waiting.count == 1 && engine.inputRequests[id] != nil
        }
        return history && filter == .waiting && screen == .list
    }

    func addCommand(in group: DeckGroup? = nil) {
        var command = DeckCommand()
        if let group { command.groupID = group.id }
        else if case .group(let id) = groupFilter { command.groupID = id }
        if let id = command.groupID {
            let folders = Set(engine.commands.filter { $0.groupID == id }.map(\.path))
            if folders.count == 1, let path = folders.first {
                command.directory = (path as NSString).abbreviatingWithTildeInPath
            }
        }
        if groupFilter == .favorites { command.pinned = true }
        edit(command)
    }

    func edit(_ command: DeckCommand, duplicate: Bool = false) {
        pendingIcon = nil
        actionAnchor = nil
        iconPickerOpen = false
        draft = command
        if duplicate {
            draft.id = UUID()
            draft.name = localized("\(command.name) Copy")
            draft.pinned = false
        }
        original = draft
        draftGroupName = engine.group(draft.groupID)?.name ?? ""
        originalGroupName = draftGroupName
        editError = nil
        screen = .editor
    }

    func save() {
        guard !iconPickerOpen else { return }
        if screen == .groupEditor {
            do {
                try engine.saveGroup(groupDraft, members: members, importing: pendingIcon)
                showList(history: false)
                revealGroup = groupDraft.id
            } catch {
                editError = error.localizedDescription
            }
            return
        }
        if let error = draft.validationError {
            editError = error
            return
        }
        do {
            draft.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
            try engine.save(draft, groupName: draftGroupName, importing: pendingIcon)
            showList(history: false)
            selection = draft.id
        } catch {
            editError = error.localizedDescription
        }
    }

    func chooseGroup(_ filter: GroupFilter) {
        groupFilter = filter
        selection = nil
        query = ""
        focusToken += 1
    }

    func editGroup(_ group: DeckGroup = DeckGroup()) {
        pendingIcon = nil
        iconPickerOpen = false
        groupDraft = group
        originalGroup = group
        namingGroup = engine.group(group.id) == nil
        members = Set(engine.commands.filter { $0.groupID == group.id }.map(\.id))
        initialMembers = members
        editError = nil
        actionAnchor = nil
        screen = .groupEditor
    }

    private var iconFolder: URL? {
        let path: String
        if screen == .groupEditor {
            let folders = Set(engine.commands.filter { members.contains($0.id) }.map(\.path))
            guard folders.count == 1, let common = folders.first else { return nil }
            path = common
        } else {
            path = draft.path
        }
        guard path.hasPrefix("/"), path != "/", path != FileManager.default.homeDirectoryForCurrentUser.path else {
            return nil
        }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    func openIconPicker(badge: Bool = false) {
        iconError = nil
        if iconPickerOpen {
            iconPicker.show(badge: badge)
            return
        }
        let group = screen == .groupEditor
        let main = IconChoice(icon: group ? groupDraft.icon : draft.icon,
                              customID: group ? groupDraft.customIconID : draft.customIconID)
        iconPicker = IconPickerState(main: main, tint: group ? groupDraft.iconTint : draft.iconTint,
                                     subIcon: group ? groupDraft.subIcon : draft.subIcon,
                                     editingBadge: badge, folder: iconFolder,
                                     frequent: engine.frequentIcons(), frequentBadges: engine.frequentIcons(badges: true))
        iconPickerOpen = true
    }

    func loadProjectIcons() async {
        guard !iconPicker.editingBadge, iconPicker.loading, let folder = iconPicker.folder else { return }
        let id = iconPicker.id
        let files = Dictionary(uniqueKeysWithValues: iconPicker.frequent.compactMap(\.imageID).map {
            ($0, engine.iconURL($0))
        })
        let images = await ProjectIcon.discover(in: folder, existing: files, pending: pendingIcon)
        guard !Task.isCancelled, iconPickerOpen, iconPicker.id == id else { return }
        iconPicker.load(images)
    }

    func applyIcons() {
        guard iconPickerOpen else { return }
        if let cursor = iconPicker.cursor { iconPicker.select(cursor) }
        let icon = iconPicker.main?.symbol
        let customID = iconPicker.main?.imageID
        let tint = icon == nil ? nil : iconPicker.mainTint
        if pendingIcon?.id != customID {
            pendingIcon = customID.flatMap(iconPicker.image)
        }
        if screen == .groupEditor {
            if customID == nil { groupDraft.icon = icon }
            groupDraft.customIconID = customID
            groupDraft.iconTint = tint
            groupDraft.subIcon = iconPicker.subIcon
        } else {
            if customID == nil { draft.icon = icon ?? .terminal }
            draft.customIconID = customID
            draft.iconTint = tint
            draft.subIcon = iconPicker.subIcon
        }
        iconPickerOpen = false
    }

    func importIcon(from file: URL) throws {
        let icon = try file.pathExtension.lowercased() == "app"
            ? ImportedIcon(applicationAt: file) : ImportedIcon(from: file)
        iconPicker.select(icon)
        iconError = nil
    }

    func image(for id: UUID) -> NSImage? {
        if let cached = iconCache.object(forKey: id as NSUUID) { return cached }
        let image: NSImage?
        if let pendingIcon, pendingIcon.id == id {
            image = NSImage(data: pendingIcon.png)
        } else if iconPickerOpen, let preview = iconPicker.image(for: id) {
            image = NSImage(data: preview.png)
        } else {
            image = NSImage(contentsOf: engine.iconURL(id))
        }
        if let image { iconCache.setObject(image, forKey: id as NSUUID) }
        return image
    }

    func deleteGroup() {
        let id = groupDraft.id
        prompt = Prompt(title: localized("Delete the group “\(groupDraft.name)”?"), message: localized("Commands in this group will become ungrouped. Their history will be kept."),
                        button: localized("Delete Group")) { [weak self] in
            guard let self else { return }
            self.attempt {
                try self.engine.deleteGroup(id)
                self.showList(history: false)
            }
        }
    }

    func execute(_ command: DeckCommand) {
        if let current = engine.active.first(where: { $0.command.id == command.id }) {
            showLog(current.id)
        } else if command.confirm {
            prompt = Prompt(title: localized("Run “\(command.name)”?"), message: "\(command.shortPath)\n\(command.script)",
                            button: localized("Run"), destructive: false) { [weak self] in self?.launch(command) }
        } else {
            launch(command)
        }
    }

    private func launch(_ command: DeckCommand) {
        attempt {
            willExecute()
            let id = try engine.start(command)
            showLog(id)
        }
    }

    func togglePinned(_ command: DeckCommand) {
        attempt {
            var copy = command
            copy.pinned.toggle()
            try engine.save(copy, rememberDirectory: false)
            selection = command.id
        }
    }

    func delete(_ command: DeckCommand) {
        prompt = Prompt(title: localized("Delete “\(command.name)”?"), message: localized("Past runs and logs will be kept."),
                        button: localized("Delete")) { [weak self] in
            guard let self else { return }
            self.attempt { try self.engine.deleteCommand(command.id) }
        }
    }

    func deleteRuns(_ ids: Set<UUID>) {
        prompt = Prompt(title: localized("Delete selected runs (\(ids.count))?"), message: localized("This permanently deletes the selected runs and their log files."),
                        button: localized("Delete")) { [weak self] in
            guard let self else { return }
            self.attempt {
                try self.engine.deleteHistory(ids)
                self.returnToList()
            }
        }
    }

    func attempt(_ body: () throws -> Void) {
        do { try body() } catch { engine.warning = error.localizedDescription }
    }

    func copied(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        notify(localized("Copied to clipboard."))
    }

    func notify(_ message: String) {
        toastTimer?.cancel()
        toast = message
        toastTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { self?.toast = nil }
        }
    }

    func primary(_ row: DeckRow) {
        selection = row.id
        if row.history, let run = row.run {
            showLog(run.id)
        } else {
            execute(row.command)
        }
    }

    func actions(for row: DeckRow?) -> [ActionItem] {
        var items: [ActionItem] = []
        if let row {
            let command = row.command
            let run = row.run
            if let run, screen != .log(run.id) {
                items.append(ActionItem(title: localized("View Run Log"), icon: "text.alignleft", keys: row.history ? "↩" : "⌘L") {
                    self.showLog(run.id)
                })
            }
            if let run, run.status == .running {
                items.append(ActionItem(title: localized("Stop Command"), icon: "stop.fill", keys: "⌘.", destructive: true) {
                    self.engine.stop(run.id)
                })
            } else if !row.history {
                items.insert(ActionItem(title: localized("Run Command"), icon: "play.fill", keys: "↩") {
                    self.execute(command)
                }, at: 0)
            } else if let current = engine.command(command.id) {
                items.append(ActionItem(title: localized("Run Current Command"), icon: "arrow.clockwise", keys: "⌘R") {
                    self.execute(current)
                })
            }
            if !row.history {
                items.append(ActionItem(title: localized("Edit"), icon: "pencil", keys: "⌘E") { self.edit(command) })
                items.append(ActionItem(title: command.pinned ? localized("Remove from Favorites") : localized("Add to Favorites"), icon: "star", keys: "⌘P") {
                    self.togglePinned(command)
                })
            } else if let current = engine.command(command.id) {
                items.append(ActionItem(title: localized("Edit Current Command"), icon: "pencil", keys: "⌘E") { self.edit(current) })
            }
            items.append(ActionItem(title: row.history ? localized("Copy as New Command") : localized("Duplicate"), icon: "plus.square.on.square", keys: "⌘D") {
                self.edit(command, duplicate: true)
            })
            items.append(ActionItem(title: localized("Open Working Directory"), icon: "folder") {
                if !NSWorkspace.shared.open(URL(fileURLWithPath: command.path, isDirectory: true)) {
                    self.engine.warning = localized("Couldn’t open the folder.")
                }
            })
            items.append(ActionItem(title: localized("Copy Command"), icon: "doc.on.doc") { self.copied(command.script) })
            if let run, row.history {
                items.append(ActionItem(title: localized("Show Log in Finder"), icon: "doc.text.magnifyingglass") {
                    NSWorkspace.shared.activateFileViewerSelecting([self.engine.logURL(run.id)])
                })
                if run.status != .running {
                    items.append(ActionItem(title: localized("Delete This Run"), icon: "trash", destructive: true) {
                        self.deleteRuns([run.id])
                    })
                }
            } else if run?.status != .running {
                items.append(ActionItem(title: localized("Delete Command"), icon: "trash", destructive: true) { self.delete(command) })
            }
        }
        if history && screen == .list {
            let completed = Set(sections.flatMap(\.rows).compactMap(\.run).filter { $0.status != .running }.map(\.id))
            if !completed.isEmpty {
                items.append(ActionItem(title: localized("Delete Completed Runs in List"), icon: "trash.slash", destructive: true) {
                    self.deleteRuns(completed)
                })
            }
        }
        items.append(ActionItem(title: localized("New Command"), icon: "plus", keys: "⌘N") { self.addCommand() })
        if !history && screen == .list {
            items.append(ActionItem(title: localized("New Group"), icon: "folder.badge.plus", keys: "⌘G") { self.editGroup() })
        }
        return items
    }

    func handle(_ event: NSEvent) -> Bool {
        if drag.preview != nil {
            if event.keyCode == 53 { drag.cancel() }
            return true
        }
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let key = event.charactersIgnoringModifiers?.lowercased()
        let enter = event.keyCode == 36 || event.keyCode == 76
        if case .log(let id) = screen, let request = engine.inputRequests[id],
           !findingLog, !actionsOpen, prompt == nil, !iconPickerOpen,
           request.isMenu || request == .keys, !modifiers.contains(.command) {
            if let input = TerminalKey.from(event), !(event.isARepeat && enter) {
                engine.sendKey(input, to: id)
            }
            return true
        }
        if event.keyCode == 53 { back(); return true }
        if let prompt {
            if enter && !prompt.destructive && !event.isARepeat {
                self.prompt = nil
                prompt.perform()
            }
            return enter || modifiers == .command
        }
        if screen.editing, event.isSaveShortcut {
            guard !iconPickerOpen, !choosingFolder, !event.isARepeat else { return true }
            if let input = event.window?.firstResponder as? NSTextInputClient, input.hasMarkedText() {
                input.unmarkText()
            }
            save()
            return true
        }
        if screen.editing, key == "i", modifiers == .command || modifiers == [.command, .shift] {
            openIconPicker(badge: modifiers.contains(.shift))
            return true
        }
        if iconPickerOpen {
            if modifiers.isEmpty, (123...126).contains(event.keyCode) {
                iconPicker.move(event.keyCode)
            } else if enter {
                if modifiers.isEmpty, !event.isARepeat, !iconPicker.sections.isEmpty { applyIcons() }
            } else if modifiers == .command, key == "o" {
                if !iconPicker.editingBadge { chooseIconFile() }
            } else if modifiers == .command, key == "f" {
                focusToken += 1
            } else {
                return false
            }
            return true
        }
        if modifiers == .command {
            if key == "q" { NSApp.terminate(nil); return true }
            if key == "w" { hide(); return true }
            if screen.editing { return enter }
            if key == "k" { toggleActions(); return true }
            actionAnchor = nil
            let row = currentRow
            switch key {
            case "1" where screen == .list: switchLayout(.list)
            case "2" where screen == .list: switchLayout(.grid)
            case "3" where screen == .list: switchLayout(.smallGrid)
            case "n": addCommand()
            case "g": editGroup()
            case "y": showList(history: !history || screen != .list)
            case "f": focusToken += 1
            case "l": if let run = row?.run { showLog(run.id) }
            case "e": if let row, let command = engine.command(row.command.id) { edit(command) }
            case "d": if let row { edit(row.command, duplicate: true) }
            case "p": if let row, !row.history { togglePinned(row.command) }
            case "r": if let row, let command = engine.command(row.command.id) { execute(command) }
            case ".": if let run = row?.run { engine.stop(run.id) }
            default: return false
            }
            return true
        }
        guard modifiers.isEmpty else { return false }
        let movement = event.keyCode == 125 ? 1 : (event.keyCode == 126 ? -1 : 0)
        if actionsOpen {
            let items = actions(for: currentRow)
            actionIndex = (min(actionIndex, items.count - 1) + movement + items.count) % items.count
            if enter {
                actionAnchor = nil
                items[actionIndex].perform()
            }
            return true
        }
        guard screen == .list else { return false }
        if enter {
            if let row = currentRow { primary(row) }
            return true
        }
        if layout != .list, (123...126).contains(event.keyCode) {
            let groups = sections.map { $0.visibleRows.map(\.id) }
            selection = TileGrid.neighbor(in: groups, columns: layout.columns(for: panelSize.width),
                                          selected: selection, keyCode: event.keyCode)
            return true
        }
        if movement != 0 {
            let rows = sections.flatMap(\.visibleRows)
            guard !rows.isEmpty else { return true }
            let index = rows.firstIndex { $0.id == selection } ?? 0
            selection = rows[(index + movement + rows.count) % rows.count].id
            return true
        }
        return false
    }
}
