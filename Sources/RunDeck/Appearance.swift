import SwiftUI
import RunDeckCore

enum PanelTheme: String, CaseIterable {
    case system, light, dark, glass

    var name: String {
        switch self {
        case .system: localized("System")
        case .light: localized("Light")
        case .dark: localized("Dark")
        case .glass: localized("Liquid Glass")
        }
    }

    var symbol: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max"
        case .dark: "moon.stars"
        case .glass: "drop"
        }
    }

    var appearance: NSAppearance? {
        switch self {
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        case .glass, .system: nil
        }
    }
}

enum Theme {
    static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let value = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(value >> 16) / 255, green: CGFloat((value >> 8) & 255) / 255,
                           blue: CGFloat(value & 255) / 255, alpha: 1)
        })
    }

    static let top = adaptive(light: 0xFCFCFE, dark: 0x27272B)
    static let surface = adaptive(light: 0xF2F2F6, dark: 0x202020)
    static let raised = adaptive(light: 0xFFFFFF, dark: 0x2E2E32)
    static let ink = adaptive(light: 0x151521, dark: 0xFFFFFF)
    static let label = adaptive(light: 0x393943, dark: 0xC9C9C9)
    static let dim = adaptive(light: 0x64646F, dark: 0xA1A1A9)
    static let rule = ink.opacity(0.1)
    static let accent = adaptive(light: 0x5147BB, dark: 0xA19EFF)
    static let danger = adaptive(light: 0xBD2B38, dark: 0xFF7373)
    static let green = adaptive(light: 0x107349, dark: 0x61DB9C)
    static let gold = adaptive(light: 0x935B00, dark: 0xFFC259)
    static let terminal = adaptive(light: 0xFFFFFF, dark: 0x131416)
    static let well = adaptive(light: 0xE8E8EE, dark: 0x1F1F22)
    static let shade = adaptive(light: 0x717589, dark: 0x000000).opacity(0.46)
    static let shadow = adaptive(light: 0x575969, dark: 0x000000).opacity(0.34)
}

extension View {
    func raisedSurface(radius: CGFloat, shadow: CGFloat = 16, border: Color = Theme.rule) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(shape.fill(Theme.raised).shadow(color: Theme.shadow, radius: shadow, y: shadow / 2))
            .overlay(shape.strokeBorder(border).allowsHitTesting(false))
    }
}

struct PanelBackground: View {
    let theme: PanelTheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        if theme == .glass {
            GlassPanel(reduceTransparency: reduceTransparency)
        } else {
            LinearGradient(colors: [Theme.top, Theme.surface], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}

struct GlassPanel: View {
    let reduceTransparency: Bool

    var body: some View {
        ZStack {
            if !reduceTransparency {
                GlassBackdrop().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            LinearGradient(colors: [Theme.adaptive(light: 0xF8F9FF, dark: 0x222438),
                                    Theme.adaptive(light: 0xEDF2FA, dark: 0x171E2C)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .opacity(reduceTransparency ? 1 : 0.33)
            RadialGradient(colors: [Theme.accent.opacity(0.2), .clear],
                           center: .topLeading, startRadius: 0, endRadius: 400)
            RadialGradient(colors: [Color.cyan.opacity(0.15), .clear],
                           center: .bottomTrailing, startRadius: 0, endRadius: 380)
        }
        .allowsHitTesting(false)
    }
}

private struct GlassBackdrop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = 18
            glass.style = .regular
            return glass
        }
        #endif
        let blur = NSVisualEffectView()
        blur.blendingMode = .behindWindow
        blur.material = .popover
        blur.state = .active
        return blur
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
