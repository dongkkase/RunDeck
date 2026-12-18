import SwiftUI
import RunDeckCore

extension DeckLayout {
    func columns(for width: CGFloat) -> Int {
        let minimum: CGFloat = self == .smallGrid ? 90 : 185
        return max(1, Int((width - 32 + gap) / (minimum + gap)))
    }
    var tileHeight: CGFloat { self == .smallGrid ? 86 : 108 }
    var gap: CGFloat { self == .smallGrid ? 7 : 9 }
}

struct LayoutSwitcher: View {
    @EnvironmentObject private var ui: Launcher
    @EnvironmentObject private var engine: DeckEngine

    var body: some View {
        HStack(spacing: 1) {
            option(.list, "list.bullet", localized("List View (⌘1)"))
            option(.grid, "square.grid.2x2", localized("Grid View (⌘2)"))
            option(.smallGrid, "square.grid.3x3.fill", localized("Compact Grid (⌘3)"))
        }
        .padding(3)
        .background(Theme.well, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.rule))
        .fixedSize()
    }

    private func option(_ mode: DeckLayout, _ icon: String, _ help: String) -> some View {
        let selected = (ui.history ? engine.historyLayout : engine.layout) == mode
        return Button { ui.switchLayout(mode) } label: {
            Image(systemName: icon).font(.system(size: 13, weight: .medium))
                .foregroundStyle(selected ? Theme.ink : Theme.dim)
                .frame(width: 28, height: 24)
                .background(Theme.ink.opacity(selected ? 0.14 : 0), in: RoundedRectangle(cornerRadius: 5))
        }
        .buttonStyle(SoftButton(radius: 5))
        .help(help)
        .accessibilityLabel(help)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct RowMenu: View {
    @EnvironmentObject private var ui: Launcher
    let row: DeckRow

    var body: some View {
        ForEach(ui.actions(for: row)) { item in
            Button(role: item.destructive ? .destructive : nil) {
                ui.selection = row.id
                item.perform()
            } label: {
                Label(item.title, systemImage: item.icon)
            }
        }
    }
}

struct TileGrid: View {
    @EnvironmentObject private var ui: Launcher
    let mode: DeckLayout
    let rows: [DeckRow]
    let selection: UUID?

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(minimum: 0), spacing: mode.gap),
                            count: mode.columns(for: ui.panelSize.width))
        LazyVGrid(columns: columns, spacing: mode.gap) {
            ForEach(rows) { row in
                Tile(row: row, selected: row.id == selection, mode: mode).id(row.id)
            }
        }
        .padding(.horizontal, 6)
        .padding(.top, 2)
        .padding(.bottom, 8)
    }

    // Each group begins on a fresh row, including after a partial row.
    static func neighbor<Item: Equatable>(in sections: [[Item]], columns: Int, selected: Item?, keyCode: UInt16) -> Item? {
        let all = sections.flatMap { $0 }
        guard let current = selected.flatMap({ all.contains($0) ? $0 : nil }) ?? all.first else { return nil }
        if keyCode == 123 || keyCode == 124 {
            let index = all.firstIndex(of: current) ?? 0
            return all[(index + (keyCode == 123 ? -1 : 1) + all.count) % all.count]
        }

        let lines = sections.flatMap { group in
            stride(from: 0, to: group.count, by: columns).map { index in
                Array(group[index..<min(index + columns, group.count)])
            }
        }
        guard let y = lines.firstIndex(where: { $0.contains(current) }),
              let x = lines[y].firstIndex(of: current) else { return current }
        let target = lines[(y + (keyCode == 126 ? -1 : 1) + lines.count) % lines.count]
        return target[min(x, target.count - 1)]
    }
}

private struct Tile: View {
    @EnvironmentObject private var ui: Launcher
    @EnvironmentObject private var engine: DeckEngine
    @State private var hovering = false
    let row: DeckRow
    let selected: Bool
    let mode: DeckLayout

    private var compact: Bool { mode == .smallGrid }

    private var logAction: Bool { row.history || row.run?.status == .running }

