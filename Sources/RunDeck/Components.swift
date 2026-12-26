import SwiftUI
import RunDeckCore

extension IconTint {
    var color: Color {
        switch self {
        case .red: Theme.danger
        case .coral: Theme.adaptive(light: 0xAF482C, dark: 0xFFA185)
        case .orange: Theme.adaptive(light: 0xB75413, dark: 0xFA9169)
        case .gold: Theme.gold
        case .green: Theme.green
        case .mint: Theme.adaptive(light: 0x087669, dark: 0x6ED4C4)
        case .sky: Theme.adaptive(light: 0x08759F, dark: 0x8CD4FF)
        case .blue: Theme.adaptive(light: 0x1664C2, dark: 0x69B0FF)
        case .indigo: Theme.accent
        case .violet: Theme.adaptive(light: 0x7345B7, dark: 0xBD9EFF)
        case .pink: Theme.adaptive(light: 0xBE3569, dark: 0xFA80A3)
        case .silver: Theme.adaptive(light: 0x586477, dark: 0xD9D9D9)
        }
    }
}

extension RunStatus {
    var color: Color {
        switch self {
        case .running: Theme.adaptive(light: 0x1963B6, dark: 0x6EB8FF)
        case .succeeded: Theme.green
        case .stopped: Theme.dim
        case .interrupted: Theme.gold
        case .failed: Theme.danger
        }
    }

    var symbol: String {
        switch self {
        case .succeeded: "checkmark.circle.fill"
        case .failed: "xmark.circle.fill"
        case .running: "circle.dotted"
        case .stopped: "stop.circle.fill"
        case .interrupted: "exclamationmark.triangle.fill"
        }
    }
}

struct Rule: View {
    var body: some View { Theme.rule.frame(height: 1) }
}

struct Logo: View {
    var size: CGFloat = 20
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.66, green: 0.61, blue: 1),
                                              Color(red: 0.39, green: 0.32, blue: 0.95)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            Path { path in
                path.move(to: CGPoint(x: size * 0.25, y: size * 0.29))
                path.addLine(to: CGPoint(x: size * 0.46, y: size * 0.5))
                path.addLine(to: CGPoint(x: size * 0.25, y: size * 0.71))
                path.move(to: CGPoint(x: size * 0.54, y: size * 0.71))
                path.addLine(to: CGPoint(x: size * 0.76, y: size * 0.71))
            }
            .stroke(.white, style: .init(lineWidth: size * 0.105, lineCap: .round, lineJoin: .round))
        }
        .frame(width: size, height: size)
    }
}

