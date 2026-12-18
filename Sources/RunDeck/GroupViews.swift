import SwiftUI
import RunDeckCore

struct GroupMenu: View {
    @EnvironmentObject private var ui: Launcher
    @EnvironmentObject private var engine: DeckEngine

    private var title: String {
        switch ui.groupFilter {
        case .all: "모든 그룹"
        case .favorites: "즐겨찾기"
        case .ungrouped: "그룹 없음"
        case .group(let id): engine.group(id)?.name ?? "모든 그룹"
        }
    }

    var body: some View {
        Menu {
            Button("모든 그룹") { ui.chooseGroup(.all) }
            Button("즐겨찾기") { ui.chooseGroup(.favorites) }
            Divider()
            ForEach(engine.groups) { group in
                Button(group.name) { ui.chooseGroup(.group(group.id)) }
            }
            Button("그룹 없음") { ui.chooseGroup(.ungrouped) }
            Divider()
            Button { ui.editGroup() } label: { Label("새 그룹", systemImage: "folder.badge.plus") }
            if !engine.groups.isEmpty {
                Button("모두 펼치기") { setAll(collapsed: false) }
                Button("모두 접기") { setAll(collapsed: true) }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "square.stack.3d.up")
                Text(title).lineLimit(1).truncationMode(.middle)
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
            }
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 9)
            .frame(maxWidth: 135, minHeight: 29)
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(ui.groupFilter == .all ? Theme.label : Theme.accent)
            .background(Theme.ink.opacity(0.065), in: RoundedRectangle(cornerRadius: 7))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("그룹 선택 · 새 그룹 (⌘G)")
    }

    private func setAll(collapsed: Bool) {
        ui.attempt {
            try engine.setCollapsed(collapsed)
            ui.chooseGroup(.all)
        }
    }
}

struct SectionHeading: View {
    @EnvironmentObject private var ui: Launcher
    @EnvironmentObject private var engine: DeckEngine
    let section: DeckSection

    var body: some View {
        HStack(spacing: 5) {
            if let group = section.group {
                let canFold = ui.groupFilter == .all && ui.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                Button {
                    ui.attempt { try engine.setCollapsed(!section.collapsed, groupID: group.id) }
                } label: {
                    HStack(spacing: 7) {
                        if canFold {
                            Image(systemName: section.collapsed ? "chevron.right" : "chevron.down")
                                .font(.system(size: 10, weight: .bold)).frame(width: 11)
                        }
                        if group.icon != nil || group.customIconID != nil {
                            CommandTile(group, size: 21)
                        }
                        heading
                        if canFold && engine.groups.count > 1 {
                            VStack(spacing: 2) {
                                ForEach(0..<3) { _ in
                                    HStack(spacing: 2) {
                                        Circle().frame(width: 2, height: 2)
                                        Circle().frame(width: 2, height: 2)
                                    }
                                }
                            }
                            .foregroundStyle(Theme.dim.opacity(0.8))
                            .accessibilityHidden(true)
                        }
                        Spacer()
                        if section.collapsed && section.rows.contains(where: { $0.run?.status == .running }) {
                            ProgressView().controlSize(.mini)
                        }
                        if section.collapsed && section.rows.contains(where: { $0.run?.unread == true }) {
                            Circle().fill(Theme.danger).frame(width: 6, height: 6)
                        }
                    }
                    .frame(height: 27)
                    .contentShape(Rectangle())
                }
                .buttonStyle(MovableButtonStyle(item: canFold ? .group(group) : nil))
                .allowsHitTesting(canFold)
                .help(canFold ? "클릭하여 접기 또는 펼치기 · 드래그하여 그룹 순서 변경" : section.title)
                Glyph("pencil", "그룹 편집 · 명령어 여러 개 선택", color: Theme.dim, size: 23) { ui.editGroup(group) }
                Glyph("plus", "이 그룹에 새 명령어 추가", color: Theme.dim, size: 23) { ui.addCommand(in: group) }
            } else {
                heading
                Spacer()
            }
        }
        .padding(.leading, 11).padding(.trailing, 12)
        .frame(height: 28)
        .contextMenu {
            if let group = section.group {
                Button("이 그룹에 명령어 추가") { ui.addCommand(in: group) }
                Button("그룹 편집") { ui.editGroup(group) }
                Divider()
                Button("그룹 위로 이동") { ui.attempt { try engine.moveGroup(group.id, by: -1) } }
                    .disabled(engine.groups.first?.id == group.id)
                Button("그룹 아래로 이동") { ui.attempt { try engine.moveGroup(group.id, by: 1) } }
                    .disabled(engine.groups.last?.id == group.id)
            }
        }
    }

    private var heading: some View {
        Group {
            Text(section.title).lineLimit(1).foregroundStyle(Theme.label)
                .font(.system(size: 12, weight: .semibold))
            Text("\(section.rows.count)").foregroundStyle(Theme.dim)
                .font(.system(size: 11, weight: .medium))
        }
    }
}

