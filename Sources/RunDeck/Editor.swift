import SwiftUI
import RunDeckCore

struct CommandEditor: View {
    @EnvironmentObject private var ui: Launcher
    @EnvironmentObject private var engine: DeckEngine
    @FocusState private var nameFocused: Bool

    private static let templates: [DeckCommand] = [
        DeckCommand(name: "Swift 빌드", script: "swift build -c release", icon: .build),
        DeckCommand(name: "Swift 테스트", script: "swift test", icon: .tests),
        DeckCommand(name: "개발 서버 실행", script: "npm run dev", icon: .server),
        DeckCommand(name: "테스트 앱 빌드 후 열기", script: "npm run build && open \"dist/MyApp.app\"", icon: .app),
        DeckCommand(name: "실기기 빌드 스크립트", script: "bash \"./실기기 빌드.command\"", icon: .phone, confirm: true),
        DeckCommand(name: "Android 디버그 앱 설치", script: "./gradlew installDebug", icon: .android, confirm: true),
        DeckCommand(name: "Python 스크립트 실행", script: "python3 main.py", icon: .python)
    ]

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Glyph("arrow.left", "돌아가기 (Esc)", filled: true) { ui.back() }
                Text(ui.isNew ? "새 명령어" : "명령어 편집").font(.system(size: 16, weight: .semibold))
                Spacer()
                Button(action: chooseFile) {
                    Label("파일에서 추가", systemImage: "doc.badge.plus")
                        .padding(.horizontal, 7).frame(height: 28)
                }
                .buttonStyle(SoftButton())
                .foregroundStyle(Theme.label)
                .help("Python, 셸 스크립트, 실행 파일 또는 앱에서 명령 만들기")
                Menu {
                    ForEach(Self.templates) { template in
                        Button { propose(template) } label: {
                            Label(template.name, systemImage: template.icon.symbol)
                        }
                    }
                } label: {
                    Label("예시 불러오기", systemImage: "square.stack.3d.up")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
            .padding(.horizontal, 19)
            .frame(height: PanelView.headerHeight)
            Rule()
            VStack(alignment: .leading, spacing: ui.panelHeight < 470 ? 11 : 14) {
                HStack(alignment: .bottom, spacing: 12) {
                    VStack(alignment: .leading, spacing: 7) {
                        fieldTitle("이름")
                        HStack(spacing: 8) {
                            IconChooser()
                            TextField("예: iOS 테스트 빌드", text: $ui.draft.name)
                                .textFieldStyle(.plain).focused($nameFocused)
                                .accessibilityLabel("명령어 이름")
                        }
                        .padding(.horizontal, 9).frame(height: 40)
                        .background(inputBackground)
                    }
                    VStack(alignment: .leading, spacing: 7) {
                        fieldTitle("그룹")
                        HStack(spacing: 4) {
                            TextField("그룹 이름 입력", text: $ui.draftGroupName)
                                .textFieldStyle(.plain)
                                .accessibilityLabel("그룹 이름")
                            Menu {
                                Button("그룹 없음") { ui.draftGroupName = "" }
                                Divider()
                                ForEach(engine.groups) { group in
                                    Button(group.name) { ui.draftGroupName = group.name }
                                }
                            } label: {
                                Image(systemName: "chevron.down").font(.system(size: 11, weight: .medium))
                                    .frame(width: 24, height: 26)
                            }
                            .menuStyle(.borderlessButton)
                            .menuIndicator(.hidden)
                            .fixedSize()
                            .help("그룹 선택 · 새 이름을 입력하면 그룹이 만들어집니다.")
                        }
                        .padding(.leading, 10).padding(.trailing, 5)
                        .frame(width: ui.narrow ? 130 : 165, height: 40)
                        .background(inputBackground)
                    }
                    VStack(alignment: .leading, spacing: 7) {
                        fieldTitle("셸")
                        Picker("셸", selection: $ui.draft.shell) {
                            ForEach(Shell.allCases, id: \.self) { shell in
                                Text(shell.displayName).tag(shell)
                            }
                        }
                        .labelsHidden()
                        .frame(width: ui.narrow ? 115 : 135, height: 40)
                        .help("로그인 셸로 실행합니다. 별칭이나 nvm이 필요하면 zsh (.zshrc)를 선택하세요.")
                    }
                }
                VStack(alignment: .leading, spacing: 7) {
                    fieldTitle("작업 폴더")
                    HStack(spacing: 9) {
                        Image(systemName: "folder").foregroundStyle(Theme.dim)
                        TextField("~/Projects/MyApp", text: $ui.draft.directory)
                            .font(.system(size: 12.5, design: .monospaced))
                            .textFieldStyle(.plain)
                            .accessibilityLabel("작업 폴더 경로")
                        recentFolders
                        Button(action: chooseFolder) {
                            Text("선택…").font(.system(size: 12))
                                .padding(.horizontal, 9).frame(height: 26)
                        }
                        .buttonStyle(SoftButton(filled: true))
                    }
                    .padding(.horizontal, 10).frame(height: 39)
                    .background(inputBackground)
                }
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        fieldTitle("실행할 명령어")
                        Spacer()
                        Text("여러 줄 입력 가능").font(.system(size: 11)).foregroundStyle(Theme.dim)
                    }
                    ZStack(alignment: .topLeading) {
                        if ui.draft.script.isEmpty {
                            Text("swift build && swift test")
                                .font(.system(size: 13, design: .monospaced))
                                .foregroundStyle(Theme.dim.opacity(0.65))
                                .padding(12)
                        }
                        ScriptBox(text: $ui.draft.script)
                    }
                    .frame(maxWidth: .infinity, minHeight: ui.panelHeight < 420 ? 56 : 80, maxHeight: .infinity)
                    .background(inputBackground)
                }
                HStack(spacing: 20) {
                    Toggle("즐겨찾기", isOn: $ui.draft.pinned)
                    Toggle("실행 전 확인", isOn: $ui.draft.confirm)
                    Spacer()
                    terminalMode
                }
                .toggleStyle(.checkbox)
                .font(.system(size: 12.5))
            }
            .padding(.horizontal, 22)
            .padding(.vertical, ui.panelHeight < 470 ? 12 : 18)
            Footer {
                if let problem = ui.editError {
                    Text(problem).font(.system(size: 11.5)).foregroundStyle(Theme.danger)
                        .lineLimit(1).truncationMode(.tail).help(problem)
                }
                Spacer(minLength: 4)
                ShortcutButton(title: "저장", keys: "⌘↩", tint: Theme.accent) { ui.save() }
            }
        }
        .onAppear { nameFocused = true }
        .onChange(of: ui.draft) { _, _ in ui.editError = nil }
    }

    private func fieldTitle(_ text: String) -> some View {
        Text(text).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.label)
    }

    private var terminalMode: some View {
        let automatic = ui.draft.terminalInput == nil
        let description = ui.draft.usesTerminal ? "대화형" : "로그 전용"
        return Menu {
            Picker("터미널 입력", selection: $ui.draft.terminalInput) {
                Text("자동 감지").tag(nil as Bool?)
                Text("항상 대화형").tag(true as Bool?)
                Text("로그 전용").tag(false as Bool?)
            }
        } label: {
            Label(automatic ? "자동 · \(description)" : description, systemImage: "keyboard")
                .foregroundStyle(ui.draft.usesTerminal ? Theme.accent : Theme.label)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("자동 감지는 .command, 셸·Python 스크립트와 입력 명령을 대화형 터미널에서 실행합니다.")
    }

    private var recentFolders: some View {
        Menu {
            if engine.recentDirectories.isEmpty {
                Text("명령어를 저장하면 여기에 표시됩니다.")
            } else {
                ForEach(engine.recentDirectories, id: \.self) { path in
                    Button { ui.draft.directory = path } label: {
                        Label(path, systemImage: ui.draft.shortPath == path ? "checkmark" : "folder")
                    }
                }
                Divider()
                Button("최근 폴더 목록 지우기") { ui.attempt { try engine.clearRecentDirectories() } }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "clock.arrow.circlepath")
                Text("최근 폴더")
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .medium))
            }
            .font(.system(size: 12))
            .padding(.horizontal, 8).frame(height: 26)
            .foregroundStyle(Theme.label)
            .background(Theme.ink.opacity(0.075), in: RoundedRectangle(cornerRadius: 6))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("최근 저장한 작업 폴더 10개")
    }

    private var inputBackground: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(Theme.terminal)
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.rule))
    }

    private func propose(_ command: DeckCommand, useFolder: Bool = false) {
        let apply = {
            if ui.draft.name.isEmpty { ui.draft.name = command.name }
            if ui.draft.customIconID == nil { ui.draft.icon = command.icon }
            ui.draft.script = command.script
            if command.confirm { ui.draft.confirm = true }
            if useFolder { ui.draft.directory = command.shortPath }
        }
        if ui.draft.script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            apply()
            return
        }
        ui.prompt = Prompt(title: "입력한 명령을 바꿀까요?",
                           message: "\(useFolder ? command.shortPath : ui.draft.directory)\n\(command.script)",
                           button: "적용", destructive: false, perform: apply)
    }

    private func chooseFile() {
        guard let url = pick(folder: false) else { return }
        guard let command = DeckCommand.forFile(url) else {
            ui.editError = "Python, 셸 스크립트, 실행 파일 또는 앱을 선택하세요."
            return
        }
        propose(command, useFolder: true)
    }

    private func chooseFolder() {
        if let url = pick(folder: true) {
            ui.draft.directory = (url.path as NSString).abbreviatingWithTildeInPath
        }
    }

    private func pick(folder: Bool) -> URL? {
        let picker = NSOpenPanel()
        picker.title = folder ? "작업 폴더 선택" : "실행할 파일 선택"
        picker.prompt = "선택"
        picker.canChooseDirectories = folder
        picker.canChooseFiles = !folder
        picker.allowsMultipleSelection = false
        picker.directoryURL = URL(fileURLWithPath: ui.draft.path, isDirectory: true)
        picker.level = .modalPanel
        ui.choosingFolder = true
        defer { ui.choosingFolder = false }
        return picker.runModal() == .OK ? picker.url : nil
    }
}

private struct ScriptBox: NSViewRepresentable {
    @Binding var text: String

    final class Coordinator: NSObject, NSTextViewDelegate {
        let text: Binding<String>
        init(_ text: Binding<String>) { self.text = text }

        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? NSTextView else { return }
            text.wrappedValue = view.string
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator($text) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        let field = scroll.documentView as! NSTextView
        field.drawsBackground = false
        field.delegate = context.coordinator
        field.isRichText = false
        field.allowsUndo = true
        field.isAutomaticQuoteSubstitutionEnabled = false
        field.isAutomaticDashSubstitutionEnabled = false
        field.isAutomaticTextReplacementEnabled = false
        field.isAutomaticSpellingCorrectionEnabled = false
        field.isContinuousSpellCheckingEnabled = false
        field.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        field.textColor = .labelColor
        field.insertionPointColor = .labelColor
        field.textContainerInset = NSSize(width: 7, height: 12)
        field.setAccessibilityLabel("실행할 명령어")
        field.string = text
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let field = scroll.documentView as? NSTextView, !field.hasMarkedText() else { return }
        if field.string != text { field.string = text }
    }
}