struct CommandTile: View {
    @EnvironmentObject private var ui: Launcher
    let icon: CommandIcon
    var customID: UUID? = nil
    var tint: IconTint? = nil
    var subIcon: IconBadge? = nil
    var size: CGFloat = 34
    var body: some View {
        mainIcon.overlay(alignment: .topTrailing) {
            if let subIcon {
                let diameter = max(13, (size * 0.54).rounded())
                BadgeIcon(badge: subIcon, size: diameter)
                    .overlay(Circle().stroke(Theme.raised, lineWidth: 1.3))
                    .shadow(color: Theme.shadow, radius: 1, y: 0.5)
                    .offset(x: 3, y: -3)
                    .allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder private var mainIcon: some View {
        let tile = RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
        if let customID, let image = ui.image(for: customID) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        } else {
            symbol(tile)
        }
    }

    private func symbol(_ tile: RoundedRectangle) -> some View {
        let color = (tint ?? icon.tint).color
        return Image(systemName: icon.symbol)
            .font(.system(size: size * 0.46, weight: .medium))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(tile.fill(LinearGradient(colors: [color.opacity(0.24), color.opacity(0.09)],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing)))
            .overlay(tile.strokeBorder(color.opacity(0.16)))
            .accessibilityHidden(true)
    }
}

extension CommandTile {
    init(_ command: DeckCommand, size: CGFloat) {
        self.init(icon: command.icon, customID: command.customIconID, tint: command.iconTint,
                  subIcon: command.subIcon, size: size)
    }

    init(_ group: DeckGroup, size: CGFloat) {
        self.init(icon: group.icon ?? .folder, customID: group.customIconID, tint: group.iconTint,
                  subIcon: group.subIcon, size: size)
    }
}

extension CommandIcon {
    var badgeName: String { self == .apple ? "iOS" : name }
}

struct BadgeIcon: View {
    let badge: IconBadge
    let size: CGFloat

    var body: some View {
        let color = (badge.tint ?? badge.icon.tint).color
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .overlay {
                if badge.icon == .android {
                    // The catalog's Android phone silhouette looks too similar to Phone at badge size.
                    AndroidMark().fill(Theme.raised, style: FillStyle(eoFill: true))
                        .frame(width: size * 0.78, height: size * 0.78)
                } else {
                    Image(systemName: badge.icon.symbol)
                        .resizable().scaledToFit()
                        .fontWeight(.semibold)
                        .frame(width: size * 0.64, height: size * 0.64)
                        .foregroundStyle(Theme.raised)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(badge.icon.badgeName)
    }
}

private struct AndroidMark: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: 0.81))
        path.addQuadCurve(to: CGPoint(x: 0.22, y: 0.39), control: CGPoint(x: 0.02, y: 0.53))
        path.addLine(to: CGPoint(x: 0.11, y: 0.2))
        path.addLine(to: CGPoint(x: 0.18, y: 0.16))
        path.addLine(to: CGPoint(x: 0.29, y: 0.35))
        path.addQuadCurve(to: CGPoint(x: 0.71, y: 0.35), control: CGPoint(x: 0.5, y: 0.26))
        path.addLine(to: CGPoint(x: 0.82, y: 0.16))
        path.addLine(to: CGPoint(x: 0.89, y: 0.2))
        path.addLine(to: CGPoint(x: 0.78, y: 0.39))
        path.addQuadCurve(to: CGPoint(x: 1, y: 0.81), control: CGPoint(x: 0.98, y: 0.53))
        path.closeSubpath()
        for x in [0.23, 0.65] {
            path.addEllipse(in: CGRect(x: x, y: 0.54, width: 0.12, height: 0.12))
        }
        return path.applying(CGAffineTransform(scaleX: rect.width, y: rect.height))
    }
}

struct KeyCaps: View {
    var keys: String
    init(_ keys: String) { self.keys = keys }
    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                Text(String(key))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.label)
                    .frame(width: 19, height: 19)
                    .background(Theme.ink.opacity(0.09), in: RoundedRectangle(cornerRadius: 4))
            }
        }
    }
}

struct SoftButton: ButtonStyle {
    var color: Color = Theme.ink
    var filled = false
    var radius: CGFloat = 7

    func makeBody(configuration: Configuration) -> some View {
        Contents(configuration: configuration, style: self)
    }

    private struct Contents: View {
        let configuration: ButtonStyle.Configuration
        let style: SoftButton
        @State private var hovering = false
        @Environment(\.isEnabled) private var enabled
        var body: some View {
            configuration.label
                .contentShape(Rectangle())
                .background(style.color.opacity(configuration.isPressed ? 0.24 : (hovering ? 0.15 : (style.filled ? 0.09 : 0))),
                            in: RoundedRectangle(cornerRadius: style.radius, style: .continuous))
                .opacity(enabled ? 1 : 0.4)
                .onHover { hovering = $0 }
        }
    }
}

struct Glyph: View {
    let name: String
    let help: String
    var color = Theme.label
    var filled = false
    var size: CGFloat = 28
    let action: () -> Void

    init(_ name: String, _ help: String, color: Color = Theme.label,
         filled: Bool = false, size: CGFloat = 28, action: @escaping () -> Void) {
        self.name = name
        self.help = help
        self.color = color
        self.filled = filled
        self.size = size
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: size * 0.48, weight: .medium))
                .foregroundStyle(color)
                .frame(width: size, height: size)
        }
        .buttonStyle(SoftButton(color: color, filled: filled))
        .help(help)
        .accessibilityLabel(help)
    }
}

struct ShortcutButton: View {
    var title: String
    var keys: String
    var tint = Theme.ink
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Text(title).foregroundStyle(tint)
                KeyCaps(keys)
            }
            .padding(.horizontal, 7)
            .frame(height: 29)
        }
        .buttonStyle(SoftButton(color: tint))
    }
}