struct NewGroupForm: View {
    @EnvironmentObject private var ui: Launcher
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("새 그룹", systemImage: "folder.badge.plus")
                .font(.system(size: 16, weight: .semibold))
            HStack(spacing: 8) {
                IconChooser()
                TextField("그룹 이름", text: $ui.groupDraft.name)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15))
                    .focused($focused)
                    .onChange(of: ui.groupDraft.name) { _, _ in ui.editError = nil }
                    .onSubmit { ui.save() }
            }
            .padding(.horizontal, 9).frame(height: 41)
            .background(Theme.terminal, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(focused ? Theme.accent : Theme.rule))
            Text(ui.editError ?? "그룹을 만든 뒤 명령어를 끌어다 놓을 수 있습니다.")
                .font(.system(size: 12))
                .foregroundStyle(ui.editError == nil ? Theme.dim : Theme.danger)
            HStack(spacing: 6) {
                Button { ui.namingGroup = false } label: {
                    Text("기존 명령어 선택…").foregroundStyle(Theme.label).frame(height: 30)
                }
                .buttonStyle(.plain)
                Spacer()
                Button { ui.back() } label: { Text("취소").frame(width: 58, height: 30) }
                    .buttonStyle(SoftButton(filled: true))
                ShortcutButton(title: "만들기", keys: "↩", tint: Theme.accent) { ui.save() }
            }
            .font(.system(size: 12.5, weight: .medium))
        }
        .padding(20)
        .frame(width: 384)
        .raisedSurface(radius: 14)
        .onAppear { focused = true }
    }
}

struct GroupEditor: View {
    @EnvironmentObject private var ui: Launcher
    @EnvironmentObject private var engine: DeckEngine
    @FocusState private var focused: Bool
    @State private var query = ""

    private var existing: Bool { engine.group(ui.groupDraft.id) != nil }

    private var commands: [DeckCommand] {
        engine.commands.filter { $0.matches(query, groupName: engine.group($0.groupID)?.name) }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Glyph("arrow.left", "돌아가기 (Esc)", filled: true) { ui.back() }
                Text(existing ? "그룹 편집" : "새 그룹").font(.system(size: 16, weight: .semibold))
                Spacer()
                if existing {
                    Glyph("trash", "그룹 삭제", color: Theme.danger) { ui.deleteGroup() }
                }
            }
            .padding(.horizontal, 19).frame(height: PanelView.headerHeight)
            Rule()
            HStack(spacing: 10) {
                IconChooser()
                TextField("그룹 이름", text: $ui.groupDraft.name)
                    .focused($focused).textFieldStyle(.plain).font(.system(size: 15))
                    .onChange(of: ui.groupDraft.name) { _, _ in ui.editError = nil }
            }
            .padding(.horizontal, 12).frame(height: 40)
            .background(Theme.terminal, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.rule))
            .padding(.horizontal, 20).padding(.top, 15)
            HStack(spacing: 8) {
                Text("명령어 선택").fontWeight(.medium)
                Text("\(ui.members.count)개").foregroundStyle(Theme.accent)
                Spacer()
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.dim)
                TextField("이름 또는 폴더 검색", text: $query).textFieldStyle(.plain).frame(width: 137)
            }
            .font(.system(size: 12.5))
            .padding(.horizontal, 22).frame(height: 45)
            Rule()
            if commands.isEmpty {
                Text(query.isEmpty ? "빈 그룹으로 저장한 뒤 명령어를 추가할 수 있습니다." : "검색 결과가 없습니다.")
                    .foregroundStyle(Theme.dim)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 1) {
                        ForEach(commands) { command in
                            memberRow(command)
                        }
                    }
                    .padding(.horizontal, 10).padding(.vertical, 7)
                }
            }
            Footer {
                if let error = ui.editError {
                    Text(error).foregroundStyle(Theme.danger).lineLimit(1).help(error)
                } else {
                    Text("다른 그룹의 명령어를 선택하면 이 그룹으로 이동합니다.")
                        .font(.system(size: 11.5)).foregroundStyle(Theme.dim).lineLimit(1)
                }
                Spacer()
                ShortcutButton(title: "저장", keys: "⌘↩", tint: Theme.accent) { ui.save() }
            }
        }
        .onAppear { focused = true }
    }

    private func memberRow(_ command: DeckCommand) -> some View {
        let included = ui.members.contains(command.id)
        return Button {
            if included { ui.members.remove(command.id) } else { ui.members.insert(command.id) }
        } label: {
            HStack(spacing: 11) {
                Image(systemName: included ? "checkmark.square.fill" : "square")
                    .font(.system(size: 16))
                    .foregroundStyle(included ? Theme.accent : Theme.dim)
                CommandTile(command, size: 28)
                Text(command.name).lineLimit(1).font(.system(size: 13.5, weight: .medium))
                Text(command.shortPath).lineLimit(1).truncationMode(.middle).foregroundStyle(Theme.dim)
                Spacer()
                if let group = engine.group(command.groupID), group.id != ui.groupDraft.id {
                    Text(group.name).lineLimit(1).foregroundStyle(Theme.dim)
                        .padding(.horizontal, 7).frame(height: 21)
                        .background(Theme.ink.opacity(0.06), in: RoundedRectangle(cornerRadius: 5))
                }
            }
            .padding(.horizontal, 11).frame(height: 43)
            .font(.system(size: 11.5))
        }
        .buttonStyle(SoftButton(color: Theme.accent, filled: included))
        .accessibilityValue(included ? "선택됨" : "선택 안 됨")
    }
}
