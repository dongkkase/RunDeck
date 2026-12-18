import SwiftUI
import RunDeckCore

enum DropZone: Hashable {
    case viewport
    case command(UUID)
    case heading(UUID?)
    case groupBody(UUID?)
    case section(UUID)
}

enum DragItem {
    case command(DeckCommand)
    case group(DeckGroup)

    var id: UUID {
        switch self {
        case .command(let command): command.id
        case .group(let group): group.id
        }
    }

    var name: String {
        switch self {
        case .command(let command): command.name
        case .group(let group): group.name
        }
    }

    var icon: CommandIcon {
        switch self {
        case .command(let command): command.icon
        case .group(let group): group.icon ?? .folder
        }
    }

    var iconTint: IconTint? {
        switch self {
        case .command(let command): command.iconTint
        case .group(let group): group.iconTint
        }
    }

    var customIconID: UUID? {
        switch self {
        case .command(let command): command.customIconID
        case .group(let group): group.customIconID
        }
    }
}

private struct DropFrames: PreferenceKey {
    static let defaultValue: [DropZone: CGRect] = [:]

    static func reduce(value: inout [DropZone: CGRect], nextValue: () -> [DropZone: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, next in next })
    }
}

extension View {
    func dropZone(_ zone: DropZone) -> some View {
        background {
            GeometryReader { geometry in
                Color.clear.preference(key: DropFrames.self, value: [zone: geometry.frame(in: .named("commandList"))])
            }
        }
    }

    func deckDragSurface(_ ui: Launcher) -> some View {
        coordinateSpace(name: "commandList")
            .onPreferenceChange(DropFrames.self) { frames in
                ui.drag.updateFrames(frames)
            }
            .overlay { DragFeedback(drag: ui.drag).allowsHitTesting(false).accessibilityHidden(true) }
            .onDisappear { ui.drag.reset() }
    }
}

// The click and drag gestures are mutually exclusive. Moving a command must
// never activate its button, even if the pointer returns to the source.
struct MovableButtonStyle: PrimitiveButtonStyle {
    @EnvironmentObject private var ui: Launcher
    let item: DragItem?

    func makeBody(configuration: Configuration) -> some View {
        if let item {
            let move = DragGesture(minimumDistance: 5, coordinateSpace: .named("commandList"))
                .onChanged { event in
                    ui.drag.track(item, at: event.location, in: ui)
                }
                .onEnded { event in
                    ui.drag.drop(at: event.location, in: ui)
                }
            let click = TapGesture().onEnded { configuration.trigger() }
            configuration.label
                .contentShape(Rectangle())
                .gesture(move.exclusively(before: click))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { configuration.trigger() }
                .accessibilityHint(localized("Drag to reorder"))
        } else {
            Button(configuration).buttonStyle(.plain)
        }
    }
}

@MainActor
final class DeckDrag: ObservableObject {
    enum Placement {
        case command(CommandPlacement)
        case group(UUID)
    }

    struct Destination {
        let placement: Placement
        let marker: CGRect
        var isGroup = false
    }

    struct Preview {
        let item: DragItem
        let point: CGPoint
        let source: CGRect?
        let target: Destination?
    }

    @Published private(set) var preview: Preview?
    private(set) var frames: [DropZone: CGRect] = [:]
    private var cancelled = false
    private var mode: DeckLayout = .list
    private var favoritesOnly = false
    private var scrollTask: Task<Void, Never>?
    weak var scrollAnchor: NSView?

    func updateFrames(_ newFrames: [DropZone: CGRect]) {
        frames = newFrames
        if let current = preview { update(current.item, current.point) }
    }

