import SwiftUI
import UniformTypeIdentifiers
import RunDeckCore

struct IconChooser: View {
    @EnvironmentObject private var ui: Launcher

    var body: some View {
        Button(action: ui.openIconPicker) {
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
        .accessibilityLabel("아이콘 변경")
        .help("아이콘과 색상 선택 또는 이미지 · 앱 가져오기 (⌘I)")
    }
}

struct IconPickerState {
    static let columns = 12
    private let original: CommandIcon?
    private(set) var cursor: CommandIcon?
    private(set) var sections = IconSection.all
    var tint: IconTint?
    var query = "" { didSet { filter() } }
    var category: IconCategory? { didSet { filter() } }
    var count: Int { sections.reduce(0) { $0 + $1.icons.count } }

    init(current: CommandIcon? = nil, tint: IconTint? = nil) {
        original = current
        cursor = current
        self.tint = tint
    }

    private mutating func filter() {
        sections = IconSection.matching(query, in: category)
        if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && category == nil {
            cursor = original
        } else {
            cursor = sections.first?.icons.first
        }
    }

    @MainActor
    mutating func move(_ code: UInt16) {
        guard let cursor else {
            self.cursor = sections.first?.icons.first
            return
        }
        self.cursor = TileGrid.neighbor(in: sections.map(\.icons), columns: Self.columns, selected: cursor, keyCode: code)
    }
}

struct IconPalette: View {
    @EnvironmentObject private var ui: Launcher
    @State private var hovered: CommandIcon?
    @FocusState private var searching: Bool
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
                    Glyph("xmark", "오류 닫기", size: 19) { ui.iconError = nil }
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
    }

    private var header: some View {
        let custom = isGroup ? ui.groupDraft.customIconID : ui.draft.customIconID
        let preview = hovered ?? ui.iconPicker.cursor
        return HStack(spacing: 9) {
            CommandTile(icon: preview ?? .folder, customID: preview == nil ? custom : nil,
                        tint: ui.iconPicker.tint, size: 27)
            Text(isGroup ? "그룹 아이콘" : "명령어 아이콘")
                .font(.system(size: 15, weight: .semibold))
            Text(preview?.name ?? (custom == nil ? "선택 안 함" : "가져온 이미지"))
                .font(.system(size: 12.5)).foregroundStyle(Theme.label).lineLimit(1)
            Spacer()
            Button { ui.chooseIcon(nil) } label: {
                Text(isGroup ? "아이콘 없음" : "기본 아이콘")
                    .font(.system(size: 12)).padding(.horizontal, 9).frame(height: 26)
            }
            .buttonStyle(SoftButton(filled: true))
            Glyph("xmark", "닫기 (Esc)") { ui.iconPickerOpen = false }
        }
    }

    private var filters: some View {
        HStack(spacing: 9) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.dim)
                TextField("아이콘 검색", text: $ui.iconPicker.query)
                    .textFieldStyle(.plain)
                    .focused($searching)
                    .accessibilityLabel("아이콘 검색")
                Text("\(ui.iconPicker.count)개")
                    .font(.system(size: 11.5).monospacedDigit())
                    .foregroundStyle(Theme.dim)
                if !ui.iconPicker.query.isEmpty {
                    Glyph("xmark.circle.fill", "검색 지우기", color: Theme.dim, size: 22) {
                        ui.iconPicker.query = ""
                        searching = true
                    }
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(Theme.well, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(searching ? Theme.accent.opacity(0.65) : Theme.rule))
            Menu {
                Picker("분류", selection: $ui.iconPicker.category) {
                    Text("모든 분류").tag(nil as IconCategory?)
                    ForEach(IconCategory.allCases, id: \.self) { category in
                        Text(category.rawValue).tag(Optional(category))
                    }
                }
                .pickerStyle(.inline)
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "square.grid.2x2")
                    Text(ui.iconPicker.category?.rawValue ?? "모든 분류").lineLimit(1)
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(ui.iconPicker.category == nil ? Theme.label : Theme.accent)
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(Theme.ink.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("아이콘 분류")
        }
    }

    @ViewBuilder
    private var results: some View {
        if ui.iconPicker.sections.isEmpty {
            VStack(spacing: 9) {
                Image(systemName: "magnifyingglass").font(.system(size: 24)).foregroundStyle(Theme.dim)
                Text("일치하는 아이콘이 없습니다").font(.system(size: 13, weight: .medium))
                Button("모든 아이콘 보기") {
                    ui.iconPicker.query = ""
                    ui.iconPicker.category = nil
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
                        ForEach(ui.iconPicker.sections) { section in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(section.category?.rawValue ?? "검색 결과")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(Theme.dim)
                                    .padding(.leading, 3)
                                LazyVGrid(columns: columns, spacing: 4) {
                                    ForEach(section.icons, id: \.self) { icon in
                                        iconButton(icon).id(icon)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.trailing, 6)
                    .padding(.vertical, 2)
                    .id("top")
                }
                .onChange(of: ui.iconPicker.cursor, initial: true) { _, icon in
                    hovered = nil
                    if let icon { reader.scrollTo(icon) }
                }
                .onChange(of: ui.iconPicker.query) { _, _ in
                    hovered = nil
                    reader.scrollTo("top", anchor: .top)
                }
                .onChange(of: ui.iconPicker.category) { _, _ in
                    hovered = nil
                    reader.scrollTo("top", anchor: .top)
                    searching = true
                }
            }
        }
    }

    private func iconButton(_ icon: CommandIcon) -> some View {
        let selected = ui.iconPicker.cursor == icon
        return Button { ui.chooseIcon(icon) } label: {
            CommandTile(icon: icon, tint: ui.iconPicker.tint, size: compact ? 28 : 34)
                .padding(3)
                .overlay {
                    if selected {
                        RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.accent, lineWidth: 1.5)
                    }
                }
        }
        .buttonStyle(SoftButton(radius: 12))
        .onHover { over in
            if over { hovered = icon }
            else if hovered == icon { hovered = nil }
        }
        .help(icon.name)
        .accessibilityLabel(icon.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Button(action: ui.chooseIconFile) {
                HStack(spacing: 7) {
                    Label(compact ? "이미지 · 앱…" : "이미지 또는 앱…", systemImage: "photo.badge.plus")
                    if !compact { KeyCaps("⌘O") }
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.accent)
                .padding(.horizontal, 9).frame(height: 30)
            }
            .buttonStyle(SoftButton(color: Theme.accent, filled: true))
            .help("이미지 파일 또는 설치된 Mac 앱의 아이콘 가져오기 (⌘O)")
            Spacer(minLength: 0)
            HStack(spacing: 1) {
                swatch(nil)
                ForEach(IconTint.allCases, id: \.self) { swatch($0) }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("아이콘 색상")
            Spacer(minLength: 0)
            ShortcutButton(title: "적용", keys: "↩", tint: Theme.accent) {
                if let cursor = ui.iconPicker.cursor { ui.chooseIcon(cursor) }
            }
            .disabled(ui.iconPicker.cursor == nil)
        }
    }

    private func swatch(_ tint: IconTint?) -> some View {
        let selected = ui.iconPicker.tint == tint
        let title = tint?.name ?? "자동 색상"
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
        panel.title = "이미지 또는 앱 아이콘 가져오기"
        panel.message = "PNG, ICNS, ICO, JPEG, TIFF, WebP 또는 Mac 앱을 선택하세요."
        panel.prompt = "선택"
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
