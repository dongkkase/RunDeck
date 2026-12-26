import SwiftUI
import UniformTypeIdentifiers
import RunDeckCore

struct IconChooser: View {
    @EnvironmentObject private var ui: Launcher

    var body: some View {
        Button { ui.openIconPicker() } label: {
            HStack(spacing: 5) {
                if ui.screen == .groupEditor {
                    CommandTile(ui.groupDraft, size: 29)
                } else {
                    CommandTile(ui.draft, size: 29)
                }
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold)).foregroundStyle(Theme.accent)
            }
            .padding(.horizontal, 2).frame(height: 32)
        }
        .buttonStyle(SoftButton())
        .accessibilityLabel(localized("Change icon"))
        .help(localized("Change main icon (⌘I) or badge (⇧⌘I)"))
    }
}

struct IconPickerState {
    static let columns = 12
    static let platforms: [CommandIcon] = [.apple, .android, .tv, .phone, .tablet, .mac]

    enum SectionID: Hashable {
        case project, frequent, platforms, catalog(IconCategory?)

        var title: String {
            switch self {
            case .project: localized("Working Directory")
            case .frequent: localized("Frequently Used")
            case .platforms: localized("Platforms and Devices")
            case .catalog(let category): category?.name ?? localized("Search Results")
            }
        }
    }

    // The same symbol may be both a shortcut and a catalog entry.
    struct Item: Hashable {
        let section: SectionID
        let choice: IconChoice
    }

    struct Section: Identifiable {
        let id: SectionID
        let items: [Item]
        var showsPaths: Bool { id == .project && items.count <= 3 }
        var columnCount: Int { id == .platforms || showsPaths ? items.count : IconPickerState.columns }
    }

    struct Filters {
        var query = ""
        var category: IconCategory?
    }

    let id = UUID()
    private(set) var editingBadge: Bool
    let folder: URL?
    let frequent: [IconChoice]
    private let frequentBadges: [IconChoice]
    private(set) var projects: [ProjectIcon] = []
    private(set) var loading = false
    private(set) var cursor: Item?
    private(set) var sections: [Section] = []
    var filters = Filters() { didSet { filter() } }
    private(set) var count = 0

    // Keep both selections local to the palette until Apply.
    private(set) var main: IconChoice?
    private(set) var mainTint: IconTint?
    private var imported: ImportedIcon?
    private var badge: CommandIcon?
    private var badgeTint: IconTint?
    var subIcon: IconBadge? { badge.map { IconBadge($0, tint: badgeTint) } }
    var selection: IconChoice? { editingBadge ? badge.map(IconChoice.symbol) : main }
    var tint: IconTint? {
        get { editingBadge ? badgeTint : mainTint }
        set {
            if editingBadge { badgeTint = newValue }
            else { mainTint = newValue }
        }
    }

    init(main: IconChoice? = nil, tint: IconTint? = nil, subIcon: IconBadge? = nil,
         editingBadge: Bool = false, folder: URL? = nil,
         frequent: [IconChoice] = [], frequentBadges: [IconChoice] = []) {
        self.main = main
        mainTint = tint
        badge = subIcon?.icon
        badgeTint = subIcon?.tint
        self.editingBadge = editingBadge
        self.folder = folder
        loading = folder != nil
        self.frequent = frequent
        self.frequentBadges = frequentBadges
        filter()
    }

    mutating func show(badge: Bool) {
        guard editingBadge != badge else { return }
        editingBadge = badge
        filters = Filters()
    }

    mutating func select(_ item: Item) {
        cursor = item
        if editingBadge { badge = item.choice.symbol }
        else { main = item.choice }
    }

    mutating func select(_ image: ImportedIcon) {
        imported = image
        main = .image(image.id)
        filters = Filters()
    }

    func image(for id: UUID) -> ImportedIcon? {
        if let imported, imported.id == id { return imported }
        return projects.first { $0.id == id }?.image
    }

    mutating func reset(isGroup: Bool) {
        if editingBadge { badge = nil }
        else { main = isGroup ? nil : .symbol(.terminal) }
        tint = nil
        filters = Filters()
    }

    mutating func load(_ images: [ProjectIcon]) {
        loading = false
        guard !images.isEmpty else { return }
        projects = images
        guard !editingBadge else { return }
        let previous = cursor
        filter()
        if let previous, sections.contains(where: { $0.items.contains(previous) }) {
            cursor = previous
        } else if let previous, let item = sections.flatMap(\.items).first(where: { $0.choice == previous.choice }) {
            cursor = item
        }
    }

