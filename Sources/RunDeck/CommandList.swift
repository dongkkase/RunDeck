import SwiftUI
import RunDeckCore

struct CommandList: View {
    @EnvironmentObject private var ui: Launcher
    @EnvironmentObject private var engine: DeckEngine
    @FocusState private var focused: Bool

    var body: some View {
        let sections = ui.sections
        let selected = ui.currentRow
        VStack(spacing: 0) {
            search
            Rule()
            if sections.isEmpty {
                empty.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { reader in
                    ScrollView {
                        Group {
                            if ui.history {
                                LazyVStack(spacing: 2) { contents(sections, selection: selected?.id) }
                            } else {
                                VStack(spacing: 2) { contents(sections, selection: selected?.id) }
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(ScrollAnchor(drag: ui.drag).allowsHitTesting(false))
                    }
                    .dropZone(.viewport)
                    .onChange(of: selected?.id, initial: true) { _, id in
                        if let id, ui.revealGroup == nil, !ui.actionsOpen { reader.scrollTo(id) }
                    }
                    .task(id: ui.revealGroup) {
                        guard let id = ui.revealGroup else { return }
                        reader.scrollTo(id.uuidString, anchor: .center)
                        ui.revealGroup = nil
                    }
                }
                .id(ui.layout)
            }
            Footer {
                if !engine.waiting.isEmpty {
                    Button(action: ui.showWaiting) {
                        Label("입력 대기 \(engine.waiting.count)", systemImage: "keyboard")
                            .padding(.horizontal, 6).frame(height: 26)
                            .foregroundStyle(Theme.gold)
                    }
                    .buttonStyle(SoftButton(color: Theme.gold, filled: true))
                } else if !engine.active.isEmpty {
                    Button {
                        if engine.active.count == 1, let run = engine.active.first {
                            ui.showLog(run.id)
                        } else {
                            ui.showList(history: true, filter: .running)
                        }
                    } label: {
                        Text("실행 중 \(engine.active.count)")
                            .padding(.horizontal, 6).frame(height: 26)
                            .foregroundStyle(RunStatus.running.color)
                    }
                    .buttonStyle(SoftButton())
                }
                if !engine.unreadFailures.isEmpty {
                    Button {
                        ui.showList(history: true, filter: .failed)
                    } label: {
                        Text("실패 \(engine.unreadFailures.count)").padding(.horizontal, 6)
                            .frame(height: 26).foregroundStyle(Theme.danger)
                    }
                    .buttonStyle(SoftButton())
                    .help("확인하지 않은 실패 기록")
                }
                Spacer()
                if let selected {
                    if !ui.history, let run = selected.run, run.status != .running {
                        ShortcutButton(title: "로그", keys: "⌘L", tint: Theme.label) { ui.showLog(run.id) }
                    }
                    ShortcutButton(title: ui.history || selected.run?.status == .running ? "로그 보기" : "실행",
                                   keys: "↩") { ui.primary(selected) }
                }
                ActionsButton()
            }
        }
        .deckDragSurface(ui)
        .onChange(of: ui.focusToken, initial: true) { _, _ in focused = ui.screen == .list }
        .onChange(of: ui.query) { _, _ in ui.selection = nil }
        .onChange(of: ui.filter) { _, _ in ui.selection = nil }
    }

    @ViewBuilder
    private func contents(_ sections: [DeckSection], selection: UUID?) -> some View {
        ForEach(sections) { section in
            if let group = section.group {
                VStack(spacing: 2) {
                    sectionContents(section, selection: selection)
                }
                .dropZone(.section(group.id))
            } else {
                sectionContents(section, selection: selection)
            }
        }
    }

    @ViewBuilder
    private func sectionContents(_ section: DeckSection, selection: UUID?) -> some View {
        SectionHeading(section: section)
            .dropZone(.heading(section.group?.id))
            .id(section.id)
        if !section.collapsed, section.rows.isEmpty, let group = section.group {
            ZStack {
                RoundedRectangle(cornerRadius: 9)
                    .strokeBorder(Theme.label.opacity(0.22), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                Button { ui.addCommand(in: group) } label: {
                    Label("명령어를 끌어다 놓거나 클릭해서 추가", systemImage: "plus")
                        .foregroundStyle(Theme.dim)
                        .font(.system(size: 12.5))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .buttonStyle(SoftButton())
            }
            .frame(height: 44)
            .padding(.horizontal, 6).padding(.bottom, 4)
            .dropZone(.groupBody(group.id))
        }
        if ui.layout != .list {
            if !section.visibleRows.isEmpty {
                TileGrid(mode: ui.layout, rows: section.visibleRows, selection: selection)
                    .dropZone(.groupBody(section.group?.id))
            }
        } else {
            ForEach(section.visibleRows) { row in
                CommandRow(row: row, selected: row.id == selection).id(row.id)
            }
        }
    }

    private var search: some View {
        HStack(spacing: ui.narrow ? 6 : 10) {
            if ui.history {
                Glyph("arrow.left", "명령어로 돌아가기 (Esc)", filled: true) { ui.showList(history: false) }
            } else {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 19, weight: .regular))
                    .foregroundStyle(Theme.dim)
                    .frame(width: 24)
            }
            let hint = ui.history ? "실행 기록 검색" : (ui.narrow ? "명령어 검색" : "명령어, 그룹 또는 폴더 검색")
            ZStack(alignment: .leading) {
                if ui.query.isEmpty {
                    Text(hint).foregroundStyle(Theme.dim).lineLimit(1)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
                TextField("", text: $ui.query)
                    .textFieldStyle(.plain)
                    .focused($focused)
                    .accessibilityLabel(ui.history ? "실행 기록 검색" : "명령어 검색")
            }
            .font(.system(size: 17))
            if !ui.query.isEmpty {
                Glyph("xmark.circle.fill", "검색어 지우기", color: Theme.dim) { ui.query = ""; focused = true }
            }
            LayoutSwitcher()
            if ui.history {
                Menu {
                    ForEach(HistoryFilter.allCases, id: \.self) { filter in
                        Button(filter.rawValue) { ui.filter = filter }
                    }
                } label: {
                    HStack {
                        Text(ui.filter.rawValue)
                        Image(systemName: "chevron.down").font(.system(size: 10))
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(Theme.ink.opacity(0.075), in: RoundedRectangle(cornerRadius: 7))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
            } else {
                GroupMenu()
                Button {
                    ui.showList(history: true)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 14, weight: .medium))
                        if !ui.narrow { Text("실행 기록") }
                    }
                    .foregroundStyle(Theme.label)
                    .padding(.horizontal, 8)
                    .frame(height: 29)
                }
                .buttonStyle(SoftButton())
                .help("실행 기록 (⌘Y)")
                .accessibilityLabel("실행 기록")
                Theme.rule.frame(width: 1, height: 18)
                Glyph("folder.badge.plus", "새 그룹 (⌘G)", size: 30) { ui.editGroup() }
                Glyph("plus", "새 명령어 (⌘N)", color: Theme.accent, filled: true, size: 30) { ui.addCommand() }
            }
        }
        .padding(.horizontal, 19)
        .frame(height: PanelView.headerHeight)
    }

    @ViewBuilder private var empty: some View {
        if !ui.query.isEmpty {
            BlankState(icon: "magnifyingglass", title: "검색 결과가 없습니다", message: "다른 이름이나 폴더, 명령어로 검색하세요.")
        } else if ui.history && ui.filter == .waiting {
            BlankState(icon: "keyboard", title: "입력을 기다리는 명령이 없습니다", message: "Esc를 누르면 명령어 목록으로 돌아갑니다.")
        } else if ui.history {
            BlankState(icon: "clock.arrow.circlepath", title: "표시할 실행 기록이 없습니다",
                       message: "명령을 실행하면 결과와 로그가 여기에 저장됩니다.")
        } else if ui.groupFilter != .all {
            VStack(spacing: 14) {
                BlankState(icon: "square.stack", title: "이 목록에 명령어가 없습니다", message: "다른 그룹을 선택하거나 새 명령어를 추가하세요.")
                Button("전체 보기") { ui.chooseGroup(.all) }
            }
        } else {
            VStack(spacing: 18) {
                BlankState(icon: "terminal", title: "첫 명령어를 등록하세요", message: "작업 폴더와 명령어를 저장하면 메뉴바에서 바로 실행할 수 있습니다.")
                Button { ui.addCommand() } label: {
                    Label("새 명령어", systemImage: "plus").padding(.horizontal, 12).frame(height: 32)
                }
                .buttonStyle(SoftButton(color: Theme.accent, filled: true))
                .foregroundStyle(Theme.accent)
            }
        }
    }
}

private struct CommandRow: View {
    @EnvironmentObject private var ui: Launcher
    @EnvironmentObject private var engine: DeckEngine
    let row: DeckRow
    let selected: Bool
    @State private var hovering = false

    var body: some View {
        let command = row.command
        let logAction = row.history || row.run?.status == .running
        HStack(spacing: 9) {
            Button {
                ui.primary(row)
            } label: {
                HStack(spacing: 12) {
                    CommandTile(command, size: 35)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(command.name)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(Theme.ink.opacity(0.95))
                                .lineLimit(1)
                            if command.pinned && !row.history {
                                Image(systemName: "star.fill").font(.system(size: 10)).foregroundStyle(Theme.gold)
                            }
                            if row.history || ui.groupFilter == .favorites,
                               let name = row.history ? row.run?.groupName : engine.group(command.groupID)?.name {
                                Text(name).font(.system(size: 11)).foregroundStyle(Theme.accent)
                                    .lineLimit(1).frame(maxWidth: 125, alignment: .leading)
                            }
                        }
                        HStack(spacing: 6) {
                            Image(systemName: "folder").font(.system(size: 10))
                            Text(command.project).lineLimit(1).truncationMode(.middle)
                                .frame(maxWidth: 130, alignment: .leading).fixedSize(horizontal: true, vertical: false)
                            Text("·")
                            if row.history, let run = row.run {
                                Text(run.startedAt.formatted(.dateTime.month().day().hour().minute().second()))
                                if run.endedAt != nil { Text("·  \(run.duration())") }
                            } else {
                                Text(command.script.components(separatedBy: .newlines).first ?? "")
                                    .font(.system(size: 11.5, design: .monospaced))
                            }
                        }
                        .foregroundStyle(Theme.dim)
                        .font(.system(size: 11.5))
                        .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, minHeight: 55, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(MovableButtonStyle(item: row.history ? nil : .command(row.command)))
            .help("\(logAction ? "로그 보기" : "실행") · \(command.shortPath)\n\(command.script)")
            if hovering {
                RowActionsButton(row: row)
            } else if let run = row.run, !row.history {
                TimelineView(.periodic(from: .now, by: run.status == .running ? 1 : 30)) { clock in
                    Text(timeLabel(run, now: clock.date))
                        .font(.system(size: 11)).foregroundStyle(Theme.dim)
                        .lineLimit(1).fixedSize()
                }
            }
            if let run = row.run {
                Button {
                    ui.selection = row.id
                    ui.showLog(run.id)
                } label: {
                    StatePill(run: run, stopping: engine.stopping.contains(run.id))
                        .overlay(alignment: .topTrailing) {
                            if run.unread {
                                Circle().fill(Theme.danger).frame(width: 6, height: 6).offset(x: 1, y: -1)
                            }
                        }
                }
                .buttonStyle(.plain)
                .help("실행 로그 보기")
            }
            if let run = row.run, run.status == .running {
                StopRunButton(run: run, showsTitle: true)
            } else {
                Glyph(logAction ? "chevron.right" : "play.fill", logAction ? "로그 보기" : "실행",
                      color: selected || hovering ? Theme.accent : Theme.dim, filled: selected || hovering) {
                    ui.primary(row)
                }
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 56)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Theme.ink.opacity(selected ? 0.095 : (hovering ? 0.05 : 0)))
        )
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        #if DEBUG
        .onChange(of: ui.previewHoveredRow) { _, id in hovering = id == row.id }
        #endif
        .dropZone(.command(row.id))
        .contextMenu { RowMenu(row: row) }
    }

    private func timeLabel(_ run: RunRecord, now: Date) -> String {
        if run.status == .running { return run.duration(at: now) }
        let seconds = Int(now.timeIntervalSince(run.endedAt ?? run.startedAt))
        switch seconds {
        case ..<60: return "방금 전"
        case ..<3600: return "\(seconds / 60)분 전"
        case ..<86400: return "\(seconds / 3600)시간 전"
        default: return "\(seconds / 86400)일 전"
        }
    }
}