    func track(_ item: DragItem, at point: CGPoint, in ui: Launcher) {
        guard !cancelled, ui.visible, !ui.history, ui.screen == .list, ui.prompt == nil, !ui.actionsOpen else { return }
        mode = ui.layout
        favoritesOnly = ui.groupFilter == .favorites
        update(item, point)
        if scrollTask == nil {
            scrollTask = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(32))
                    guard let self, let point = self.preview?.point else { return }
                    self.scrollIfNeeded(at: point)
                }
            }
        }
    }

    private func update(_ item: DragItem, _ point: CGPoint) {
        let source: CGRect?
        switch item {
        case .command: source = frames[.command(item.id)]
        case .group: source = frames[.section(item.id)]
        }
        preview = Preview(item: item, point: point, source: source,
                          target: destination(at: point, for: item))
    }

    func drop(at point: CGPoint, in ui: Launcher) {
        defer { reset() }
        guard !cancelled, let item = preview?.item, ui.visible, !ui.history,
              ui.screen == .list, !ui.actionsOpen, ui.prompt == nil,
              let target = destination(at: point, for: item) else { return }
        ui.attempt {
            switch target.placement {
            case .command(let placement):
                try ui.engine.moveCommand(item.id, to: placement, favoritesOnly: favoritesOnly)
                ui.selection = item.id
            case .group(let anchor):
                let groups = ui.engine.groups
                guard let from = groups.firstIndex(where: { $0.id == item.id }),
                      let to = groups.firstIndex(where: { $0.id == anchor }) else { return }
                try ui.engine.moveGroup(item.id, by: to - from)
                ui.revealGroup = item.id
            }
        }
    }

    func cancel() {
        reset()
        cancelled = true
    }

    func reset() {
        scrollTask?.cancel()
        scrollTask = nil
        preview = nil
        cancelled = false
    }

    private func destination(at point: CGPoint, for item: DragItem) -> Destination? {
        guard let viewport = frames[.viewport], viewport.contains(point) else { return nil }
        if case .group(let group) = item {
            guard let from = frames[.section(group.id)] else { return nil }
            for (zone, rect) in frames {
                guard case .section(let other) = zone, group.id != other,
                      rect.insetBy(dx: 0, dy: -1).contains(point) else { continue }
                let edge = from.minY < rect.minY ? rect.maxY : rect.minY
                let y = max(viewport.minY + 2, min(viewport.maxY - 2, edge))
                return Destination(placement: .group(other),
                                   marker: CGRect(x: rect.minX + 3, y: y - 1.5, width: rect.width - 6, height: 3))
            }
            return nil
        }
        let grid = mode != .list
        var body: Destination?
        for (zone, rect) in frames {
            switch zone {
            case .command(let id):
                let hit = rect.insetBy(dx: grid ? -mode.gap / 2 : 0, dy: grid ? -mode.gap / 2 : -1)
                guard hit.contains(point) else { continue }
                guard id != item.id else { return nil }
                let before = grid ? point.x < rect.midX : point.y < rect.midY
                let line: CGRect
                if grid {
                    let x = before ? rect.minX - 2 : rect.maxX + 2
                    line = CGRect(x: x - 1.5, y: rect.minY + 3, width: 3, height: rect.height - 6)
                } else {
                    let y = before ? rect.minY : rect.maxY
                    line = CGRect(x: rect.minX + 3, y: y - 1.5, width: rect.width - 6, height: 3)
                }
                return Destination(placement: .command(before ? .before(id) : .after(id)), marker: line)
            case .heading(let groupID):
                if rect.contains(point) && !favoritesOnly {
                    return Destination(placement: .command(.endOfGroup(groupID)), marker: rect, isGroup: true)
                }
            case .groupBody(let groupID):
                if rect.contains(point) && !favoritesOnly {
                    body = Destination(placement: .command(.endOfGroup(groupID)), marker: rect, isGroup: true)
                }
            case .viewport, .section:
                continue
            }
        }
        return body
    }

    private func scrollIfNeeded(at point: CGPoint) {
        guard let viewport = frames[.viewport], viewport.contains(point),
              let scroll = scrollAnchor?.enclosingScrollView, let document = scroll.documentView else { return }
        let bounds = scroll.contentView.bounds
        let distance = min(0, point.y - viewport.minY - 28) + max(0, point.y - viewport.maxY + 28)
        guard distance != 0 else { return }
        let delta = (document.isFlipped ? 1 : -1) * distance * 0.55
        let y = max(0, min(bounds.minY + delta, document.frame.height - bounds.height))
        if y != bounds.minY {
            scroll.contentView.scroll(to: NSPoint(x: bounds.minX, y: y))
            scroll.reflectScrolledClipView(scroll.contentView)
        }
    }
}

struct ScrollAnchor: NSViewRepresentable {
    let drag: DeckDrag
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        drag.scrollAnchor = view
        return view
    }
    func updateNSView(_ view: NSView, context: Context) {}
}

private struct DragFeedback: View {
    @ObservedObject var drag: DeckDrag

    var body: some View {
        if let preview = drag.preview, let viewport = drag.frames[.viewport] {
            GeometryReader { geometry in
                ZStack(alignment: .topLeading) {
                    if let source = preview.source {
                        RoundedRectangle(cornerRadius: 10)
                            .fill(.black.opacity(0.33))
                            .frame(width: source.width, height: source.height)
                            .position(x: source.midX, y: source.midY)
                    }
                    if let target = preview.target {
                        let rect = target.marker
                        if target.isGroup {
                            RoundedRectangle(cornerRadius: 7)
                                .fill(Theme.accent.opacity(0.14))
                                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Theme.accent, lineWidth: 1.5))
                                .frame(width: rect.width, height: rect.height)
                                .position(x: rect.midX, y: rect.midY)
                        } else {
                            Capsule().fill(Theme.accent)
                                .frame(width: rect.width, height: rect.height)
                                .position(x: rect.midX, y: rect.midY)
                        }
                    }
                }
                .mask(Rectangle().path(in: viewport))
                HStack(spacing: 8) {
                    CommandTile(icon: preview.item.icon, customID: preview.item.customIconID,
                                tint: preview.item.iconTint, size: 23)
                    Text(preview.item.name).font(.system(size: 12.5, weight: .medium)).lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(7)
                .frame(width: 166)
                .raisedSurface(radius: 10, shadow: 9, border: Theme.accent.opacity(0.7))
                .position(x: min(geometry.size.width - 91, max(91, preview.point.x + 88)),
                          y: min(geometry.size.height - 25, max(25, preview.point.y + 28)))
            }
        }
    }
}