    func name(for choice: IconChoice) -> String {
        switch choice {
        case .symbol(let icon): return editingBadge ? icon.badgeName : icon.name
        case .image(let id): return projects.first { $0.id == id }?.path ?? localized("Imported image")
        }
    }

    private mutating func filter() {
        let search = filters.query.trimmingCharacters(in: .whitespacesAndNewlines)
        let category = filters.category
        let browsing = search.isEmpty && category == nil
        var results = [Section]()
        func append(_ id: SectionID, _ choices: [IconChoice]) {
            if !choices.isEmpty {
                results.append(Section(id: id, items: choices.map { Item(section: id, choice: $0) }))
            }
        }
        if !editingBadge, category == nil {
            append(.project, projects.filter { search.isEmpty || $0.path.localizedStandardContains(search) }
                .map { .image($0.id) })
        }
        if browsing {
            let platforms = editingBadge ? Self.platforms.map(IconChoice.symbol) : []
            append(.platforms, platforms)
            let shown = Set(results.flatMap(\.items).map(\.choice))
            let suggestions = editingBadge ? frequentBadges : frequent
            append(.frequent, Array(suggestions.lazy.filter { !shown.contains($0) }.prefix(Self.columns)))
        }
        for section in IconSection.matching(search, in: category) {
            var icons = section.icons
            if editingBadge, search.lowercased() == "ios", icons.contains(.apple) {
                icons.removeAll { $0 == .apple }
                icons.insert(.apple, at: 0)
            }
            append(.catalog(section.category), icons.map(IconChoice.symbol))
        }
        sections = results
        let items = results.flatMap(\.items)
        count = Set(items.map(\.choice)).count
        cursor = browsing ? items.first { $0.choice == selection } : items.first
    }

    @MainActor
    mutating func move(_ code: UInt16) {
        if let cursor {
            if let next = TileGrid.neighbor(in: sections.map(\.items), columns: Self.columns, selected: cursor, keyCode: code) {
                select(next)
            }
        } else if let first = sections.first?.items.first {
            select(first)
        }
    }
}