    var body: some View {
        let command = row.command
        let color = (command.iconTint ?? command.icon.tint).color
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        Button {
            ui.primary(row)
        } label: {
            Group {
                if compact { compactLabel } else { largeLabel }
            }
            .frame(maxWidth: .infinity, alignment: compact ? .center : .leading)
            .frame(height: mode.tileHeight)
            .contentShape(shape)
        }
        .buttonStyle(MovableButtonStyle(item: row.history ? nil : .command(row.command)))
        .help("\(logAction ? localized("View Log") : localized("Run")) · \(command.shortPath)\n\(command.script)")
        .background {
            shape.fill(Theme.ink.opacity(selected || hovering ? 0.07 : 0.035))
            shape.fill(
                LinearGradient(colors: [color.opacity(selected ? 0.19 : 0.085), color.opacity(0.015)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            )
        }
        .overlay {
            shape.strokeBorder(selected ? Theme.accent : Theme.ink.opacity(hovering ? 0.24 : 0.1),
                               lineWidth: selected ? 1.5 : 1)
                .allowsHitTesting(false)
        }
        .overlay(alignment: .topLeading) {
            if compact {
                if let run = row.run, run.status == .running {
                    StopRunButton(run: run).padding(4)
                } else if hovering {
                    RowActionsButton(row: row, size: 23).padding(3)
                } else if command.pinned && !row.history {
                    Image(systemName: "star.fill").font(.system(size: 9))
                        .foregroundStyle(Theme.gold).padding(8).allowsHitTesting(false)
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            HStack(spacing: 5) {
                if hovering && !compact { RowActionsButton(row: row, size: 23) }
                if let run = row.run {
                    Button {
                        ui.selection = row.id
                        ui.showLog(run.id)
                    } label: {
                        Group {
                            if compact {
                                if engine.inputRequests[run.id] != nil {
                                    Image(systemName: "keyboard.fill")
                                        .font(.system(size: 12)).foregroundStyle(Theme.gold)
                                } else if run.status == .running {
                                    ProgressView().controlSize(.mini)
                                } else {
                                    Image(systemName: run.status.symbol)
                                        .font(.system(size: 13)).foregroundStyle(run.status.color)
                                }
                            } else {
                                StatePill(run: run, stopping: engine.stopping.contains(run.id))
                            }
                        }
                        .frame(minWidth: 23, minHeight: 23)
                        .contentShape(Rectangle())
                        .overlay(alignment: .topTrailing) {
                            if run.unread {
                                Circle().fill(Theme.danger).frame(width: 6, height: 6).offset(x: 1, y: -1)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(localized("\(engine.inputRequests[run.id]?.title ?? run.status.title) · View Log"))
                    .help(localized("\(run.status.title) · \(run.startTimeText) · View Log"))
                    if !compact && run.status == .running {
                        StopRunButton(run: run)
                    }
                } else {
                    Image(systemName: "play.fill")
                        .font(.system(size: compact ? 9 : 12))
                        .foregroundStyle(selected || hovering ? color : Theme.dim)
                        .frame(width: 23, height: 23).allowsHitTesting(false)
                }
            }
            .padding(compact ? 3 : 11)
        }
        .onHover { hovering = $0 }
        #if DEBUG
        .onChange(of: ui.previewHoveredRow) { _, id in hovering = id == row.id }
        #endif
        .dropZone(.command(row.id))
        .contextMenu { RowMenu(row: row) }
    }

    private var compactLabel: some View {
        VStack(spacing: 5) {
            CommandTile(row.command, size: 32)
            VStack(spacing: 2) {
                Text(row.command.name)
                    .font(.system(size: 11.5, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .lineLimit(row.history ? 1 : 2)
                    .minimumScaleFactor(0.88)
                if row.history, let run = row.run {
                    Text(run.startedAt, format: .dateTime.hour().minute().second())
                        .font(.system(size: 10)).lineLimit(1).foregroundStyle(Theme.dim)
                }
            }
            .frame(height: 30)
        }
        .padding(.horizontal, 5)
    }

    private var largeLabel: some View {
        VStack(alignment: .leading, spacing: 4) {
            CommandTile(row.command, size: 34)
            Spacer(minLength: 2)
            HStack(spacing: 5) {
                Text(row.command.name)
                    .lineLimit(1).font(.system(size: 14, weight: .semibold))
                if row.command.pinned && !row.history {
                    Image(systemName: "star.fill").font(.system(size: 10)).foregroundStyle(Theme.gold)
                }
            }
            subtitle
        }
        .padding(13)
    }

    @ViewBuilder private var subtitle: some View {
        if row.history, let run = row.run {
            Text(run.startTimeText)
                .foregroundStyle(Theme.dim).font(.system(size: 11.5)).lineLimit(1)
        } else if ui.groupFilter == .favorites, let group = engine.group(row.command.groupID) {
            Label(group.name, systemImage: "square.stack.3d.up")
                .foregroundStyle(Theme.dim).font(.system(size: 11.5)).lineLimit(1)
        } else {
            Text(row.command.script.components(separatedBy: .newlines).first ?? "")
                .font(.system(size: 11.5, design: .monospaced)).lineLimit(1).foregroundStyle(Theme.dim)
        }
    }
}