struct StopRunButton: View {
    @EnvironmentObject private var engine: DeckEngine
    let run: RunRecord
    var showsTitle = false

    var body: some View {
        let stopping = engine.stopping.contains(run.id)
        let label = stopping ? localized("Stopping") : localized("Stop")
        Button {
            engine.stop(run.id)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "stop.fill").font(.system(size: 10.5, weight: .semibold))
                if showsTitle {
                    Text(label).font(.system(size: 12, weight: .medium))
                }
            }
            .foregroundStyle(Theme.danger)
            .frame(width: showsTitle ? 62 : 24, height: showsTitle ? 27 : 24)
        }
        .buttonStyle(SoftButton(color: Theme.danger, filled: true))
        .disabled(stopping)
        .help("\(run.command.name) \(label)")
        .accessibilityLabel("\(run.command.name) \(label)")
    }
}

struct StatePill: View {
    @EnvironmentObject private var engine: DeckEngine
    let run: RunRecord
    var stopping = false
    var body: some View {
        let input = engine.inputRequests[run.id]
        let color = stopping ? Theme.dim : (input == nil ? run.status.color : Theme.gold)
        HStack(spacing: 5) {
            if input != nil && !stopping {
                Image(systemName: "keyboard").font(.system(size: 11))
            } else if run.status == .running {
                ProgressView().controlSize(.mini)
            } else {
                Image(systemName: run.status.symbol).font(.system(size: 11))
            }
            Text(stopping ? localized("Stopping") : input?.title ?? run.status.title)
                .font(.system(size: 11.5, weight: .medium))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .frame(height: 23)
        .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 6))
        .fixedSize()
    }
}

struct Footer<Content: View>: View {
    @EnvironmentObject private var ui: Launcher
    @State private var menuButtonFrame = CGRect.zero
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            Rule()
            HStack(spacing: 4) {
                Button { ui.openSettings(menuButtonFrame) } label: {
                    HStack(spacing: 6) {
                        Logo()
                        if !ui.narrow {
                            Text("RunDeck").foregroundStyle(Theme.label).fontWeight(.semibold)
                        }
                        Image(systemName: "chevron.up").font(.system(size: 9, weight: .semibold)).foregroundStyle(Theme.dim)
                    }
                    .frame(height: 30)
                    .padding(.horizontal, 6)
                }
                .buttonStyle(SoftButton())
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("launcherPanel")) } action: {
                    menuButtonFrame = $0
                }
                .help(localized("RunDeck menu"))
                .accessibilityLabel(localized("RunDeck menu"))
                if ui.screen == .list {
                    Button { ui.openProjectLink(.coffee) } label: {
                        HStack(spacing: 5) {
                            Image(systemName: ProjectLink.coffee.symbol)
                            if ui.panelSize.width >= 730 { Text(localized("Buy a Coffee")) }
                        }
                        .foregroundStyle(Theme.gold)
                        .padding(.horizontal, 7)
                        .frame(height: 27)
                    }
                    .buttonStyle(SoftButton(color: Theme.gold))
                    .accessibilityLabel(ProjectLink.coffee.title)
                    .help("\(ProjectLink.coffee.title) · buymeacoffee.com/dongkkase")
                }
                content()
            }
            .font(.system(size: 12, weight: .medium))
            .padding(.leading, 11)
            .padding(.trailing, 18)
            .frame(height: 44)
            .background(Theme.ink.opacity(0.022))
        }
    }
}

struct ActionsButton: View {
    @EnvironmentObject private var ui: Launcher
    var body: some View {
        HStack(spacing: 4) {
            Theme.rule.frame(width: 1, height: 15)
            ShortcutButton(title: localized("Actions"), keys: "⌘K", tint: Theme.label) { ui.toggleActions(fromFooter: true) }
        }
    }
}

struct BlankState: View {
    let icon: String
    let title: String
    let message: String
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 31, weight: .light)).foregroundStyle(Theme.dim)
            Text(title).font(.system(size: 15, weight: .semibold))
            Text(message).font(.system(size: 13)).foregroundStyle(Theme.dim)
        }
    }
}