struct IconPalette: View {
    @EnvironmentObject private var ui: Launcher
    @State private var hovered: IconPickerState.Item?
    @FocusState private var searching: Bool
    private var editingBadge: Bool { ui.iconPicker.editingBadge }
    private var compact: Bool { ui.panelSize.width < 600 }
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(minimum: 32), spacing: compact ? 2 : 4), count: IconPickerState.columns)
    }
    private var isGroup: Bool { ui.screen == .groupEditor }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            filters
            if let error = ui.iconError {
                HStack {
                    Text(error).foregroundStyle(Theme.danger).font(.system(size: 12)).lineLimit(2)
                    Spacer()
                    Glyph("xmark", localized("Dismiss error"), size: 19) { ui.iconError = nil }
                }
            }
            results
            Rule()
            footer
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(width: min(ui.panelSize.width - 24, 576), height: min(ui.panelHeight - 22, 532))
        .raisedSurface(radius: 15, shadow: 20)
        .onAppear { searching = true }
        .onChange(of: ui.focusToken) { _, _ in searching = true }
        .onChange(of: editingBadge) { _, _ in
            hovered = nil
            searching = true
        }
        .task(id: editingBadge ? nil : ui.iconPicker.id) { await ui.loadProjectIcons() }
    }

    private var header: some View {
        let preview = (hovered ?? ui.iconPicker.cursor)?.choice ?? ui.iconPicker.selection
        let main = editingBadge ? ui.iconPicker.main : preview
        let badge = editingBadge ? preview?.symbol.map { IconBadge($0, tint: ui.iconPicker.tint) } : ui.iconPicker.subIcon
        let label = preview.map(ui.iconPicker.name)
        let reset = editingBadge ? localized("No Badge") : (isGroup ? localized("No Icon") : localized("Default Icon"))
        return HStack(spacing: 9) {
            CommandTile(icon: main?.symbol ?? .folder, customID: main?.imageID,
                        tint: ui.iconPicker.mainTint, subIcon: badge, size: 32)
            HStack(spacing: 1) {
                tab(localized("Main Icon"), badge: false)
                tab(localized("Badge"), badge: true)
            }
            .padding(3)
            .background(Theme.well, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.rule))
            .fixedSize()
            .accessibilityElement(children: .contain)
            .accessibilityLabel(isGroup ? localized("Group Icon") : localized("Command Icon"))
            Text(label.map { ($0 as NSString).lastPathComponent } ?? localized("None"))
                .font(.system(size: 12.5)).foregroundStyle(Theme.label).lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 0)
            Button { ui.iconPicker.reset(isGroup: isGroup) } label: {
                Text(reset).font(.system(size: 12)).padding(.horizontal, 9).frame(height: 26)
            }
            .fixedSize()
            .buttonStyle(SoftButton(filled: true))
            Glyph("xmark", localized("Close (Esc)")) { ui.iconPickerOpen = false }
        }
    }

    private func tab(_ title: String, badge: Bool) -> some View {
        let selected = editingBadge == badge
        return Button {
            if !selected { ui.openIconPicker(badge: badge) }
        } label: {
            Text(title).font(.system(size: 12, weight: .semibold))
                .foregroundStyle(selected ? Theme.accent : Theme.label)
                .frame(width: 78, height: 24)
                .background(Theme.accent.opacity(selected ? 0.16 : 0), in: RoundedRectangle(cornerRadius: 5))
        }
        .buttonStyle(SoftButton(radius: 5))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(title + (badge ? " (⇧⌘I)" : " (⌘I)"))
    }

    private var filters: some View {
        HStack(spacing: 9) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.dim)
                TextField(localized("Search icons"), text: $ui.iconPicker.filters.query)
                    .textFieldStyle(.plain)
                    .focused($searching)
                    .accessibilityLabel(localized("Search icons"))
                Text(localized("Icons: \(ui.iconPicker.count)"))
                    .font(.system(size: 11.5).monospacedDigit())
                    .foregroundStyle(Theme.dim)
                if !ui.iconPicker.filters.query.isEmpty {
                    Glyph("xmark.circle.fill", localized("Clear icon search"), color: Theme.dim, size: 22) {
                        ui.iconPicker.filters.query = ""
                        searching = true
                    }
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(Theme.well, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(searching ? Theme.accent.opacity(0.65) : Theme.rule))
            Menu {
                Picker(localized("Category"), selection: $ui.iconPicker.filters.category) {
                    Text(localized("All Categories")).tag(nil as IconCategory?)
                    ForEach(IconCategory.allCases, id: \.self) { category in
                        Text(category.name).tag(Optional(category))
                    }
                }
                .pickerStyle(.inline)
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "square.grid.2x2")
                    Text(ui.iconPicker.filters.category?.name ?? localized("All Categories")).lineLimit(1)
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(ui.iconPicker.filters.category == nil ? Theme.label : Theme.accent)
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(Theme.ink.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel(localized("Icon category"))
        }
    }

    @ViewBuilder
    private var results: some View {
        if ui.iconPicker.sections.isEmpty {
            VStack(spacing: 9) {
                Image(systemName: "magnifyingglass").font(.system(size: 24)).foregroundStyle(Theme.dim)
                Text(localized("No matching icons")).font(.system(size: 13, weight: .medium))
                Button(localized("Show All Icons")) {
                    ui.iconPicker.filters = .init()
                    searching = true
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.accent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 13) {
                        if !editingBadge, ui.iconPicker.loading, ui.iconPicker.filters.category == nil, ui.iconPicker.filters.query.isEmpty {
                            HStack(spacing: 7) {
                                ProgressView().controlSize(.small)
                                Text(localized("Finding icons in the working directory…"))
                                    .font(.system(size: 12)).foregroundStyle(Theme.dim)
                            }
                            .frame(height: compact ? 53 : 59)
                        }
                        ForEach(ui.iconPicker.sections) { section in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(section.id.title)
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(Theme.dim)
                                    .padding(.leading, 3)
                                LazyVGrid(columns: Array(columns.prefix(section.columnCount)), spacing: 4) {
                                    ForEach(section.items, id: \.self) { icon in
                                        iconButton(icon, showsPath: section.showsPaths).id(icon)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.trailing, 6)
                    .padding(.vertical, 2)
                    .id("top")
                }
                .onChange(of: ui.iconPicker.cursor) { _, icon in
                    hovered = nil
                    if let icon { reader.scrollTo(icon) }
                }
                .onChange(of: ui.iconPicker.filters.query) { _, _ in
                    hovered = nil
                    reader.scrollTo("top", anchor: .top)
                }
                .onChange(of: ui.iconPicker.filters.category) { _, _ in
                    hovered = nil
                    reader.scrollTo("top", anchor: .top)
                    searching = true
                }
            }
            .id(editingBadge)
        }
    }

    private func projectLabel(path: String) -> some View {
        let file = path as NSString
        let parent = file.deletingLastPathComponent
        return VStack(alignment: .leading, spacing: 2) {
            Text(file.lastPathComponent).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.ink)
            Text(parent.isEmpty ? ui.iconPicker.folder?.lastPathComponent ?? "" : parent)
                .font(.system(size: 11)).foregroundStyle(Theme.dim)
        }
        .lineLimit(1)
        .truncationMode(.middle)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.trailing, 6)
    }

    private func iconButton(_ item: IconPickerState.Item, showsPath: Bool) -> some View {
        let selected = ui.iconPicker.cursor == item
        let choice = item.choice
        let name = ui.iconPicker.name(for: choice)
        let platform = item.section == .platforms
        return Button { ui.iconPicker.select(item) } label: {
            HStack(spacing: 7) {
                if editingBadge, let icon = choice.symbol {
                    VStack(spacing: 4) {
                        BadgeIcon(badge: IconBadge(icon, tint: ui.iconPicker.tint), size: compact ? 26 : 30)
                        if platform {
                            Text(name).font(.system(size: 11.5, weight: .medium)).lineLimit(1)
                                .foregroundStyle(Theme.label).frame(maxWidth: .infinity)
                        }
                    }
                } else {
                    CommandTile(icon: choice.symbol ?? .photo, customID: choice.imageID,
                                tint: ui.iconPicker.tint, size: compact ? 28 : 34)
                    if showsPath { projectLabel(path: name) }
                }
            }
            .padding(3)
            .background(Theme.ink.opacity(showsPath ? 0.045 : 0), in: RoundedRectangle(cornerRadius: 12))
            .overlay {
                if selected {
                    RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.accent, lineWidth: 1.5)
                }
            }
        }
        .buttonStyle(SoftButton(radius: 12))
        .onHover { over in
            if over { hovered = item }
            else if hovered == item { hovered = nil }
        }
        .help(name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var importButton: some View {
        Button(action: ui.chooseIconFile) {
            ViewThatFits(in: .horizontal) {
                if !compact {
                    HStack(spacing: 7) {
                        Label(localized("Image or App…"), systemImage: "photo.badge.plus")
                        KeyCaps("⌘O")
                    }
                }
                HStack(spacing: 7) {
                    Label(localized("Import…"), systemImage: "photo.badge.plus")
                    if !compact { KeyCaps("⌘O") }
                }
            }
            .lineLimit(1)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 9).frame(height: 30)
        }
        .buttonStyle(SoftButton(color: Theme.accent, filled: true))
        .help(localized("Import an image or the icon of an installed Mac app (⌘O)"))
    }

    private var footer: some View {
        HStack(spacing: 8) {
            if editingBadge {
                Text(localized("Badge Color")).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.label)
            } else {
                importButton
            }
            Spacer(minLength: 0)
            HStack(spacing: 1) {
                swatch(nil)
                ForEach(IconTint.allCases, id: \.self) { swatch($0) }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(localized("Icon color"))
            Spacer(minLength: 0)
            ShortcutButton(title: localized("Apply"), keys: "↩", tint: Theme.accent) {
                ui.applyIcons()
            }
            .disabled(ui.iconPicker.sections.isEmpty)
        }
    }

    private func swatch(_ tint: IconTint?) -> some View {
        let selected = ui.iconPicker.tint == tint
        let title = tint?.name ?? localized("Automatic color")
        return Button { ui.iconPicker.tint = tint } label: {
            ZStack {
                if let tint {
                    Circle().fill(tint.color).frame(width: 14, height: 14)
                } else {
                    Circle().fill(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center))
                        .frame(width: 14, height: 14)
                }
                if selected { Circle().strokeBorder(Theme.ink.opacity(0.95), lineWidth: 1.5) }
            }
            .frame(width: compact ? 18 : 20, height: compact ? 18 : 20)
        }
        .buttonStyle(SoftButton(radius: 10))
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension Launcher {
    func chooseIconFile() {
        let panel = NSOpenPanel()
        panel.title = localized("Import Image or App Icon")
        panel.message = localized("Choose a PNG, ICNS, ICO, JPEG, TIFF, WebP or Mac app.")
        panel.prompt = localized("Select")
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.treatsFilePackagesAsDirectories = false
        panel.allowedContentTypes = ImportedIcon.supportedTypes + [.applicationBundle]
        panel.level = .modalPanel
        choosingFolder = true
        defer { choosingFolder = false }
        guard panel.runModal() == .OK, let file = panel.url else { return }
        do {
            try importIcon(from: file)
        } catch {
            iconError = error.localizedDescription
        }
    }
}
