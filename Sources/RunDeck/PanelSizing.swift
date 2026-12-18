import SwiftUI
import RunDeckCore

struct PanelPreferences {
    let defaults: UserDefaults

    var theme: PanelTheme {
        get { defaults.string(forKey: "panelTheme").flatMap(PanelTheme.init(rawValue:)) ?? .dark }
        nonmutating set { defaults.set(newValue.rawValue, forKey: "panelTheme") }
    }

    var size: NSSize? {
        get {
            guard let values = defaults.array(forKey: "panelSize") as? [Double],
                  values.count == 2, values.allSatisfy({ $0.isFinite && $0 > 0 }) else { return nil }
            return NSSize(width: values[0], height: values[1])
        }
        nonmutating set {
            guard let size = newValue else {
                defaults.removeObject(forKey: "panelSize")
                return
            }
            defaults.set([Double(size.width), Double(size.height)], forKey: "panelSize")
        }
    }
}

enum PanelPreset: String, CaseIterable {
    case automatic, compact, regular, large

    var name: String {
        switch self {
        case .automatic: localized("Automatic")
        case .compact: localized("Small")
        case .regular: localized("Default")
        case .large: localized("Large")
        }
    }

    @MainActor var size: NSSize? {
        switch self {
        case .automatic: nil
        case .compact: PanelView.minimumSize
        case .regular: PanelView.size
        case .large: NSSize(width: 920, height: 680)
        }
    }
}

extension LauncherPanel {
    // SwiftUI measures down from the panel's top. NSMenu needs its top-left corner
    // in screen coordinates, which run up from the bottom of the screen.
    func menuOrigin(for size: NSSize, button: CGRect, in visibleFrame: NSRect) -> NSPoint {
        let area = visibleFrame.insetBy(dx: 8, dy: 8)
        let gap: CGFloat = 6
        var x = frame.minX + button.minX
        var y = frame.maxY - button.minY + gap + size.height
        if y > area.maxY {
            let below = frame.maxY - button.maxY - gap
            if below - size.height >= area.minY {
                y = below
            } else {
                // Keep the pointer away from menu items when neither side has room.
                x = frame.minX + button.maxX + gap
            }
        }
        return NSPoint(x: max(area.minX, min(x, area.maxX - size.width)),
                       y: min(area.maxY, max(y, area.minY + size.height)))
    }

    // Only explicit user resizes change the preference. On a smaller screen the preferred
    // size is temporarily clamped, so the panel can return to its size on the larger screen.
    static func bounded(_ size: NSSize, in area: NSRect) -> NSSize {
        NSSize(width: min(area.width, max(PanelView.minimumSize.width, size.width.rounded())),
               height: min(area.height, max(PanelView.minimumSize.height, size.height.rounded())))
    }

    func position(below anchor: CGFloat, in area: NSRect) {
        guard let launcher else { return }
        sizingArea = area
        let size = Self.bounded(preferences.size ?? PanelView.preferredSize(for: launcher, availableHeight: area.height), in: area)
        minSize = Self.bounded(PanelView.minimumSize, in: area)
        maxSize = area.size
        let left = max(area.minX, min(round(anchor - size.width / 2), area.maxX - size.width))
        fit(size, topLeft: NSPoint(x: left, y: area.maxY))
    }

    func applyTheme(_ theme: PanelTheme) {
        appearance = theme.appearance
        launcher?.theme = theme
    }

    func syncSize() {
        if launcher?.panelSize != frame.size { launcher?.panelSize = frame.size }
    }

    func saveSize() {
        syncSize()
        preferences.size = frame.size
    }

    func handleGrip(_ event: NSEvent) -> Bool {
        switch event.type {
        case .leftMouseDown:
            cornerDrag = nil
            let point = event.locationInWindow
            guard point.x >= frame.width - 18, point.y <= 18, let area = sizingArea else { return false }
            launcher?.actionAnchor = nil
            cornerDrag = (convertPoint(toScreen: point), frame, area)
        case .leftMouseDragged:
            guard let drag = cornerDrag else { return false }
            let point = convertPoint(toScreen: event.locationInWindow)
            let requested = NSSize(width: drag.frame.width + point.x - drag.origin.x,
                                   height: drag.frame.height - point.y + drag.origin.y)
            let size = Self.bounded(requested, in: drag.area)
            let left = max(drag.area.minX, min(drag.frame.minX, drag.area.maxX - size.width))
            let top = min(drag.area.maxY, max(drag.frame.maxY, drag.area.minY + size.height))
            fit(size, topLeft: NSPoint(x: left, y: top))
        case .leftMouseUp:
            guard let drag = cornerDrag else { return false }
            if frame.size != drag.frame.size { saveSize() }
            cornerDrag = nil
        default:
            return false
        }
        return true
    }
}

// The panel also has native resize edges. This larger target gives the borderless
// window a visible grip and keeps the top edge anchored under the menu bar.
struct ResizeGrip: NSViewRepresentable {
    func makeNSView(context: Context) -> Grip { Grip() }
    func updateNSView(_ nsView: Grip, context: Context) {}

    final class Grip: NSView {
        override func resetCursorRects() {
            if #available(macOS 15, *) {
                addCursorRect(bounds, cursor: .frameResize(position: .bottomRight, directions: .all))
            } else {
                addCursorRect(bounds, cursor: .crosshair)
            }
        }

        override func draw(_ dirtyRect: NSRect) {
            NSColor.labelColor.withAlphaComponent(0.34).setStroke()
            let path = NSBezierPath()
            path.lineCapStyle = .round
            path.lineWidth = 1.25
            for offset: CGFloat in [0, 4] {
                path.move(to: NSPoint(x: 2 + offset, y: 8))
                path.line(to: NSPoint(x: 10, y: 16 - offset))
            }
            path.stroke()
        }
    }
}
