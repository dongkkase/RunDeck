import SwiftUI
import RunDeckCore

enum ActionAnchor {
    case point(CGPoint)
    case tile(CGRect)
    case footer

    func origin(for menu: CGSize, in bounds: CGRect) -> CGPoint {
        let area = bounds.insetBy(dx: 10, dy: 10)
        let rightmost = area.maxX - menu.width
        let lowest = area.maxY - menu.height
        let x: CGFloat
        let y: CGFloat
        switch self {
        case .point(let point):
            let right = bounds.minX + point.x + 5
            let left = bounds.minX + point.x - menu.width - 5
            x = right <= rightmost ? right : left
            y = bounds.minY + point.y - 13
        case .tile(let rect):
            let right = bounds.minX + rect.maxX + 6
            let left = bounds.minX + rect.minX - menu.width - 6
            if right <= rightmost || (left < area.minX && rect.midX <= bounds.width / 2) {
                x = right
            } else {
                x = left
            }
            y = bounds.minY + rect.minY
        case .footer:
            x = bounds.maxX - menu.width - 12
            y = bounds.maxY - menu.height - 47
        }
        return CGPoint(x: max(area.minX, min(x, rightmost)), y: max(area.minY, min(y, lowest)))
    }
}

// Measure the actual menu on each layout pass. The number of available
// actions can change while a command finishes or the panel resizes.
struct ActionMenuLayout: Layout {
    let anchor: ActionAnchor

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let menu = subviews.first else { return }
        let size = menu.sizeThatFits(.unspecified)
        menu.place(at: anchor.origin(for: size, in: bounds), anchor: .topLeading, proposal: ProposedViewSize(size))
    }
}

struct RowActionsButton: View {
    @EnvironmentObject private var ui: Launcher
    let row: DeckRow
    var size: CGFloat = 28

    var body: some View {
        GeometryReader { geometry in
            Glyph("ellipsis", localized("More Actions (⌘K)"), size: size) {
                let frame = geometry.frame(in: .named("commandList"))
                ui.showActions(for: row, at: CGPoint(x: frame.midX, y: frame.midY))
            }
        }
        .frame(width: size, height: size)
    }
}

extension Launcher {
    func showActions(for row: DeckRow, at point: CGPoint) {
        selection = row.id
        actionIndex = 0
        actionAnchor = .point(point)
    }

    func handleContextClick(at point: CGPoint) -> Bool {
        guard screen == .list, prompt == nil, !iconPickerOpen, drag.preview == nil else { return false }
        if actionsOpen && actionFrame.contains(point) { return true }
        if drag.frames[.viewport]?.contains(point) == true,
           let row = sections.lazy.flatMap(\.visibleRows).first(where: {
               drag.frames[.command($0.id)]?.contains(point) == true
           }) {
            showActions(for: row, at: point)
            return true
        }
        if actionsOpen {
            actionAnchor = nil
            return true
        }
        return false
    }

    func toggleActions(fromFooter: Bool = false) {
        if actionsOpen { actionAnchor = nil; return }
        actionIndex = 0
        guard !fromFooter, screen == .list, let row = currentRow,
              let rect = drag.frames[.command(row.id)], let viewport = drag.frames[.viewport],
              rect.intersects(viewport) else {
            actionAnchor = .footer
            return
        }
        let visible = rect.intersection(viewport)
        if layout == .list {
            actionAnchor = .point(CGPoint(x: visible.maxX - 36, y: visible.midY))
        } else {
            actionAnchor = .tile(visible)
        }
    }
}
