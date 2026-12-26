import AppKit
import Carbon.HIToolbox
import Combine
import RunDeckCore
import SwiftUI

extension NSEvent {
    var isSaveShortcut: Bool {
        guard type == .keyDown, modifierFlags.intersection([.command, .option, .control, .shift]) == .command else {
            return false
        }
        let key = charactersIgnoringModifiers?.lowercased()
        if key == "s" || characters?.lowercased() == "s" { return true }
        // A Korean input source can report ㄴ for S. Respect remapped Latin layouts.
        return keyCode == kVK_ANSI_S && key?.first?.isASCII != true
    }
}

final class LauncherPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    weak var launcher: Launcher?
    var preferences = PanelPreferences(defaults: .standard)
    var sizingArea: NSRect?
    var cornerDrag: (origin: NSPoint, frame: NSRect, area: NSRect)?

    func fit(_ size: NSSize, topLeft: NSPoint) {
        let target = NSRect(x: topLeft.x, y: topLeft.y - size.height, width: size.width, height: size.height)
        if frame != target { setFrame(target, display: isVisible, animate: false) }
        syncSize()
    }

    func fitLayout(availableHeight: CGFloat) {
        guard let launcher, preferences.size == nil else { return }
        let size = PanelView.preferredSize(for: launcher, availableHeight: availableHeight)
        fit(size, topLeft: NSPoint(x: frame.minX, y: frame.maxY))
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.command), launcher?.handle(event) == true { return true }
        return super.performKeyEquivalent(with: event)
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown { launcher?.drag.reset() }
        if handleGrip(event) { return }
        if event.type == .rightMouseDown || event.type == .leftMouseDown, let view = contentView, let launcher {
            var point = view.convert(event.locationInWindow, from: nil)
            if !view.isFlipped { point.y = view.bounds.height - point.y }
            if event.type == .rightMouseDown || event.modifierFlags.contains(.control) {
                if launcher.handleContextClick(at: point) { return }
            } else if launcher.actionsOpen, !launcher.actionFrame.contains(point) {
                launcher.actionAnchor = nil
                return
            }
        }
        if event.type == .keyDown,
           event.isSaveShortcut || (firstResponder as? NSTextInputClient)?.hasMarkedText() != true,
           launcher?.handle(event) == true {
            return
        }
        super.sendEvent(event)
    }

    override func cancelOperation(_ sender: Any?) { launcher?.back() }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var status: NSStatusItem!
    private var engine: DeckEngine!
    private var ui: Launcher!
    private var panel: LauncherPanel!
    private var alerts: CompletionAlerts!
    private var observer: AnyCancellable?
    private var outsideClick: Any?
    private var quitting = false
    private var trackingMenu = false
    private var recentResult: RunRecord?

    func applicationDidFinishLaunching(_ notification: Notification) {
        installEditingMenu()
        #if DEBUG
        if CommandLine.arguments.contains("--render-previews") {
            PreviewRun.start()
            return
        }
        #endif
        do {
            engine = try DeckEngine(root: DeckEngine.defaultRoot)
        } catch {
            let alert = NSAlert()
            alert.messageText = localized("Couldn’t open the RunDeck library.")
            alert.informativeText = "\(error.localizedDescription)\n\n\(DeckEngine.defaultRoot.path)"
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        ui = Launcher(engine)
        alerts = CompletionAlerts()
        alerts.onOpen = { [weak self] id in
            self?.showPanel()
            self?.navigate { self?.ui.showLog(id) }
        }
        alerts.onError = { [weak self] message in self?.engine.warning = message }
        ui.hide = { [weak self] in self?.hidePanel() }
        ui.didSwitchLayout = { [weak self] in self?.resizeForLayout() }
        ui.openSettings = { [weak self] button in self?.showMenu(fromFooter: button) }
        ui.willExecute = { [weak self] in self?.alerts.prepare() }
        engine.onInputChange = { [weak self] run, request in
            self?.alerts.inputChanged(run, request: request)
            self?.updateStatus()
        }
        engine.onFinish = { [weak self] run in self?.finished(run) }
        configurePanel()
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = status.button {
            button.target = self
            button.action = #selector(togglePanel(_:))
            button.sendAction(on: [.leftMouseDown, .rightMouseDown])
            button.setAccessibilityLabel("RunDeck")
        }
        updateStatus()
        observer = engine.objectWillChange.receive(on: RunLoop.main).sink { [weak self] in
            self?.updateStatus()
        }
        if !UserDefaults.standard.bool(forKey: "hasShownLauncher") {
            UserDefaults.standard.set(true, forKey: "hasShownLauncher")
            showPanel()
        }
    }

    private func installEditingMenu() {
        let bar = NSMenu()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: localized("Quit RunDeck"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let appItem = NSMenuItem()
        bar.addItem(appItem)
        appItem.submenu = appMenu
        let edit = NSMenu(title: localized("Edit"))
        edit.addItem(withTitle: localized("Undo"), action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: localized("Redo"), action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: localized("Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: localized("Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: localized("Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: localized("Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let editItem = NSMenuItem()
        bar.addItem(editItem)
        editItem.submenu = edit
        NSApp.mainMenu = bar
    }

    private func configurePanel() {
        panel = LauncherPanel(contentRect: NSRect(origin: .zero, size: PanelView.size),
                              styleMask: [.borderless, .resizable], backing: .buffered, defer: false)
        panel.launcher = ui
        panel.title = "RunDeck"
        panel.backgroundColor = .clear
        panel.minSize = PanelView.minimumSize
        panel.applyTheme(panel.preferences.theme)
        panel.isOpaque = false
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        let host = NSHostingView(rootView: PanelView().environmentObject(ui).environmentObject(engine))
        host.sizingOptions = []
        panel.contentView = host
        panel.delegate = self
    }

    private func updateStatus() {
        guard let button = status?.button else { return }
        let active = engine.active.count
        let failures = engine.unreadFailures.count
        let waiting = engine.waiting
        if !waiting.isEmpty {
            let symbol = waiting.count <= 50 ? "\(waiting.count).circle.fill" : "keyboard.fill"
            let configuration = NSImage.SymbolConfiguration(paletteColors: [.systemOrange])
            button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: localized("Awaiting input (\(waiting.count))"))?
                .withSymbolConfiguration(configuration)
            button.imagePosition = .imageLeading
            let title = waiting.count <= 50 ? localized("Input Needed") : localized("Input \(waiting.count)")
            button.title = " \(title)"
            button.toolTip = localized("RunDeck · Awaiting input (\(waiting.count))\n") + waiting.prefix(5).map(\.command.name).joined(separator: "\n")
            return
        }
        let symbol = failures > 0 ? "exclamationmark.square.fill" : (active > 0 ? "play.square.fill" : "terminal")
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: "RunDeck")
        image?.isTemplate = true
        button.image = image
        button.imagePosition = .imageLeading
        if let recentResult, !ui.visible {
            button.title = " \(recentResult.status.title)"
            button.toolTip = "\(recentResult.command.name) · \(recentResult.resultText)"
        } else {
            button.title = active > 0 ? " \(active)" : ""
            button.toolTip = localized("RunDeck · Running \(active) · Unread failures \(failures)")
        }
    }

    @objc private func togglePanel(_ sender: Any?) {
        if NSApp.currentEvent?.type == .rightMouseDown || NSApp.currentEvent?.modifierFlags.contains(.control) == true {
            showMenu()
        } else if !engine.waiting.isEmpty && (!panel.isVisible || !ui.showingWaiting) {
            showPanel()
            navigate { [weak self] in self?.ui.showWaiting() }
        } else if panel.isVisible {
            hidePanel()
        } else {
            showPanel()
        }
    }

    private func positionPanel() {
        guard let panel, let button = status?.button else { return }
        let window = button.window
        if let screen = window?.screen ?? NSScreen.main {
            let area = screen.visibleFrame.insetBy(dx: 9, dy: 8)
            panel.position(below: window?.frame.midX ?? area.midX, in: area)
        } else {
            panel.center()
        }
    }

    func windowDidResize(_ notification: Notification) {
        (notification.object as? LauncherPanel)?.syncSize()
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        (notification.object as? LauncherPanel)?.saveSize()
    }

    // A manual size stays fixed across layouts and editor transitions.
    private func resizeForLayout() {
        guard let panel, panel.isVisible, let screen = panel.screen ?? NSScreen.main else { return }
        panel.fitLayout(availableHeight: screen.visibleFrame.height - 16)
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        if panel?.isVisible == true { positionPanel() }
    }

    private func showPanel() {
        guard let panel else { return }
        ui.visible = true
        recentResult = nil
        updateStatus()
        if !panel.isVisible { positionPanel() }
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
        if ui.screen == .list { ui.focusToken += 1 }
        if case .log(let id) = ui.screen { engine.markRead(id) }
        if outsideClick == nil {
            outsideClick = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                self?.resignIfNeeded()
            }
        }
    }

    private func hidePanel() {
        guard let panel else { return }
        if let outsideClick {
            NSEvent.removeMonitor(outsideClick)
            self.outsideClick = nil
        }
        ui.visible = false
        panel.cornerDrag = nil
        ui.drag.reset()
        ui.actionAnchor = nil
        ui.prompt = nil
        if !ui.screen.editing { ui.showList(history: false) }
        panel.orderOut(nil)
    }

    private func resignIfNeeded() {
        if !trackingMenu, !ui.choosingFolder, !quitting, NSApp.modalWindow == nil { hidePanel() }
    }

    func windowDidResignKey(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.panel.isKeyWindow, self.panel.isVisible else { return }
            self.resignIfNeeded()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPanel()
        return true
    }

    private func finished(_ run: RunRecord) {
        if quitting {
            if engine.active.isEmpty { NSApp.reply(toApplicationShouldTerminate: true) }
            return
        }
        if ui.visible && ui.screen == .log(run.id) {
            engine.markRead(run.id)
        } else {
            if !ui.visible && alerts.enabled {
                recentResult = run
                updateStatus()
                DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
                    guard let self, self.recentResult?.id == run.id else { return }
                    self.recentResult = nil
                    self.updateStatus()
                }
            }
            alerts.send(run)
        }
    }

    private func navigate(_ action: @escaping () -> Void) {
        if ui.hasUnsavedDraft {
            ui.prompt = Prompt(title: localized("Discard changes?"), message: localized("Your unsaved changes will be lost."),
                               button: localized("Discard"), perform: action)
        } else {
            action()
        }
    }

    private func showMenu(fromFooter buttonFrame: CGRect? = nil) {
        let menu = NSMenu()
        func add(_ title: String, _ selector: Selector) -> NSMenuItem {
            let item = menu.addItem(withTitle: title, action: selector, keyEquivalent: "")
            item.target = self
            return item
        }
        if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
            menu.addItem(withTitle: "RunDeck \(version)", action: nil, keyEquivalent: "")
            menu.addItem(.separator())
        }
        _ = add(localized("Show Commands"), #selector(home))
        _ = add(localized("New Command…"), #selector(newCommand))
        _ = add(localized("New Group…"), #selector(newGroup))
        _ = add(localized("History"), #selector(history))
        if !engine.waiting.isEmpty {
            _ = add(localized("Awaiting input (\(engine.waiting.count))"), #selector(waiting))
        }
        menu.addItem(.separator())
        let themes = NSMenu(title: localized("Theme"))
        for theme in PanelTheme.allCases {
            let item = themes.addItem(withTitle: theme.name, action: #selector(selectTheme(_:)), keyEquivalent: "")
            item.image = NSImage(systemSymbolName: theme.symbol, accessibilityDescription: nil)
            item.target = self
            item.representedObject = theme.rawValue
            item.state = theme == ui.theme ? .on : .off
        }
        menu.addItem(withTitle: localized("Theme"), action: nil, keyEquivalent: "").submenu = themes
        let sizes = NSMenu(title: localized("Window Size"))
        let preferred = panel.preferences.size
        for preset in PanelPreset.allCases {
            let item = sizes.addItem(withTitle: preset.name, action: #selector(selectSize(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = preset.rawValue
            item.state = preset.size == preferred ? .on : .off
        }
        if let size = preferred, !PanelPreset.allCases.contains(where: { $0.size == size }) {
            sizes.addItem(withTitle: localized("Custom (\(Int(size.width)) × \(Int(size.height)))"),
                          action: nil, keyEquivalent: "").state = .on
        }
        menu.addItem(withTitle: localized("Window Size"), action: nil, keyEquivalent: "").submenu = sizes
        menu.addItem(.separator())
        add(localized("Input Notifications"), #selector(toggleInputAlerts)).state = alerts.inputEnabled ? .on : .off
        add(localized("Completion Notifications"), #selector(toggleAlerts)).state = alerts.enabled ? .on : .off
        _ = add(localized("Open Library Folder"), #selector(openStorage))
        menu.addItem(.separator())
        for link in ProjectLink.allCases {
            let item = add(link.title, #selector(openProjectLink(_:)))
            item.image = NSImage(systemSymbolName: link.symbol, accessibilityDescription: nil)
            item.representedObject = link.rawValue
            item.toolTip = link.rawValue
        }
        menu.addItem(.separator())
        _ = add(localized("Quit RunDeck"), #selector(quit))
        trackingMenu = true
        defer { trackingMenu = false }
        if let buttonFrame {
            guard !buttonFrame.isEmpty, let screen = panel.screen else { return }
            let origin = panel.menuOrigin(for: menu.size, button: buttonFrame, in: screen.visibleFrame)
            menu.popUp(positioning: nil, at: origin, in: nil)
        } else if let button = status.button {
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY + 3), in: button)
        }
    }

    @objc private func home() { showPanel(); navigate { [weak self] in self?.ui.showList(history: false) } }
    @objc private func history() { showPanel(); navigate { [weak self] in self?.ui.showList(history: true) } }
    @objc private func waiting() { showPanel(); navigate { [weak self] in self?.ui.showWaiting() } }
    @objc private func newCommand() { showPanel(); navigate { [weak self] in self?.ui.addCommand() } }
    @objc private func newGroup() { showPanel(); navigate { [weak self] in self?.ui.editGroup() } }
    @objc private func selectTheme(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? String, let theme = PanelTheme(rawValue: value) else { return }
        panel.preferences.theme = theme
        panel.applyTheme(theme)
        showPanel()
    }
    @objc private func selectSize(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? String, let preset = PanelPreset(rawValue: value) else { return }
        panel.preferences.size = preset.size
        if panel.isVisible { positionPanel() }
        showPanel()
    }
    @objc private func toggleAlerts() {
        alerts.enabled.toggle()
        if alerts.enabled { alerts.prepare(explicit: true) }
    }
    @objc private func toggleInputAlerts() {
        alerts.inputEnabled.toggle()
        if alerts.inputEnabled { alerts.prepare(explicit: true) }
    }
    @objc private func openStorage() { NSWorkspace.shared.open(engine.root) }
    @objc private func openProjectLink(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? String, let link = ProjectLink(rawValue: value) else { return }
        ui.openProjectLink(link)
    }
    @objc private func quit() { NSApp.terminate(nil) }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let engine, let ui else { return .terminateNow }
        let active = engine.active
        let dirty = ui.hasUnsavedDraft
        guard !active.isEmpty || dirty else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = localized("Quit RunDeck?")
        alert.informativeText = [
            active.isEmpty ? nil : localized("This will stop all running commands (\(active.count))."),
            dirty ? localized("Unsaved changes will be lost.") : nil
        ].compactMap { $0 }.joined(separator: "\n")
        alert.addButton(withTitle: localized("Cancel"))
        alert.addButton(withTitle: localized("Quit"))
        guard alert.runModal() == .alertSecondButtonReturn else { return .terminateCancel }
        guard !engine.active.isEmpty else { return .terminateNow }
        quitting = true
        engine.active.forEach { engine.stop($0.id) }
        return .terminateLater
    }
}
