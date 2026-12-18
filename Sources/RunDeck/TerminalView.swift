import SwiftUI
import RunDeckCore

extension TerminalKey {
    static func from(_ event: NSEvent) -> TerminalKey? {
        switch event.keyCode {
        case 123: return .left
        case 124: return .right
        case 125: return .down
        case 126: return .up
        case 115: return .home
        case 119: return .end
        case 116: return .pageUp
        case 121: return .pageDown
        case 36, 76: return .enter
        case 53: return .escape
        case 48: return .tab
        case 51: return .backspace
        default:
            if let value = event.characters?.first { return .character(value) }
            return nil
        }
    }
}

struct TerminalMenu: View {
    @EnvironmentObject private var engine: DeckEngine
    let id: UUID
    let screen: TerminalScreen

    var body: some View {
        let choices = screen.numberedOptions
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(screen.lines.enumerated()), id: \.offset) { index, line in
                        let label = Text(line.text)
                            .font(.system(size: 12.5, weight: line.bold ? .semibold : .regular, design: .monospaced))
                            .foregroundStyle(line.selected ? Theme.ink : (line.dimmed ? Theme.dim : Theme.label))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .padding(.horizontal, 8)
                            .frame(maxWidth: .infinity, minHeight: 18, alignment: .leading)
                            .background(line.selected ? Theme.accent.opacity(0.28) : .clear, in: RoundedRectangle(cornerRadius: 5))
                            .accessibilityAddTraits(line.selected ? .isSelected : [])
                            .contentShape(Rectangle())
                        Group {
                            if choices.contains(index) {
                                Button { engine.highlight(index, in: screen, for: id) } label: { label }
                                    .buttonStyle(SoftButton(radius: 5))
                                    .help(localized("Click to highlight this option and press Return to select it"))
                            } else {
                                label
                            }
                        }
                        .id(index)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
            }
            .onChange(of: screen.selectedIndex, initial: true) { _, index in
                if let index { reader.scrollTo(index) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct TerminalControls: View {
    @EnvironmentObject private var ui: Launcher
    @EnvironmentObject private var engine: DeckEngine
    let id: UUID
    @State private var line = ""
    @FocusState private var focused: Bool

    private var input: InputRequest? { engine.inputRequests[id] }
    private var secure: Bool { input == .line(secure: true) }
    private var keyboardMode: Bool { input?.isMenu == true || input == .keys }
    private var instruction: String {
        if case .menu(let screen) = input, !screen.numberedOptions.isEmpty {
            return localized("Click a row or use the arrow keys")
        }
        return localized("Use the keyboard to navigate")
    }

    var body: some View {
        VStack(spacing: 0) {
            Rule()
            HStack(spacing: 8) {
                Image(systemName: "keyboard")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(input == nil ? Theme.dim : Theme.gold)
                if keyboardMode {
                    Text(input?.title ?? localized("Input Needed"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.gold)
                    Text(instruction)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.dim)
                    Spacer()
                    Glyph("arrow.up", localized("Up"), filled: true) { engine.sendKey(.up, to: id) }
                    Glyph("arrow.down", localized("Down"), filled: true) { engine.sendKey(.down, to: id) }
                    ShortcutButton(title: localized("Cancel"), keys: "⎋", tint: Theme.label) { engine.sendKey(.escape, to: id) }
                    ShortcutButton(title: input?.isMenu == true ? localized("Select") : localized("Enter"), keys: "↩", tint: Theme.accent) {
                        engine.sendKey(.enter, to: id)
                    }
                } else {
                    Group {
                        if secure {
                            SecureField(localized("Hidden input"), text: $line)
                        } else {
                            TextField(input == nil ? localized("Type in terminal…") : localized("Enter a response"), text: $line)
                        }
                    }
                    .font(.system(size: 12.5, design: .monospaced))
                    .textFieldStyle(.plain)
                    .focused($focused)
                    .onSubmit { submit() }
                    .padding(.horizontal, 9)
                    .frame(height: 28)
                    .background(Theme.ink.opacity(0.065), in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(focused ? Theme.accent : Theme.rule))
                    .accessibilityLabel(localized("Terminal Input"))
                    ShortcutButton(title: localized("Send"), keys: "↩", tint: Theme.accent) { submit() }
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 43)
            .background(input == nil ? Theme.surface : Theme.gold.opacity(0.045))
        }
        .onChange(of: input, initial: true) { old, next in
            if case .line = next {
                if old != next { line = "" }
                if !ui.findingLog && !ui.actionsOpen { focused = true }
            } else if next != nil {
                line = ""
                ui.findingLog = false
            }
        }
        .onChange(of: ui.findingLog) { _, finding in
            if !finding, case .line = input { focused = true }
        }
    }

    private func submit() {
        ui.attempt {
            try engine.sendLine(line, to: id)
            line = ""
        }
    }
}
