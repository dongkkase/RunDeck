import SwiftUI
import RunDeckCore

struct LogScreen: View {
    @EnvironmentObject private var ui: Launcher
    @EnvironmentObject private var engine: DeckEngine
    let run: RunRecord
    @State private var snapshot: LogSnapshot?
    @State private var loadError: String?
    @State private var follow = true
    @State private var search = ""
    @State private var match = 0
    @State private var matches = 0
    @FocusState private var focusSearch: Bool

    private var file: URL { engine.logURL(run.id) }
    private var running: Bool { run.status == .running }
    private var menu: TerminalScreen? {
        if case .menu(let screen) = engine.inputRequests[run.id] { return screen }
        return nil
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rule()
            if ui.findingLog { findBar; Rule() }
            terminal
            if running && run.command.usesTerminal && !engine.stopping.contains(run.id) {
                TerminalControls(id: run.id)
            }
            if snapshot?.truncated == true && menu == nil {
                Rule()
                HStack {
                    Text(localized("Only the last 256 KB are shown, searched and copied."))
                        .foregroundStyle(Theme.dim)
                    Spacer()
                    Button(localized("Open Full Log")) { openLog() }.buttonStyle(.plain).foregroundStyle(Theme.accent)
                }
                .font(.system(size: 11.5))
                .padding(.horizontal, 18)
                .frame(height: 29)
            }
            Footer {
                if let size = snapshot?.size {
                    Text(Int64(size).formatted(.byteCount(style: .file).locale(AppLanguage.current.locale)))
                        .font(.system(size: 11)).foregroundStyle(Theme.dim)
                }
                Spacer()
                Glyph("doc.text", localized("Open Log File")) { openLog() }
                Glyph("doc.on.doc", localized("Copy Visible Log")) { ui.copied(snapshot?.text ?? "") }
                    .disabled(snapshot?.text.isEmpty != false || menu != nil)
                if running {
                    ShortcutButton(title: engine.stopping.contains(run.id) ? localized("Stopping") : localized("Stop"),
                                   keys: "⌘.", tint: Theme.danger) { engine.stop(run.id) }
                        .disabled(engine.stopping.contains(run.id))
                } else if let current = engine.command(run.command.id) {
                    ShortcutButton(title: current.script == run.command.script && current.path == run.command.path
                                   ? localized("Run Again") : localized("Run Current Command"), keys: "⌘R") {
                        ui.execute(current)
                    }
                }
                ActionsButton()
            }
        }
        .task(id: "\(run.id)-\(running)-\(ui.visible)") { await refresh() }
        .onChange(of: ui.focusToken) { _, _ in
            if menu == nil { ui.findingLog = true; focusSearch = true }
        }
        .onChange(of: ui.findingLog) { _, finding in
            if !finding { search = "" }
        }
    }

    private var header: some View {
        VStack(spacing: 9) {
            HStack(spacing: 10) {
                Glyph("arrow.left", localized("Back (Esc)"), filled: true) { ui.back() }
                CommandTile(run.command, size: 28)
                Text(run.command.name).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                StatePill(run: run, stopping: engine.stopping.contains(run.id))
                Spacer(minLength: 1)
                let history = engine.runs.filter { $0.command.id == run.command.id }
                if history.count > 1 {
                    Menu {
                        ForEach(history) { item in
                            Button {
                                ui.showLog(item.id)
                            } label: {
                                let time = item.startTimeText
                                Label("\(time) · \(item.status.title)", systemImage: item.id == run.id ? "checkmark" : item.status.symbol)
                            }
                        }
                    } label: {
                        Label(localized("History \(history.count)"), systemImage: "clock.arrow.circlepath")
                    }
                    .menuStyle(.borderlessButton).fixedSize()
                }
                if menu == nil {
                    Glyph("magnifyingglass", localized("Find in Log (⌘F)"), filled: ui.findingLog) {
                        ui.findingLog.toggle()
                        if ui.findingLog { focusSearch = true }
                    }
                }
            }
            HStack(spacing: 7) {
                Image(systemName: "folder")
                Text(run.command.shortPath).truncationMode(.middle).lineLimit(1).help(run.command.path)
                Spacer()
                Text(run.startTimeText)
                if running {
                    Text("·")
                    TimelineView(.periodic(from: .now, by: 0.5)) { time in
                        Text(run.duration(at: time.date)).monospacedDigit()
                    }
                } else if run.endedAt != nil {
                    Text("·  \(run.duration())  ·")
                    Text(run.resultText).foregroundStyle(run.status.color)
                }
            }
            .font(.system(size: 11.5))
            .foregroundStyle(Theme.dim)
        }
        .padding(.horizontal, 18)
        .frame(height: 82)
    }

    private var findBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.dim)
            TextField(localized("Find in log"), text: $search)
                .focused($focusSearch).textFieldStyle(.plain)
                .onSubmit { step(1) }
                .onChange(of: search) { _, _ in match = 0 }
            if !search.isEmpty {
                Text(matches == 0 ? localized("No matches") : "\(min(match + 1, matches)) / \(matches)")
                    .foregroundStyle(Theme.dim)
                Glyph("chevron.up", localized("Previous match")) { step(-1) }
                Glyph("chevron.down", localized("Next match")) { step(1) }
            }
            Glyph("xmark", localized("Close Search (Esc)")) { ui.findingLog = false }
        }
        .padding(.horizontal, 18)
        .frame(height: 38)
    }

    private func step(_ delta: Int) {
        if matches > 0 { match = (match + matches + delta) % matches }
        focusSearch = true
    }

    private var terminal: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                Text("$").foregroundStyle(Theme.accent)
                Text(run.command.script)
                    .lineLimit(3)
                    .textSelection(.enabled)
                    .help(run.command.script)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(run.command.shell.displayName).font(.system(size: 11)).foregroundStyle(Theme.dim)
            }
            .font(.system(size: 12.5, weight: .medium, design: .monospaced))
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(Theme.accent.opacity(0.055))
            if let menu {
                TerminalMenu(id: run.id, screen: menu)
            } else {
                logContent
            }
            if let detail = run.detail, snapshot?.text.contains(detail) != true {
                Text(detail).foregroundStyle(Theme.danger).padding(.horizontal, 18).padding(.bottom, 12)
            }
        }
        .background(Theme.terminal)
    }

    private var logContent: some View {
        ZStack(alignment: .bottomTrailing) {
            LogBox(text: snapshot?.text ?? "", search: search, match: match,
                   matches: $matches, follow: $follow)
            if let reason = loadError {
                Text(reason).foregroundStyle(Theme.danger).padding()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else if snapshot?.text.isEmpty != false {
                Text(running ? localized("Waiting for output…") : localized("No output."))
                    .foregroundStyle(Theme.dim)
                    .padding().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            if !follow && search.isEmpty {
                Button { follow = true } label: {
                    Label(localized("Jump to Bottom"), systemImage: "arrow.down")
                        .font(.system(size: 11.5, weight: .medium))
                        .padding(.horizontal, 10).frame(height: 29)
                        .background(Theme.raised, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(16)
            }
        }
    }

    private func refresh() async {
        guard ui.visible else { return }
        let url = file
        repeat {
            let previousSize = snapshot?.size
            do {
                let update = try await Task.detached(priority: .utility) {
                    try LogReader.read(url, unchangedSize: previousSize)
                }.value
                guard !Task.isCancelled else { return }
                loadError = nil
                if let update { snapshot = update }
            } catch {
                if !Task.isCancelled { loadError = localized("Couldn’t read the log. \(error.localizedDescription)") }
                return
            }
            if !running { return }
            try? await Task.sleep(for: .milliseconds(180))
        } while !Task.isCancelled
    }

    private func openLog() {
        if !NSWorkspace.shared.open(file) { ui.engine.warning = localized("Couldn’t open the log file.") }
    }
}

private struct LogBox: NSViewRepresentable {
    let text: String
    let search: String
    let match: Int
    @Binding var matches: Int
    @Binding var follow: Bool

    final class Coordinator: NSObject {
        var text = ""
        var search = ""
        var match = 0
        var follow = false
        let followBinding: Binding<Bool>

        init(_ binding: Binding<Bool>) { followBinding = binding }

        @objc func scrolled(_ note: Notification) {
            guard let scroll = note.object as? NSScrollView, let view = scroll.documentView else { return }
            followBinding.wrappedValue = scroll.documentVisibleRect.maxY >= view.frame.maxY - 12
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator($follow) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = true
        let view = scroll.documentView as! NSTextView
        view.isEditable = false
        view.isSelectable = true
        view.drawsBackground = false
        view.isRichText = false
        view.font = .monospacedSystemFont(ofSize: 12.5, weight: .regular)
        view.textColor = NSColor.textColor
        view.textContainerInset = NSSize(width: 13, height: 14)
        view.setAccessibilityLabel(localized("Run Log"))
        NotificationCenter.default.addObserver(context.coordinator, selector: #selector(Coordinator.scrolled),
                                               name: NSScrollView.didLiveScrollNotification, object: scroll)
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? NSTextView else { return }
        let state = context.coordinator
        let changed = state.text != text
        guard changed || state.follow != follow || state.search != search || state.match != match else { return }
        let origin = scroll.contentView.bounds.origin
        if changed {
            if text.hasPrefix(state.text), let storage = view.textStorage {
                let suffix = String(text.dropFirst(state.text.count))
                storage.append(NSAttributedString(string: suffix, attributes: [
                    .font: NSFont.monospacedSystemFont(ofSize: 12.5, weight: .regular),
                    .foregroundColor: NSColor.textColor
                ]))
            } else {
                view.string = text
            }
        }
        let string = text as NSString
        let all = NSRange(location: 0, length: string.length)
        if !search.isEmpty || !state.search.isEmpty {
            view.layoutManager?.removeTemporaryAttribute(.backgroundColor, forCharacterRange: all)
            var locations: [NSRange] = []
            if !search.isEmpty {
                var rest = all
                while rest.length > 0 {
                    let range = string.range(of: search, options: [.caseInsensitive], range: rest)
                    if range.location == NSNotFound || range.length == 0 { break }
                    locations.append(range)
                    rest = NSRange(location: NSMaxRange(range), length: string.length - NSMaxRange(range))
                }
            }
            let count = locations.count
            if count != matches { DispatchQueue.main.async { matches = count } }
            if count > 0 {
                let current = locations[min(match, count - 1)]
                view.layoutManager?.addTemporaryAttribute(.backgroundColor, value: NSColor.systemOrange.withAlphaComponent(0.5),
                                                          forCharacterRange: current)
                view.scrollRangeToVisible(current)
            }
        }
        if search.isEmpty && follow {
            view.scrollToEndOfDocument(nil)
        } else if search.isEmpty && changed {
            scroll.contentView.scroll(to: origin)
        }
        state.text = text
        state.search = search
        state.match = match
        state.follow = follow
    }
}
