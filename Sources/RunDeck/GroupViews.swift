import SwiftUI
import RunDeckCore

struct GroupMenu: View {
    @EnvironmentObject private var ui: Launcher
    @EnvironmentObject private var engine: DeckEngine

    private var title: String {
        switch ui.groupFilter {
        case .all: localized("All Groups")
        case .favorites: localized("Favorites")
        case .ungrouped: localized("No Group")
        case .group(let id): engine.group(id)?.name ?? localized("All Groups")
        }
    }

    var body: some View {
        Menu {
            Button(localized("All Groups")) { ui.chooseGroup(.all) }
            Button(localized("Favorites")) { ui.chooseGroup(.favorites) }
            Divider()
            ForEach(engine.groups) { group in
                Button(group.name) { ui.chooseGroup(.group(group.id)) }
            }
            Button(localized("No Group")) { ui.chooseGroup(.ungrouped) }
            Divider()
            Button { ui.editGroup() } label: { Label(localized("New Group"), systemImage: "folder.badge.plus") }
            if !engine.groups.isEmpty {
                Button(localized("Expand All")) { setAll(collapsed: false) }
                Button(localized("Collapse All")) { setAll(collapsed: true) }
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
        .help(localized("Choose a group · New Group (⌘G)"))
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
                        if group.icon != nil || group.customIconID != nil || group.subIcon != nil {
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
                .help(canFold ? localized("Click to expand or collapse. Drag to reorder groups.") : section.title)
                Glyph("pencil", localized("Edit the group and select commands"), color: Theme.dim, size: 23) { ui.editGroup(group) }
                Glyph("plus", localized("Add a new command to this group"), color: Theme.dim, size: 23) { ui.addCommand(in: group) }
            } else {
                heading
                Spacer()
            }
        }
        .padding(.leading, 11).padding(.trailing, 12)
        .frame(height: 28)
        .contextMenu {
            if let group = section.group {
                Button(localized("Add Command to Group")) { ui.addCommand(in: group) }
                Button(localized("Edit Group")) { ui.editGroup(group) }
                Divider()
                Button(localized("Move Group Up")) { ui.attempt { try engine.moveGroup(group.id, by: -1) } }
                    .disabled(engine.groups.first?.id == group.id)
                Button(localized("Move Group Down")) { ui.attempt { try engine.moveGroup(group.id, by: 1) } }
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
            Label(localized("New Group"), systemImage: "folder.badge.plus")
                .font(.system(size: 16, weight: .semibold))
            HStack(spacing: 8) {
                IconChooser()
                TextField(localized("Group name"), text: $ui.groupDraft.name)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15))
                    .focused($focused)
                    .onChange(of: ui.groupDraft.name) { _, _ in ui.editError = nil }
                    .onSubmit { ui.save() }
            }
            .padding(.horizontal, 9).frame(height: 41)
            .background(Theme.terminal, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(focused ? Theme.accent : Theme.rule))
            Text(ui.editError ?? localized("Create a group, then drag commands into it."))
                .font(.system(size: 12))
                .foregroundStyle(ui.editError == nil ? Theme.dim : Theme.danger)
            HStack(spacing: 6) {
                Button { ui.namingGroup = false } label: {
                    Text(localized("Select Commands…")).foregroundStyle(Theme.label).frame(height: 30)
                }
                .buttonStyle(.plain)
                Spacer()
                Button { ui.back() } label: { Text(localized("Cancel")).frame(width: 58, height: 30) }
                    .buttonStyle(SoftButton(filled: true))
                ShortcutButton(title: localized("Create"), keys: "↩", tint: Theme.accent) { ui.save() }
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
                Glyph("arrow.left", localized("Back (Esc)"), filled: true) { ui.back() }
                Text(existing ? localized("Edit Group") : localized("New Group")).font(.system(size: 16, weight: .semibold))
                Spacer()
                if existing {
                    Glyph("trash", localized("Delete Group"), color: Theme.danger) { ui.deleteGroup() }
                }
            }
            .padding(.horizontal, 19).frame(height: PanelView.headerHeight)
            Rule()
            HStack(spacing: 10) {
                IconChooser()
                TextField(localized("Group name"), text: $ui.groupDraft.name)
                    .focused($focused).textFieldStyle(.plain).font(.system(size: 15))
                    .onChange(of: ui.groupDraft.name) { _, _ in ui.editError = nil }
            }
            .padding(.horizontal, 12).frame(height: 40)
            .background(Theme.terminal, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.rule))
            .padding(.horizontal, 20).padding(.top, 15)
            HStack(spacing: 8) {
                Text(localized("Select Commands")).fontWeight(.medium)
                Text(localized("\(ui.members.count) selected")).foregroundStyle(Theme.accent)
                Spacer()
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.dim)
                TextField(localized("Name or folder"), text: $query).textFieldStyle(.plain).frame(width: 137)
            }
            .font(.system(size: 12.5))
            .padding(.horizontal, 22).frame(height: 45)
            Rule()
            if commands.isEmpty {
                Text(query.isEmpty ? localized("Save an empty group and add commands later.") : localized("No results found."))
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
                    Text(localized("Selected commands will move to this group."))
                        .font(.system(size: 11.5)).foregroundStyle(Theme.dim).lineLimit(1)
                }
                Spacer()
                ShortcutButton(title: localized("Save"), keys: "⌘S", tint: Theme.accent) { ui.save() }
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
        .accessibilityValue(included ? localized("Selected") : localized("Not selected"))
    }
}
