#if DEBUG
import AppKit
import RunDeckCore
import SwiftUI

// Exercise the real panel, using a disposable library and no user notifications.
@MainActor
enum PreviewRun {
    static func start() {
        Task {
            do {
                try await render()
                NSApp.terminate(nil)
            } catch {
                fputs("Preview run failed: \(error)\n", stderr)
                exit(1)
            }
        }
    }

    private static func render() async throws {
        // These are sample library entries for the two guides, never user data.
        func sample(_ english: String, _ korean: String) -> String {
            AppLanguage.current == .korean ? korean : english
        }

        let fm = FileManager.default
        let destination = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent(".build/previews")
        try fm.createDirectory(at: destination, withIntermediateDirectories: true)
        let temporary = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: temporary) }
        let engine = try DeckEngine(root: temporary)
        let ui = Launcher(engine)
        print("Language:", AppLanguage.current.rawValue, "·", localized("New Command"))
        let host = NSHostingView(rootView: PanelView().environmentObject(ui).environmentObject(engine))
        host.sizingOptions = []
        let window = LauncherPanel(contentRect: NSRect(origin: .zero, size: PanelView.size),
                                   styleMask: [.borderless, .resizable], backing: .buffered, defer: false)
        let suite = "RunDeck.Preview.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        window.preferences = PanelPreferences(defaults: defaults)
        window.launcher = ui
        window.isOpaque = false
        window.backgroundColor = .clear
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = host
        window.setFrameOrigin(NSPoint(x: -4000, y: -4000))
        window.orderBack(nil)
        ui.visible = true
        ui.didSwitchLayout = { [weak window] in window?.fitLayout(availableHeight: 900) }

        if CommandLine.arguments.contains("--check-save") {
            try await checkSaveShortcut(ui: ui, window: window)
            window.orderOut(nil)
            return
        }

        func capture(_ name: String, fit: Bool = true) async throws {
            if fit { window.fitLayout(availableHeight: 900) }
            try await Task.sleep(for: .milliseconds(350))
            host.layoutSubtreeIfNeeded()
            host.displayIfNeeded()
            let size = host.bounds
            guard let bitmap = host.bitmapImageRepForCachingDisplay(in: size) else { throw CocoaError(.fileWriteUnknown) }
            host.cacheDisplay(in: size, to: bitmap)
            guard let data = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
            try data.write(to: destination.appendingPathComponent("\(name).png"))
            print("\(name)   \(bitmap.pixelsWide) x \(bitmap.pixelsHigh)")
        }

        if CommandLine.arguments.contains("--check-language") {
            let expected = sample("New Command", "새 명령어")
            guard localized("New Command") == expected,
                  CommandIcon.build.name == sample("Build", "빌드"),
                  engine.groups.last?.name == sample("Developer Tools", "개발 도구") else {
                throw CocoaError(.fileReadCorruptFile)
            }
            try await capture("startup")
            window.orderOut(nil)
            return
        }

        func press(_ key: String, code: UInt16 = 0, command: Bool = false, shift: Bool = false) {
            var modifiers: NSEvent.ModifierFlags = command ? .command : []
            if shift { modifiers.insert(.shift) }
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers,
                                         timestamp: 0, windowNumber: window.windowNumber, context: nil,
                                         characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: code)!
            precondition(command ? window.performKeyEquivalent(with: event) : ui.handle(event))
        }

        // Inject only into this offscreen test window. No system-wide events.
        func mouse(_ type: NSEvent.EventType, _ point: CGPoint, modifiers: NSEvent.ModifierFlags = []) async throws {
            let location = NSPoint(x: point.x, y: window.frame.height - point.y)
            let event = NSEvent.mouseEvent(with: type, location: location, modifierFlags: modifiers,
                                           timestamp: ProcessInfo.processInfo.systemUptime,
                                           windowNumber: window.windowNumber, context: nil,
                                           eventNumber: 0, clickCount: 1,
                                           pressure: type == .leftMouseUp || type == .rightMouseUp ? 0 : 1)!
            window.sendEvent(event)
            try await Task.sleep(for: .milliseconds(60))
        }

        if CommandLine.arguments.contains("--check-icons") {
            let project = temporary.appendingPathComponent("RunDeck")
            let asset = project.appendingPathComponent("Assets.xcassets/AppIcon.appiconset/AppIcon.png")
            try fm.createDirectory(at: asset.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.copyItem(at: URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("docs/app-icon.png"),
                            to: asset)
            func waitForProject() async throws {
                for _ in 0..<100 where ui.iconPicker.projects.isEmpty {
                    try await Task.sleep(for: .milliseconds(30))
                }
                guard ui.iconPicker.projects.first?.path == "Assets.xcassets/AppIcon.appiconset/AppIcon.png",
                      ui.iconPicker.sections.prefix(2).map(\.id) == [.project, .frequent] else {
                    print("Missing project suggestions on", ui.screen, ui.iconPicker.folder as Any,
                          ui.iconPicker.sections.map(\.id))
                    throw CocoaError(.fileReadUnknown)
                }
            }
            func click(_ x: CGFloat, _ y: CGFloat) async throws {
                try await mouse(.leftMouseDown, CGPoint(x: x, y: y))
                try await mouse(.leftMouseUp, CGPoint(x: x, y: y))
            }

            let command = DeckCommand(name: sample("Build Android", "Android 빌드"), directory: project.path,
                                      script: "./gradlew assembleDebug", icon: .build)
            ui.edit(command)
            ui.draftGroupName = "RunDeck"
            press("i", command: true)
            try await waitForProject()
            try await capture("project-icons", fit: false)
            try await click(78, 150)
            guard ui.iconPickerOpen, ui.draft == command, let id = ui.iconPicker.main?.imageID,
                  ui.image(for: id) != nil, !fm.fileExists(atPath: engine.iconURL(id).path) else {
                throw CocoaError(.fileWriteUnknown)
            }
            let pickerID = ui.iconPicker.id
            try await click(205, 41)
            guard ui.iconPicker.editingBadge, ui.iconPicker.main == .image(id) else { throw CocoaError(.userCancelled) }
            try await click(190, 151)
            precondition(ui.iconPickerOpen && ui.draft == command && ui.iconPicker.subIcon == IconBadge(.android))
            try await capture("icon-badges", fit: false)
            press("i", command: true)
            precondition(ui.iconPicker.id == pickerID && ui.iconPicker.cursor?.choice == .image(id))
            press("i", command: true, shift: true)
            precondition(ui.iconPicker.cursor?.choice == .symbol(.android))
            press("s", command: true)
            press("\r", code: 36, command: true)
            precondition(ui.iconPickerOpen && ui.draft == command && engine.command(command.id) == nil)
            try await click(567, 441)
            guard !ui.iconPickerOpen, ui.draft.subIcon == IconBadge(.android), ui.draft.customIconID == id else {
                throw CocoaError(.userCancelled)
            }
            let applied = ui.draft
            press("i", command: true)
            ui.iconPicker.reset(isGroup: false)
            press("i", command: true, shift: true)
            ui.iconPicker.reset(isGroup: false)
            press("", code: 53)
            precondition(!ui.iconPickerOpen && ui.draft == applied)
            press("\r", code: 36, command: true)
            precondition(ui.screen == .editor && engine.command(command.id) == nil && !fm.fileExists(atPath: engine.iconURL(id).path))
            press("s", command: true)
            guard let saved = engine.command(command.id), fm.fileExists(atPath: engine.iconURL(id).path) else {
                throw CocoaError(.fileWriteUnknown)
            }
            ui.edit(saved, duplicate: true)
            ui.draft.name = sample("Build iOS", "iOS 빌드")
            ui.draft.script = "xcodebuild -scheme RunDeck"
            press("i", command: true)
            try await waitForProject()
            ui.iconPicker.filters.query = "AppIcon.png"
            press("\r", code: 36)
            precondition(ui.draft.customIconID == id && ui.draft.subIcon == IconBadge(.android))
            press("i", command: true, shift: true)
            ui.iconPicker.filters.query = "iOS"
            press("\r", code: 36)
            precondition(ui.draft.subIcon == IconBadge(.apple))
            press("s", command: true)
            for icon in [CommandIcon.tv, .phone, .tablet, .mac] {
                ui.edit(saved, duplicate: true)
                ui.draft.name = sample("Build \(icon.name)", "\(icon.name) 빌드")
                ui.draft.script = "./build.sh \(icon.rawValue)"
                ui.openIconPicker(badge: true)
                ui.iconPicker.filters.query = icon.name
                press("\r", code: 36)
                precondition(ui.draft.subIcon == IconBadge(icon))
                press("s", command: true)
            }
            guard let group = engine.group(saved.groupID) else { throw CocoaError(.fileReadUnknown) }
            ui.editGroup(group)
            ui.openIconPicker()
            try await waitForProject()
            precondition(engine.frequentIcons().first == .image(id))
            precondition(ui.iconPicker.projects.first?.id == id)
            precondition(!ui.iconPicker.sections[1].items.contains { $0.choice == .image(id) })
            ui.iconPicker.select(ui.iconPicker.sections[0].items[0])
            ui.openIconPicker(badge: true)
            ui.iconPicker.tint = .orange
            ui.iconPicker.filters.query = "build"
            precondition(ui.groupDraft == group && ui.iconPicker.main == .image(id))
            press("\r", code: 36)
            precondition(!ui.iconPickerOpen && ui.groupDraft.customIconID == id)
            press("\r", code: 76, command: true)
            precondition(ui.screen == .groupEditor && engine.group(group.id) == group)
            press("s", command: true)
            precondition(engine.group(group.id)?.subIcon == IconBadge(.build, tint: .orange))
            try await Task.sleep(for: .milliseconds(350))
            guard let heading = ui.drag.frames[.heading(group.id)], let viewport = ui.drag.frames[.viewport],
                  viewport.contains(heading) else {
                print("Saved group's icon is outside the command list", ui.drag.frames[.heading(group.id)] as Any,
                      ui.drag.frames[.viewport] as Any)
                try await capture("badge-group-error", fit: false)
                throw CocoaError(.userCancelled)
            }
            ui.chooseGroup(.group(group.id))
            try await capture("badge-list", fit: false)
            ui.switchLayout(.grid)
            window.fit(NSSize(width: PanelView.size.width, height: 400), topLeft: window.frame.origin)
            try await capture("badge-grid", fit: false)
            ui.switchLayout(.smallGrid)
            try await capture("badge-compact")
            window.applyTheme(.light)
            window.fit(PanelView.minimumSize, topLeft: window.frame.origin)
            ui.edit(saved)
            ui.openIconPicker(badge: true)
            try await capture("badge-small", fit: false)
            precondition(ui.iconPicker.projects.isEmpty)
            ui.iconPicker.tint = .pink
            press("", code: 53)
            precondition(ui.draft == saved)
            ui.openIconPicker(badge: true)
            ui.iconPicker.reset(isGroup: false)
            precondition(ui.iconPickerOpen && ui.draft == saved)
            ui.applyIcons()
            precondition(ui.draft.subIcon == nil && ui.draft.customIconID == id)
            ui.openIconPicker()
            try await waitForProject()
            try await capture("project-small", fit: false)
            press("", code: 53)

            // Start with the badge, then change both tints without mutating the saved command.
            press("i", command: true, shift: true)
            press("", code: 124)
            ui.iconPicker.tint = .pink
            press("i", command: true)
            try await waitForProject()
            ui.iconPicker.filters.query = "build"
            ui.iconPicker.select(ui.iconPicker.cursor!)
            ui.iconPicker.tint = .indigo
            press("i", command: true, shift: true)
            precondition(ui.iconPicker.subIcon == IconBadge(.apple, tint: .pink))
            precondition(ui.iconPicker.main == .symbol(.build) && ui.iconPicker.mainTint == .indigo)
            precondition(ui.draft.customIconID == id && ui.draft.subIcon == nil)
            press("\r", code: 36)
            precondition(ui.draft.customIconID == nil && ui.draft.icon == .build && ui.draft.iconTint == .indigo)
            precondition(ui.draft.subIcon == IconBadge(.apple, tint: .pink) && engine.command(saved.id) == saved)
            print("Verified staged icons, Apply, cancellation, project images, duplicates, groups and Command-S")
            window.orderOut(nil)
            return
        }

        func checkFooterMenu() async throws {
            let original = ui.openSettings
            defer { ui.openSettings = original }
            let frame = window.frame
            let screen = ui.screen
            var button = CGRect.zero
            ui.openSettings = { button = $0 }
            let point = CGPoint(x: 28, y: frame.height - 22)
            try await mouse(.leftMouseDown, point)
            try await mouse(.leftMouseUp, point)
            guard button.contains(point), ui.screen == screen, frame == window.frame else {
                print("Wrong footer button frame:", button, "at", point)
                throw CocoaError(.userCancelled)
            }

            let size = NSSize(width: 220, height: 420)
            let area = NSRect(x: frame.minX - 50, y: frame.maxY - 950, width: 1300, height: 958)
            let origin = window.menuOrigin(for: size, button: button, in: area)
            guard origin.x == frame.minX + button.minX else { throw CocoaError(.userCancelled) }
            if frame.height >= 520 {
                // The menu's bottom should follow the button, even on a very tall grid.
                let gap = origin.y - size.height - (frame.maxY - button.minY)
                guard (1...12).contains(gap) else { throw CocoaError(.userCancelled) }
            } else {
                let gap = frame.maxY - button.maxY - origin.y
                let shortScreen = NSRect(x: area.minX, y: area.maxY - 640, width: area.width, height: 640)
                let side = window.menuOrigin(for: size, button: button, in: shortScreen)
                guard (1...12).contains(gap), side.x > frame.minX + button.maxX,
                      side.y <= shortScreen.maxY, side.y - size.height >= shortScreen.minY else {
                    throw CocoaError(.userCancelled)
                }
            }
            print("Verified footer menu anchor at", frame.size)
        }

        func checkProjectLinks() async throws {
            let original = ui.openInBrowser
            defer { ui.openInBrowser = original }
            var opened: [String] = []
            ui.openInBrowser = { url in
                opened.append(url.absoluteString)
                return true
            }
            let runs = engine.runs
            let coffee = CGPoint(x: ui.narrow ? 75 : 135, y: window.frame.height - 22)
            try await mouse(.leftMouseDown, coffee)
            try await mouse(.leftMouseUp, coffee)
            ui.openProjectLink(.repository)
            ui.openProjectLink(.downloads)
            guard opened == [
                "https://buymeacoffee.com/dongkkase",
                "https://github.com/dongkkase/RunDeck",
                "https://github.com/dongkkase/RunDeck/releases/latest"
            ], ui.screen == .list, engine.runs == runs else {
                print("Project link verification failed at width \(window.frame.width)")
                throw CocoaError(.userCancelled)
            }
            print("Verified coffee button and project links at width \(window.frame.width)")
        }

        if CommandLine.arguments.contains("--check-appearance") {
            // Exercise the native material even when the current desktop uses Reduce Transparency.
            let glassHost = NSHostingView(rootView: GlassPanel(reduceTransparency: false))
            glassHost.frame = host.bounds
            host.addSubview(glassHost)
            glassHost.layoutSubtreeIfNeeded()
            func hasMaterial(_ view: NSView) -> Bool {
                #if compiler(>=6.2)
                if #available(macOS 26, *), view is NSGlassEffectView { return !view.bounds.isEmpty }
                #endif
                if view is NSVisualEffectView { return !view.bounds.isEmpty }
                return view.subviews.contains(where: hasMaterial)
            }
            guard hasMaterial(glassHost) else {
                print("Missing glass material")
                throw CocoaError(.userCancelled)
            }
            glassHost.removeFromSuperview()
            print("Verified native material. Reduce transparency:", NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency)
            let area = NSRect(x: -4600, y: -4100, width: 1300, height: 950)
            func position() { window.position(below: area.midX, in: area) }
            func resize(_ size: NSSize) async throws {
                let start = window.frame
                let from = CGPoint(x: start.width - 11, y: start.height - 11)
                let to = CGPoint(x: size.width - 11, y: size.height - 11)
                try await mouse(.leftMouseDown, from)
                try await mouse(.leftMouseDragged, to)
                try await mouse(.leftMouseUp, to)
                guard window.frame.size == size, ui.panelSize == size, host.bounds.size == size,
                      window.preferences.size == size, window.frame.maxY == start.maxY else {
                    print("Resize failed: \(start) to \(size), frame \(window.frame), host \(host.bounds), saved \(String(describing: window.preferences.size))")
                    throw CocoaError(.userCancelled)
                }
            }
            guard window.preferences.size == nil, window.preferences.theme == .dark else { throw CocoaError(.userCancelled) }
            let examples: [(String, CommandIcon, String)] = [
                (sample("Build iOS", "iOS 빌드"), .build, "xcodebuild -scheme Reader"),
                (sample("Install Android", "Android 설치"), .android, "./gradlew installDebug"),
                (sample("Simulator", "시뮬레이터"), .simulator, "open -a Simulator"),
                (sample("Preview Plan", "구독 미리보기"), .premium, "./preview.command"),
                (sample("Environment", "환경변수"), .sliders, "./config.sh"),
                (sample("Start Server", "서버 실행"), .server, "npm run dev"),
                (sample("Run Tests", "테스트"), .tests, "swift test"),
                (sample("Deploy", "배포"), .deploy, "./release.sh")
            ]
            for (name, icon, script) in examples.reversed() {
                try engine.save(DeckCommand(name: name, script: script, icon: icon), groupName: "Reader")
            }
            ui.showList(history: false)
            ui.switchLayout(.smallGrid)
            position()
            for theme in [PanelTheme.light, .system, .glass, .dark] {
                let frame = window.frame
                window.preferences.theme = theme
                window.applyTheme(theme)
                try await capture("theme-\(theme.rawValue)", fit: false)
                guard frame == window.frame, ui.theme == theme,
                      PanelPreferences(defaults: defaults).theme == theme else { throw CocoaError(.userCancelled) }
            }
            window.applyTheme(.light)
            try await resize(NSSize(width: 573, height: 934))
            try await checkFooterMenu()
            try await resize(PanelPreset.large.size!)
            let wide = window.frame
            try await capture("size-large", fit: false)
            try await checkFooterMenu()
            try await checkProjectLinks()
            ui.switchLayout(.grid)
            try await capture("size-large-grid", fit: false)
            guard wide == window.frame, ui.layout.columns(for: ui.panelSize.width) == 4 else { throw CocoaError(.userCancelled) }
            window.position(below: area.midX, in: NSRect(x: area.minX, y: area.minY, width: 750, height: 550))
            guard window.frame.size == NSSize(width: 750, height: 550), window.preferences.size == wide.size else {
                throw CocoaError(.userCancelled)
            }
            position()
            guard window.frame.size == wide.size else { throw CocoaError(.userCancelled) }
            try await resize(PanelView.minimumSize)
            let small = window.frame
            try await capture("size-small-grid", fit: false)
            ui.switchLayout(.list)
            try await capture("size-small-list", fit: false)
            try await checkFooterMenu()
            try await checkProjectLinks()
            ui.edit(DeckCommand(name: sample("Build iOS", "iOS 빌드"), script: "xcodebuild -scheme Reader", icon: .build))
            let initial = ui.draft
            try await capture("size-small-editor", fit: false)
            try await checkFooterMenu()
            press("i", command: true)
            try await capture("size-small-icons", fit: false)
            ui.iconPicker.filters.query = "프리미엄"
            guard ui.iconPicker.cursor?.choice == .symbol(.premium) else { throw CocoaError(.userCancelled) }
            ui.iconPicker.filters.category = .devices
            press("\r", code: 36)
            guard ui.iconPickerOpen, ui.iconPicker.cursor == nil else { throw CocoaError(.userCancelled) }
            try await capture("icons-empty", fit: false)
            ui.iconPicker.filters.category = nil
            ui.iconPicker.tint = .green
            press("", code: 53)
            guard ui.draft == initial else { throw CocoaError(.userCancelled) }
            press("i", command: true)
            ui.iconPicker.filters.query = "구독"
            ui.iconPicker.tint = .indigo
            try await capture("icons-search", fit: false)
            ui.iconPicker.filters.query = "premium"
            press("\r", code: 36)
            guard ui.draft.icon == .premium, ui.draft.iconTint == .indigo else { throw CocoaError(.userCancelled) }
            try await capture("icons-tint", fit: false)
            press("i", command: true)
            try await capture("icons-scrolled", fit: false)
            press("", code: 53)
            press("s", command: true)
            guard engine.command(initial.id)?.icon == .premium, window.frame == small else { throw CocoaError(.userCancelled) }
            ui.editGroup(engine.groups[0])
            press("i", command: true)
            ui.iconPicker.filters.category = .media
            ui.iconPicker.tint = .orange
            press("", code: 124)
            press("\r", code: 36)
            guard ui.groupDraft.icon == .music, ui.groupDraft.iconTint == .orange else { throw CocoaError(.userCancelled) }
            try await capture("size-small-group", fit: false)
            try await checkFooterMenu()
            press("s", command: true)
            ui.switchLayout(.smallGrid)
            try await capture("size-small-tiles", fit: false)
            let test = try engine.start(DeckCommand(name: sample("Test Log", "로그 테스트"),
                                                   script: "printf 'RunDeck test\\nSuccess\\n'", icon: .success))
            for _ in 0..<100 where !engine.active.isEmpty { try await Task.sleep(for: .milliseconds(30)) }
            ui.showLog(test)
            try await capture("log-light", fit: false)
            window.applyTheme(.dark)
            try await capture("log-dark", fit: false)
            try await checkFooterMenu()
            guard window.frame == small else { throw CocoaError(.userCancelled) }
            window.preferences.size = nil
            ui.showList(history: false)
            position()
            guard window.frame.width == PanelView.size.width, window.preferences.size == nil else {
                throw CocoaError(.userCancelled)
            }
            print("Verified panel grip, saved dimensions, screen limits, themes, filtering, tint, groups and logs")
            window.orderOut(nil)
            return
        }

        if CommandLine.arguments.contains("--check-input") {
            for item in engine.commands { try engine.deleteCommand(item.id) }
            for group in engine.groups { try engine.deleteGroup(group.id) }
            // Keep the per-user macOS temporary directory out of public demo screenshots.
            let demo = URL(fileURLWithPath: "/tmp/RunDeck-\(UUID().uuidString.prefix(8))", isDirectory: true)
            try fm.createDirectory(at: demo, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            defer { try? fm.removeItem(at: demo) }
            let project = demo.appendingPathComponent("Reader", isDirectory: true)
            try fm.createDirectory(at: project, withIntermediateDirectories: false)
            let file = project.appendingPathComponent("install.command")
            let selected = sample("Selected", "선택")
            let usb = sample("Device · USB | Connected", "실기기 · USB | 연결됨")
            let wifi = sample("Device · Wi-Fi | Connected", "실기기 · Wi-Fi | 연결됨")
            let running = sample("Simulator | Running", "시뮬레이터 | 실행 중")
            let idle = sample("Simulator | Boot on selection", "시뮬레이터 | 선택 시 부팅")
            try """
            #!/bin/bash
            python3 -c '
            import curses
            def run(screen):
                items = ["iPhone 16 Pro | \(usb)", "iPad Pro | \(wifi)", "iPhone 16 | \(running)",
                         "iPhone 15 | \(idle)", "iPhone 15 Pro | \(idle)", "iPad Air | \(idle)"]
                i = 0
                while True:
                    screen.erase()
                    screen.addstr(0,0,"\(sample("Choose a device", "설치할 기기 선택"))",curses.A_BOLD)
                    screen.addstr(1,0,"\(sample("↑/↓ Move · Enter Select · Esc/q Cancel", "↑/↓ 이동 · Enter 선택 · Esc/q 취소"))")
                    for j,item in enumerate(items):
                        screen.addstr(j+3,0,("> " if i==j else "  ")+str(j+1)+". "+item,curses.A_REVERSE|curses.A_BOLD if i==j else 0)
                    screen.addstr(11,0,str(i+1)+"/6 · Home/End \(sample("First/Last", "처음/끝"))",curses.A_DIM)
                    screen.refresh()
                    key=screen.get_wch()
                    if key==curses.KEY_DOWN: i=(i+1)%len(items)
                    if key==curses.KEY_UP: i=(i-1)%len(items)
                    if key in ("\\r","\\n"): return items[i]
                    if key in ("q","\\x1b"): raise SystemExit(130)
            print("\(sample("Checking devices.", "기기를 확인합니다."))")
            print("\(selected)",curses.wrapper(run))'
            """.write(to: file, atomically: true, encoding: .utf8)
            let command = DeckCommand(name: sample("Install on iOS", "iOS 실기기 설치"), directory: project.path,
                                      script: "bash ./install.command ios free", shell: .bash, icon: .phone)
            let prompt = sample("Build name", "빌드 이름을 입력하세요")
            let reply = DeckCommand(name: sample("Test Build", "테스트 빌드"), directory: project.path,
                                    script: "printf '\(prompt): '; read -r label; echo \"$label\"", shell: .bash, icon: .build)
            try engine.save(command, groupName: sample("Development", "개발"))
            try engine.save(reply, groupName: sample("Development", "개발"))
            var notices: [UUID] = []
            var cleared: [UUID] = []
            engine.onInputChange = { run, state in
                if let state {
                    let message = CompletionAlerts.inputNotification(run, title: state.title)
                    precondition(message.content.title.contains(run.command.name))
                    precondition(!message.content.body.contains(run.command.script))
                    precondition(CompletionAlerts.runID(for: message.identifier) == run.id)
                    notices.append(run.id)
                } else {
                    cleared.append(run.id)
                }
            }
            let menuID = try engine.start(command)
            let inputID = try engine.start(reply)
            defer { engine.active.forEach { engine.stop($0.id) } }
            ui.visible = false
            for _ in 0..<100 where engine.waiting.count < 2 { try await Task.sleep(for: .milliseconds(50)) }
            guard engine.waiting.count == 2, Set(notices) == [menuID, inputID] else {
                print("Request count \(engine.waiting.count), notifications \(notices.count)")
                throw CocoaError(.userCancelled)
            }
            ui.visible = true
            ui.showList(history: false)
            try await capture("input-list")
            press("2", command: true)
            try await capture("input-grid")
            press("3", command: true)
            try await capture("input-compact")
            ui.showWaiting()
            precondition(ui.history && ui.filter == .waiting && ui.sections.flatMap(\.rows).count == 2)
            try await capture("input-waiting", fit: false)
            let notification = CompletionAlerts.inputNotification(engine.run(menuID)!, title: localized("Select an Option"))
            ui.showLog(CompletionAlerts.runID(for: notification.identifier)!)
            try await capture("input-menu", fit: false)
            press("", code: 125)
            try await capture("input-menu-down", fit: false)
            guard case .menu(let screen) = engine.inputRequests[menuID], screen.selectedIndex == 4,
                  notices.count == 2 else { throw CocoaError(.userCancelled) }
            let fourth = CGPoint(x: 240, y: 248)
            try await mouse(.leftMouseDown, fourth)
            try await mouse(.leftMouseUp, fourth)
            try await Task.sleep(for: .milliseconds(160))
            guard case .menu(let clicked) = engine.inputRequests[menuID], clicked.selectedIndex == 6,
                  notices.count == 2, engine.waiting.count == 2 else {
                print("Numbered row click did not move to item 4")
                throw CocoaError(.userCancelled)
            }
            press("", code: 126)
            press("", code: 126)
            try await Task.sleep(for: .milliseconds(140))
            press("\r", code: 36)
            for _ in 0..<100 where engine.run(menuID)?.status == .running { try await Task.sleep(for: .milliseconds(30)) }
            let transcript = try LogReader.read(engine.logURL(menuID))?.text
            guard transcript?.contains("\(selected) iPad Pro") == true, engine.waiting.count == 1, cleared == [menuID] else {
                throw CocoaError(.userCancelled)
            }
            try await capture("input-finished", fit: false)
            ui.showWaiting()
            precondition(ui.screen == .log(inputID))
            try await capture("input-line", fit: false)
            guard let editor = window.firstResponder as? NSTextView, editor.isFieldEditor else {
                print("The input field did not become first responder")
                throw CocoaError(.userCancelled)
            }
            editor.insertText(sample("Release Candidate", "릴리즈 후보"), replacementRange: NSRange(location: NSNotFound, length: 0))
            try await Task.sleep(for: .milliseconds(100))
            let send = CGPoint(x: 600, y: window.frame.height - 66)
            try await mouse(.leftMouseDown, send)
            try await mouse(.leftMouseUp, send)
            for _ in 0..<100 where !engine.active.isEmpty { try await Task.sleep(for: .milliseconds(30)) }
            let answer = try LogReader.read(engine.logURL(inputID))?.text ?? ""
            guard engine.waiting.isEmpty && engine.active.isEmpty && cleared == [menuID, inputID],
                  answer.contains(sample("Release Candidate", "릴리즈 후보")) else { throw CocoaError(.userCancelled) }
            let cancelID = try engine.start(command)
            ui.showLog(cancelID)
            for _ in 0..<100 where engine.waiting.isEmpty { try await Task.sleep(for: .milliseconds(30)) }
            press("q", code: 12)
            for _ in 0..<100 where !engine.active.isEmpty { try await Task.sleep(for: .milliseconds(30)) }
            guard engine.run(cancelID)?.status == .stopped, engine.unreadFailures.isEmpty,
                  engine.waiting.isEmpty else { throw CocoaError(.userCancelled) }
            print("Verified two background prompts, input notification routing, keyboard menu, line response and clearing")
            window.orderOut(nil)
            return
        }

        func openContextMenu(_ id: UUID, control: Bool = false, captureAs name: String) async throws {
            guard let rect = ui.drag.frames[.command(id)],
                  let viewport = ui.drag.frames[.viewport], rect.intersects(viewport) else {
                print("Missing target for \(name)")
                throw CocoaError(.fileReadUnknown)
            }
            let visible = rect.intersection(viewport)
            let point = CGPoint(x: visible.midX, y: visible.midY)
            let runs = engine.runs
            if control {
                try await mouse(.leftMouseDown, point, modifiers: .control)
                try await mouse(.leftMouseUp, point, modifiers: .control)
            } else {
                try await mouse(.rightMouseDown, point)
                try await mouse(.rightMouseUp, point)
            }
            try await capture(name)
            let menu = ui.actionFrame
            print("\(name) click \(point) menu \(menu)")
            guard ui.actionsOpen, ui.currentRow?.id == id, engine.runs == runs,
                  host.bounds.insetBy(dx: 9, dy: 9).contains(menu),
                  menu.minY <= point.y, menu.maxY >= point.y,
                  min(abs(menu.minX - point.x), abs(menu.maxX - point.x)) <= 6 else {
                throw CocoaError(.userCancelled)
            }
            press("", code: 53)
            for _ in 0..<20 where !ui.actionFrame.isNull {
                try await Task.sleep(for: .milliseconds(15))
            }
            precondition(!ui.actionsOpen && ui.actionFrame.isNull)
        }

        func checkNavigation(_ name: String) async throws {
            let previousSelection = ui.selection
            defer { ui.selection = previousSelection }
            let frame = window.frame
            let content = host.frame
            let topLeft = CGPoint(x: frame.minX, y: frame.maxY)
            func check(_ step: String) throws {
                guard window.frame == frame, host.frame == content, ui.panelHeight == frame.height else {
                    print("Window moved during \(step): \(frame) -> \(window.frame), content \(content) -> \(host.frame)")
                    throw CocoaError(.userCancelled)
                }
            }
            let plus = CGPoint(x: 626, y: 30)
            try await mouse(.leftMouseDown, plus)
            try await mouse(.leftMouseUp, plus)
            guard ui.screen == .editor else { throw CocoaError(.userCancelled) }
            try await capture("editor-\(name)", fit: false)
            try check("add")
            if ui.layout == .smallGrid {
                press("i", command: true)
                try await capture("icons-compact", fit: false)
                try check("choose icon")
                press("", code: 53)
            }
            press("", code: 53)
            try await Task.sleep(for: .milliseconds(120))
            try check("cancel")
            press("e", command: true)
            guard ui.screen == .editor else { throw CocoaError(.userCancelled) }
            try await Task.sleep(for: .milliseconds(120))
            try check("edit")
            press("", code: 53)
            press("g", command: true)
            ui.groupDraft.name = sample("Window Size Test", "창 크기 테스트")
            let groupID = ui.groupDraft.id
            try await Task.sleep(for: .milliseconds(150))
            try check("new group")
            press("s", command: true)
            try await Task.sleep(for: .milliseconds(160))
            guard ui.screen == .list, engine.group(groupID) != nil else { throw CocoaError(.userCancelled) }
            try check("save group")
            try engine.deleteGroup(groupID)
            try await Task.sleep(for: .milliseconds(120))
            try check("delete group")
            print("Stable \(name) at \(topLeft) size \(frame.size) for add, edit, cancel and save")
        }

        func checkMoreButton(_ id: UUID, trailingOffset: CGFloat) async throws {
            let rect = ui.drag.frames[.command(id)]!
            ui.previewHoveredRow = id
            try await Task.sleep(for: .milliseconds(110))
            let point = CGPoint(x: rect.maxX - trailingOffset, y: ui.layout == .list ? rect.midY : rect.minY + 22.5)
            try await mouse(.leftMouseDown, point)
            try await mouse(.leftMouseUp, point)
            ui.previewHoveredRow = nil
            try await Task.sleep(for: .milliseconds(100))
            guard ui.actionsOpen, ui.currentRow?.id == id, abs(ui.actionFrame.maxX - point.x + 5) < 1 else {
                try await capture("context-error")
                print("More button error \(ui.layout) at \(point) menu \(ui.actionFrame)")
                throw CocoaError(.userCancelled)
            }
            press("", code: 53)
            try await Task.sleep(for: .milliseconds(100))
        }

        func drag(_ source: UUID, group: Bool = false, onto target: DropZone, after: Bool = false, cancel: Bool = false,
                  captureAs name: String? = nil) async throws {
            let zone: DropZone = group ? .heading(source) : .command(source)
            guard let from = ui.drag.frames[zone], let to = ui.drag.frames[target] else {
                print("Missing drag frame. Source \(source), target \(target). Frames \(ui.drag.frames)")
                throw CocoaError(.fileReadUnknown)
            }
            let start = CGPoint(x: from.midX, y: from.midY)
            var end = CGPoint(x: to.midX, y: to.midY)
            if case .command = target {
                if ui.layout == .list { end.y += to.height * (after ? 0.25 : -0.25) }
                else { end.x += to.width * (after ? 0.25 : -0.25) }
            }
            let previous = engine.commands
            let initialRuns = engine.runs
            try await mouse(.leftMouseDown, start)
            try await mouse(.leftMouseDragged, CGPoint(x: start.x + 12, y: start.y + 3))
            try await mouse(.leftMouseDragged, end)
            guard ui.drag.preview?.item.id == source, ui.drag.preview?.target != nil else {
                print("Drag failed for \(ui.layout) from \(start) to \(end)")
                print("Preview: \(String(describing: ui.drag.preview)), viewport: \(String(describing: ui.drag.frames[.viewport]))")
                print("Target: \(String(describing: ui.drag.frames[target])), bounds: \(host.bounds), window: \(window.frame)")
                throw CocoaError(.userCancelled)
            }
            if let name { try await capture(name, fit: false) }
            if cancel { press("", code: 53) }
            try await mouse(.leftMouseUp, end)
            precondition(ui.drag.preview == nil && engine.runs == initialRuns && ui.screen == .list)
            if cancel { precondition(engine.commands == previous) }
        }

        try await capture("commands")
        try await checkProjectLinks()
        press("n", command: true)
        let command = DeckCommand(name: sample("Test Log Output", "로그 출력 테스트"),
                                  script: "printf 'RunDeck\\n'; sleep 1; echo 'stderr test' >&2; exit 23",
                                  icon: .tests, pinned: true)
        ui.draft = command
        try await capture("editor")
        let missing = CommandIcon.allCases.filter { NSImage(systemSymbolName: $0.symbol, accessibilityDescription: nil) == nil }
        print("Icon samples: \(CommandIcon.allCases.count), missing: \(missing)")
        precondition(missing.isEmpty && IconSection.all.flatMap(\.icons) == CommandIcon.allCases)
        let iconButton = CGPoint(x: 48, y: 121)
        try await mouse(.leftMouseDown, iconButton)
        try await mouse(.leftMouseUp, iconButton)
        precondition(ui.iconPickerOpen)
        try await capture("icon-palette")
        let hammer = CGPoint(x: 124, y: 225)
        try await mouse(.leftMouseDown, hammer)
        try await mouse(.leftMouseUp, hammer)
        precondition(ui.iconPickerOpen && ui.iconPicker.main == .symbol(.build) && ui.draft == command)
        press("\r", code: 36)
        precondition(!ui.iconPickerOpen && ui.draft.icon == .build)
        press("i", command: true)
        press("", code: 125)
        precondition(ui.iconPicker.cursor?.choice == .symbol(.tests))
        press("", code: 53)
        precondition(!ui.iconPickerOpen && ui.draft.icon == .build)
        press("i", command: true)
        ui.iconPicker.filters.category = .development
        press("", code: 124)
        press("", code: 124)
        press("\r", code: 36)
        precondition(!ui.iconPickerOpen && ui.draft.icon == .tests)
        print("Icon chooser clicks, keyboard navigation and cancellation verified")
        press("s", command: true)
        precondition(engine.command(command.id) == command)
        press("k", command: true)
        try await capture("actions")
        press("", code: 53)
        press("\r", code: 36)
        guard case .log(let id) = ui.screen else { throw CocoaError(.userCancelled) }
        try await capture("running")
        ui.visible = false
        try await Task.sleep(for: .seconds(1.5))
        precondition(engine.run(id)?.exitCode == 23 && engine.unreadFailures.count == 1)
        ui.visible = true
        ui.showList(history: false)
        try await capture("failure")
        press("2", command: true)
        try await capture("grid-failure")
        press("3", command: true)
        try await capture("compact-failure")
        press("1", command: true)
        press("y", command: true)
        try await capture("history")
        press("2", command: true)
        try await capture("history-grid")
        precondition(engine.layout == .list && engine.historyLayout == .grid)
        press("3", command: true)
        try await capture("history-compact")
        try await openContextMenu(id, captureAs: "context-history")
        press("\r", code: 36)
        precondition(engine.unreadFailures.isEmpty)
        try await capture("log")
        press("f", command: true)
        try await capture("find")
        press("", code: 53)
        precondition(ui.screen == .log(id) && !ui.findingLog)

        ui.showList(history: false)
        for item in engine.commands { try engine.deleteCommand(item.id) }
        for group in engine.groups { try engine.deleteGroup(group.id) }
        let examples: [(String, String, CommandIcon)] = [
            (sample("Run Test App", "테스트 앱 실행"), "npm run dev", .app),
            (sample("Build Mac App", "Mac 앱 빌드"), "npm run build", .build),
            (sample("Build for iOS", "iOS 실기기 빌드"), sample("bash 'build-device.command'", "bash '실기기 빌드.command'"), .phone),
            (sample("Start Server", "테스트 서버 실행"), "npm run dev", .server),
            (sample("Unit Tests", "단위 테스트"), "swift test", .tests),
            (sample("Python Script", "Python 스크립트"), "python3 main.py", .python),
            (sample("Release Build", "릴리즈 빌드"), "swift build -c release", .build),
            (sample("List Resources", "리소스 확인"), "ls -lh Resources", .folder)
        ]
        for (index, item) in examples.enumerated().reversed() {
            let sample = DeckCommand(name: item.0, directory: index < 2 ? "~/Projects/BookManager" : "~/Projects/Ridibook",
                                     script: item.1, icon: item.2, pinned: index == 0 || index == 2)
            try engine.save(sample)
        }
        let bookManager = sample("BookManager", "북매니저")
        let ridibook = sample("Ridibook", "리디북")
        let testTools = sample("Test Tools", "테스트 도구")
        for name in [bookManager, ridibook] {
            press("g", command: true)
            ui.groupDraft.name = name
            ui.namingGroup = false
            ui.members = Set(engine.commands.filter { ($0.project == "BookManager") == (name == bookManager) }.map(\.id))
            if name == bookManager { try await capture("group-editor") }
            press("s", command: true)
            ui.chooseGroup(.all)
        }
        precondition(ui.sections.map { $0.rows.count } == [2, 6])
        try await capture("projects")
        let top = window.frame.maxY
        let left = window.frame.minX
        try await checkNavigation("list")
        press("2", command: true)
        precondition(ui.layout == .grid)
        try await capture("grid")
        precondition(window.frame.maxY == top && window.frame.minX == left)
        try await checkNavigation("grid")
        press("", code: 124)
        precondition(ui.currentRow?.command.name == examples[1].0)
        press("", code: 125)
        precondition(ui.currentRow?.command.name == examples[3].0)
        press("", code: 125)
        precondition(ui.currentRow?.command.name == examples[6].0)
        press("", code: 123)
        precondition(ui.currentRow?.command.name == examples[5].0)
        press("", code: 126)
        precondition(ui.currentRow?.command.name == examples[2].0)
        press("3", command: true)
        precondition(ui.layout == .smallGrid)
        try await capture("compact")
        precondition(window.frame.maxY == top && window.frame.minX == left)
        try await checkNavigation("compact")
        press("", code: 124)
        press("", code: 124)
        press("", code: 124)
        precondition(ui.currentRow?.command.name == examples[5].0)
        press("", code: 126)
        precondition(ui.currentRow?.command.name == examples[1].0)
        press("", code: 125)
        press("", code: 123)
        press("1", command: true)
        precondition(ui.layout == .list && ui.currentRow?.command.name == examples[2].0)
        ui.selection = nil
        try engine.setCollapsed(true, groupID: engine.groups[0].id)
        precondition(ui.currentRow?.command.name == examples[2].0)
        try await capture("folded")
        ui.query = bookManager
        try await capture("search")
        precondition(ui.sections.flatMap(\.visibleRows).count == 2)
        ui.chooseGroup(.group(engine.groups[1].id))
        try await capture("filtered")
        press("n", command: true)
        precondition(ui.draftGroupName == ridibook && ui.draft.directory == "~/Projects/Ridibook")
        press("", code: 53)
        precondition(ui.screen == .list)
        ui.chooseGroup(.all)
        try engine.setCollapsed(false)
        try await capture("move-start")
        let first = ui.sections[0].rows[0].id
        let second = ui.sections[0].rows[1].id
        let third = ui.sections[1].rows[0].id
        let last = ui.sections[1].rows.last!.id
        var lastSample = engine.command(last)!
        lastSample.confirm = true
        try engine.save(lastSample, rememberDirectory: false)
        try await openContextMenu(last, control: true, captureAs: "context-list-bottom")
        try await checkMoreButton(last, trailingOffset: 61)
        try await drag(first, onto: .command(second), after: true, captureAs: "move-list")
        precondition(ui.sections[0].rows.map(\.id) == [second, first])
        press("2", command: true)
        try await capture("move-tiles")
        try await openContextMenu(last, captureAs: "context-grid-right")
        try await checkMoreButton(last, trailingOffset: 50.5)
        try await drag(first, onto: .command(third), captureAs: "move-grid")
        precondition(ui.sections[1].rows.first?.id == first)
        var menuSample = engine.command(second)!
        menuSample.confirm = true
        try engine.save(menuSample, rememberDirectory: false)
        press("3", command: true)
        try await capture("move-small")
        try await openContextMenu(second, captureAs: "context-compact-left")
        press("k", command: true)
        try await capture("context-keyboard")
        let tile = ui.drag.frames[.command(second)]!
        precondition(abs(ui.actionFrame.minX - tile.maxX - 6) <= 1)
        let beforeDismiss = engine.runs
        let outside = CGPoint(x: tile.midX, y: tile.midY)
        try await mouse(.leftMouseDown, outside)
        try await mouse(.leftMouseUp, outside)
        guard !ui.actionsOpen, ui.currentRow?.id == second, engine.runs == beforeDismiss else {
            print("Dismissal failed open=\(ui.actionsOpen), selected=\(String(describing: ui.currentRow?.id)), expected=\(second)")
            throw CocoaError(.userCancelled)
        }
        // The offscreen panel does not receive pointer-enter notifications.
        // Reveal the hover controls and send a real click to the ellipsis.
        let morePoint = CGPoint(x: tile.minX + 14.5, y: tile.minY + 14.5)
        ui.previewHoveredRow = second
        try await capture("context-hover")
        try await mouse(.leftMouseDown, morePoint)
        try await mouse(.leftMouseUp, morePoint)
        ui.previewHoveredRow = nil
        try await capture("context-ellipsis")
        guard ui.actionsOpen, abs(ui.actionFrame.minX - morePoint.x - 5) < 1, ui.currentRow?.id == second,
              let index = ui.actions(for: ui.currentRow).firstIndex(where: { $0.title == localized("Edit") }) else {
            print("Ellipsis failed at \(morePoint), menu \(ui.actionFrame)")
            throw CocoaError(.userCancelled)
        }
        let editPoint = CGPoint(x: ui.actionFrame.midX, y: ui.actionFrame.minY + 49 + CGFloat(index * 32))
        try await mouse(.leftMouseDown, editPoint)
        try await mouse(.leftMouseUp, editPoint)
        guard ui.screen == .editor, ui.draft.id == second, !ui.actionsOpen, engine.runs == beforeDismiss else {
            print("Edit from context menu failed at \(editPoint)")
            throw CocoaError(.userCancelled)
        }
        press("", code: 53)
        try await Task.sleep(for: .milliseconds(180))
        print("Context menus verified for all three layouts, history, Control-click and keyboard")
        try await drag(first, onto: .command(third), after: true, cancel: true)
        try await drag(first, onto: .command(third), after: true)
        precondition(ui.sections[1].rows[1].id == first)
        press("g", command: true)
        ui.groupDraft.name = testTools
        press("i", command: true)
        press("", code: 124)
        precondition(ui.iconPicker.cursor?.section == .frequent)
        press("", code: 123)
        precondition(ui.iconPicker.cursor?.choice == .symbol(.moon))
        ui.iconPicker.filters.category = .development
        press("", code: 125)
        press("", code: 123)
        press("", code: 123)
        press("", code: 123)
        press("\r", code: 36)
        precondition(ui.groupDraft.icon == .tools)
        precondition(ui.members.isEmpty && ui.namingGroup)
        try await capture("new-group")
        press("\r", code: 36, command: true)
        precondition(ui.screen == .groupEditor && engine.group(ui.groupDraft.id) == nil)
        press("s", command: true)
        precondition(ui.sections.count == 3 && ui.sections[2].rows.isEmpty)
        let empty = ui.groupDraft.id
        try await capture("empty-group", fit: false)
        try await drag(first, onto: .groupBody(empty), captureAs: "move-empty")
        precondition(engine.command(first)?.groupID == empty)
        try await capture("moved")
        try await drag(first, onto: .heading(engine.groups[0].id))
        precondition(ui.sections[0].rows.map(\.id) == [second, first])
        let order = engine.groups.map(\.id)
        let commands = engine.commands
        try await Task.sleep(for: .milliseconds(130))
        try await drag(empty, group: true, onto: .heading(order[0]), captureAs: "move-group")
        precondition(engine.groups.map(\.id) == [empty, order[0], order[1]])
        try await Task.sleep(for: .milliseconds(130))
        try await drag(empty, group: true, onto: .heading(order[1]))
        precondition(engine.groups.map(\.id) == order && engine.commands == commands)
        try await Task.sleep(for: .milliseconds(130))
        try await drag(order[1], group: true, onto: .heading(order[0]), captureAs: "move-populated-group")
        precondition(ui.sections[0].rows.count == 6 && ui.sections[1].rows.count == 2)
        try await Task.sleep(for: .milliseconds(130))
        try await drag(order[1], group: true, onto: .heading(order[0]))
        precondition(engine.groups.map(\.id) == order && engine.commands == commands)
        print("Group reorder verified")
        // A plain click must still trigger the primary action, without running the example.
        var safe = engine.command(first)!
        safe.confirm = true
        try engine.save(safe)
        try await Task.sleep(for: .milliseconds(100))
        let cell = ui.drag.frames[.command(first)]!
        let clickPoint = CGPoint(x: cell.midX, y: cell.midY)
        try await mouse(.leftMouseDown, clickPoint)
        try await mouse(.leftMouseUp, clickPoint)
        precondition(ui.prompt != nil)
        ui.prompt = nil
        print("Drag, cancellation, empty group, and click verified")
        let stopTest = DeckCommand(name: sample("Stop a Job", "작업 중지 테스트"),
                                   script: sample("echo 'Ready'; sleep 30", "echo '준비 완료'; sleep 30"), icon: .tests)
        try engine.save(stopTest, groupName: bookManager)
        ui.chooseGroup(.group(engine.groups[0].id))
        for (key, name) in [("1", "stop-list"), ("2", "stop-grid"), ("3", "stop-small")] {
            press(key, command: true)
            let current = engine.command(stopTest.id)!
            let runID = try engine.start(current)
            try await capture(name)
            let rect = ui.drag.frames[.command(current.id)]!
            let button: CGPoint
            switch ui.layout {
            case .list: button = CGPoint(x: rect.maxX - 41, y: rect.midY)
            case .grid: button = CGPoint(x: rect.maxX - 23, y: rect.minY + 23)
            case .smallGrid: button = CGPoint(x: rect.minX + 16, y: rect.minY + 16)
            }
            try await mouse(.leftMouseDown, button)
            try await mouse(.leftMouseUp, button)
            for _ in 0..<100 where engine.run(runID)?.status == .running {
                try await Task.sleep(for: .milliseconds(35))
            }
            guard engine.run(runID)?.status == .stopped, ui.screen == .list else {
                engine.stop(runID)
                print("Stop failed in \(name) at \(button)")
                throw CocoaError(.userCancelled)
            }
            print("\(name) stopped without navigation")
        }
        ui.chooseGroup(.all)
        press("1", command: true)
        for i in 1...15 {
            try engine.save(DeckCommand(name: sample("Scroll Test \(i)", "스크롤 테스트 \(i)"), script: "true"), groupName: testTools)
        }
        try await capture("long-list")
        guard let start = ui.drag.frames[.command(stopTest.id)], let area = ui.drag.frames[.viewport] else {
            throw CocoaError(.fileReadUnknown)
        }
        let bottom = CGPoint(x: area.midX, y: area.maxY - 8)
        try await mouse(.leftMouseDown, CGPoint(x: start.midX, y: start.midY))
        try await mouse(.leftMouseDragged, CGPoint(x: start.midX, y: start.midY + 10))
        try await mouse(.leftMouseDragged, bottom)
        try await Task.sleep(for: .milliseconds(600))
        let scrolled = ui.drag.frames[.command(stopTest.id)]?.midY ?? -100
        print("Scroll movement: \(start.midY - scrolled)")
        guard scrolled < start.midY - 50 else { throw CocoaError(.userCancelled) }
        press("", code: 53)
        try await mouse(.leftMouseUp, bottom)
        precondition(engine.command(stopTest.id)?.groupID == order[0])
        let localIcon = URL(fileURLWithPath: fm.currentDirectoryPath)
            .appendingPathComponent(".build/RunDeck.iconset/icon_256x256.png")
        if fm.fileExists(atPath: localIcon.path) {
            ui.chooseGroup(.group(order[0]))
            ui.edit(stopTest)
            ui.draftGroupName = bookManager
            ui.openIconPicker()
            try ui.importIcon(from: localIcon)
            let iconID = ui.iconPicker.main!.imageID!
            precondition(ui.iconPickerOpen && ui.draft.customIconID == nil && ui.image(for: iconID) != nil)
            let invalid = temporary.appendingPathComponent("wrong.png")
            try Data("broken".utf8).write(to: invalid)
            do {
                try ui.importIcon(from: invalid)
                preconditionFailure("Accepted invalid image")
            } catch {
                precondition(ui.iconPicker.main == .image(iconID) && ui.draft.customIconID == nil)
            }
            ui.applyIcons()
            precondition(!ui.iconPickerOpen && ui.draft.customIconID == iconID)
            try await capture("custom-icon-editor")
            press("s", command: true)
            precondition(ui.image(for: iconID) != nil && fm.fileExists(atPath: engine.iconURL(iconID).path))
            press("2", command: true)
            ui.chooseGroup(.group(order[0]))
            try await capture("custom-icon")
        }
        window.orderOut(nil)
    }

    private static func checkSaveShortcut(ui: Launcher, window: LauncherPanel) async throws {
        struct SavedLibrary: Decodable {
            let commands: [DeckCommand]
            let groups: [DeckGroup]
        }
        let engine = ui.engine
        window.makeKey()
        func saved() throws -> SavedLibrary {
            let data = try Data(contentsOf: engine.root.appendingPathComponent("Deck.json"))
            return try JSONDecoder().decode(SavedLibrary.self, from: data)
        }
        func settle() async throws {
            try await Task.sleep(for: .milliseconds(180))
            window.contentView?.layoutSubtreeIfNeeded()
        }
        func send(_ key: String, ignoringModifiers: String? = nil, code: UInt16 = 1,
                  modifiers: NSEvent.ModifierFlags = .command, viaPanel: Bool = false) {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers,
                                        timestamp: ProcessInfo.processInfo.systemUptime,
                                        windowNumber: window.windowNumber, context: nil, characters: key,
                                        charactersIgnoringModifiers: ignoringModifiers ?? key, isARepeat: false,
                                        keyCode: code)!
            if viaPanel { window.sendEvent(event) }
            else { NSApp.sendEvent(event) }
        }
        var failed = [String]()
        func check(_ name: String, _ passed: Bool) {
            print("Save shortcut", name, passed ? "OK" : "FAILED", ui.screen, ui.editError ?? "")
            if !passed { failed.append(name) }
        }
        func compose(in field: NSTextView) {
            field.setMarkedText("한", selectedRange: NSRange(location: 1, length: 0),
                                replacementRange: NSRange(location: (field.string as NSString).length, length: 0))
            check("marked input", field.hasMarkedText())
        }
        for key in ["s", "ㄴ"] {
            var command = DeckCommand(name: "저장 " + key, script: "echo ok")
            ui.edit(command)
            try await settle()
            guard let name = window.firstResponder as? NSTextView, name.isFieldEditor else {
                throw CocoaError(.userCancelled)
            }
            send("\r", code: 36)
            send(key, modifiers: [.command, .shift])
            check("Command-Return and Shift-Command-S", ui.screen == .editor && engine.command(command.id) == nil)
            if key == "ㄴ" {
                compose(in: name)
                command.name += "한"
            }
            send(key)
            try await settle()
            let commands = try saved().commands
            check("command " + key, ui.screen == .list && commands.contains(command))

            var group = engine.groups[0]
            ui.editGroup(group)
            group.name = "그룹 " + key
            ui.groupDraft.name = group.name
            try await settle()
            guard let groupName = window.firstResponder as? NSTextView, groupName.isFieldEditor else {
                throw CocoaError(.userCancelled)
            }
            if key == "ㄴ" {
                compose(in: groupName)
                group.name += "한"
            }
            send(key)
            try await settle()
            let groups = try saved().groups
            check("group " + key, ui.screen == .list && groups.contains(group))
        }
        let command = DeckCommand(name: "Script", script: "echo ")
        ui.edit(command)
        try await settle()
        func scriptView(_ parent: NSView) -> NSTextView? {
            if let editor = parent as? NSTextView, !editor.isFieldEditor { return editor }
            for view in parent.subviews {
                if let editor = scriptView(view) { return editor }
            }
            return nil
        }
        guard let host = window.contentView, let field = scriptView(host), window.makeFirstResponder(field) else {
            throw CocoaError(.fileReadUnknown)
        }
        compose(in: field)
        send("s", ignoringModifiers: "ㄴ", viaPanel: true)
        try await settle()
        let script = try saved().commands.first { $0.id == command.id }?.script
        check("script composition", ui.screen == .list && script == "echo 한")
        guard failed.isEmpty else {
            print("Failed save checks:", failed)
            throw CocoaError(.fileWriteUnknown)
        }
    }
}
#endif
