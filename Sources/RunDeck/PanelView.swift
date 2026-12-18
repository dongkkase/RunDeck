import SwiftUI
import RunDeckCore

struct PanelView: View {
    static let size = NSSize(width: 660, height: 480)
    static let minimumSize = NSSize(width: 520, height: 400)
    static let headerHeight: CGFloat = 60
    static func preferredSize(for ui: Launcher, availableHeight: CGFloat) -> NSSize {
        let mode = ui.layout
        let counts = ui.history ? ui.sections.map { $0.rows.count }
            : ui.engine.sections(matching: "").map { $0.commands.count }
        let content = counts.reduce(CGFloat.zero) { total, count in
            if count == 0 { return total + 50 }
            if mode != .list {
                let columns = mode.columns(for: size.width)
                let rows = (count + columns - 1) / columns
                return total + CGFloat(rows) * (mode.tileHeight + mode.gap) + 6
            }
            return total + 58 * CGFloat(count)
        }
        let fullHeight = CGFloat(124 + 30 * counts.count) + content
        let minimum = mode == .smallGrid ? 420 : size.height
        return NSSize(width: size.width, height: min(648, availableHeight, max(minimum, fullHeight)))
    }
    @EnvironmentObject private var ui: Launcher
    @EnvironmentObject private var engine: DeckEngine

    var body: some View {
        ZStack {
            PanelBackground(theme: ui.theme)
            Group {
                switch ui.screen {
                case .list:
                    CommandList()
                case .editor:
                    CommandEditor()
                case .groupEditor:
                    if ui.namingGroup {
                        CommandList().disabled(true).allowsHitTesting(false).accessibilityHidden(true)
                        Theme.shade
                        NewGroupForm()
                    } else {
                        GroupEditor()
                    }
                case .log(let id):
                    if let run = engine.run(id) {
                        LogScreen(run: run).id(id)
                    } else {
                        Button(localized("Back to History")) { ui.showList(history: true) }
                    }
                }
            }
            .disabled(ui.prompt != nil || ui.iconPickerOpen)
            if ui.iconPickerOpen {
                Theme.shade.onTapGesture { ui.iconPickerOpen = false }
                IconPalette()
            }
            if let anchor = ui.actionAnchor {
                Color.black.opacity(0.12).onTapGesture { ui.actionAnchor = nil }
                ActionMenuLayout(anchor: anchor) {
                    ActionPalette()
                        .background {
                            GeometryReader { proxy in
                                Color.clear.onChange(of: proxy.frame(in: .named("launcherPanel")), initial: true) { _, frame in
                                    ui.actionFrame = frame
                                }
                            }
                        }
                        .onDisappear { ui.actionFrame = .null }
                }
            }
            if let prompt = ui.prompt {
                Theme.shade
                confirmation(prompt)
            }
            if let message = engine.warning ?? ui.toast {
                HStack(spacing: 9) {
                    Image(systemName: engine.warning == nil ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(engine.warning == nil ? Theme.green : Theme.danger)
                    Text(message).font(.system(size: 12.5))
                    if engine.warning != nil {
                        Glyph("xmark", localized("Close"), size: 23) { engine.warning = nil }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .raisedSurface(radius: 10, shadow: 10)
                .padding(.horizontal, 20)
                .padding(.bottom, 54)
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .coordinateSpace(name: "launcherPanel")
        .overlay(alignment: .bottomTrailing) {
            ResizeGrip().frame(width: 18, height: 18)
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
            if ui.theme == .glass {
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.65), .white.opacity(0.1),
                                                            .white.opacity(0.32)],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing))
                    .allowsHitTesting(false)
            } else {
                shape.strokeBorder(Theme.ink.opacity(0.17)).allowsHitTesting(false)
            }
        }
        .tint(Theme.accent)
        .environment(\.locale, AppLanguage.current.locale)
    }

    private func confirmation(_ prompt: Prompt) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(prompt.title).font(.system(size: 16, weight: .semibold)).lineLimit(2)
            ScrollView {
                Text(prompt.message)
                    .font(.system(size: 13)).foregroundStyle(Theme.label)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .frame(maxHeight: 115)
            HStack {
                Spacer()
                Button { ui.prompt = nil } label: { Text(localized("Cancel")).frame(width: 72, height: 30) }
                    .buttonStyle(SoftButton(filled: true))
                let color = prompt.destructive ? Theme.danger : Theme.accent
                Button {
                    ui.prompt = nil
                    prompt.perform()
                } label: {
                    Text(prompt.button).fontWeight(.semibold).foregroundStyle(color).frame(width: 80, height: 30)
                }
                .buttonStyle(SoftButton(color: color, filled: true))
            }
        }
        .padding(19)
        .frame(width: 400)
        .raisedSurface(radius: 13, shadow: 20)
    }
}

private struct ActionPalette: View {
    @EnvironmentObject private var ui: Launcher
    @EnvironmentObject private var engine: DeckEngine

    var body: some View {
        let items = ui.actions(for: ui.currentRow)
        VStack(alignment: .leading, spacing: 1) {
            Text(ui.currentRow?.command.name ?? "RunDeck").lineLimit(1)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Theme.dim)
                .padding(.horizontal, 10)
                .frame(height: 27)
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                Button {
                    ui.actionAnchor = nil
                    item.perform()
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: item.icon).frame(width: 17)
                        Text(item.title).lineLimit(1)
                        Spacer(minLength: 0)
                        if !item.keys.isEmpty { KeyCaps(item.keys) }
                    }
                    .font(.system(size: 12.5))
                    .padding(.horizontal, 10)
                    .frame(height: 31)
                    .foregroundStyle(item.destructive ? Theme.danger : Theme.ink)
                    .background(Theme.ink.opacity(index == ui.actionIndex ? 0.1 : 0), in: RoundedRectangle(cornerRadius: 6))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { hovering in if hovering { ui.actionIndex = index } }
            }
        }
        .padding(6)
        .frame(minWidth: 251, maxWidth: 290)
        .raisedSurface(radius: 12, shadow: 17)
    }
}
