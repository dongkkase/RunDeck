import SwiftUI
import RunDeckCore

struct CommandEditor: View {
    @EnvironmentObject private var ui: Launcher
    @EnvironmentObject private var engine: DeckEngine
    @FocusState private var nameFocused: Bool

    private static let templates: [DeckCommand] = [
        DeckCommand(name: localized("Build Swift Package"), script: "swift build -c release", icon: .build),
        DeckCommand(name: localized("Run Swift Tests"), script: "swift test", icon: .tests),
        DeckCommand(name: localized("Start Dev Server"), script: "npm run dev", icon: .server),
        DeckCommand(name: localized("Build and Open Test App"), script: "npm run build && open \"dist/MyApp.app\"", icon: .app),
        DeckCommand(name: localized("Build for Device"),
                    script: AppLanguage.current == .korean ? "bash \"./실기기 빌드.command\"" : "bash \"./build-device.command\"",
                    icon: .phone, confirm: true),
        DeckCommand(name: localized("Install Android Debug App"), script: "./gradlew installDebug", icon: .android, confirm: true),
        DeckCommand(name: localized("Run Python Script"), script: "python3 main.py", icon: .python)
    ]

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Glyph("arrow.left", localized("Back (Esc)"), filled: true) { ui.back() }
                Text(ui.isNew ? localized("New Command") : localized("Edit Command")).font(.system(size: 16, weight: .semibold))
                Spacer()
                Button(action: chooseFile) {
                    Label(localized("From File"), systemImage: "doc.badge.plus")
                        .padding(.horizontal, 7).frame(height: 28)
                }
                .buttonStyle(SoftButton())
                .foregroundStyle(Theme.label)
                .help(localized("Create a command from a Python file, shell script, executable or app"))
                Menu {
                    ForEach(Self.templates) { template in
                        Button { propose(template) } label: {
                            Label(template.name, systemImage: template.icon.symbol)
                        }
                    }
                } label: {
                    Label(localized("Examples"), systemImage: "square.stack.3d.up")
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
                        fieldTitle(localized("Name"))
                        HStack(spacing: 8) {
                            IconChooser()
                            TextField(localized("e.g. iOS test build"), text: $ui.draft.name)
                                .textFieldStyle(.plain).focused($nameFocused)
                                .accessibilityLabel(localized("Command name"))
                        }
                        .padding(.horizontal, 9).frame(height: 40)
                        .background(inputBackground)
                    }
                    VStack(alignment: .leading, spacing: 7) {
                        fieldTitle(localized("Group"))
                        HStack(spacing: 4) {
                            TextField(localized("Enter a group"), text: $ui.draftGroupName)
                                .textFieldStyle(.plain)
                                .accessibilityLabel(localized("Group name"))
                            Menu {
                                Button(localized("No Group")) { ui.draftGroupName = "" }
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
                            .help(localized("Choose a group or type a new name to create one."))
                        }
                        .padding(.leading, 10).padding(.trailing, 5)
                        .frame(width: ui.narrow ? 130 : 165, height: 40)
                        .background(inputBackground)
                    }
                    VStack(alignment: .leading, spacing: 7) {
                        fieldTitle(localized("Shell"))
                        Picker(localized("Shell"), selection: $ui.draft.shell) {
                            ForEach(Shell.allCases, id: \.self) { shell in
                                Text(shell.displayName).tag(shell)
                            }
                        }
                        .labelsHidden()
                        .frame(width: ui.narrow ? 115 : 135, height: 40)
                        .help(localized("Commands run in a login shell. Choose zsh (.zshrc) for aliases or nvm."))
                    }
                }
                VStack(alignment: .leading, spacing: 7) {
                    fieldTitle(localized("Working Directory"))
                    HStack(spacing: 9) {
                        Image(systemName: "folder").foregroundStyle(Theme.dim)
                        TextField("~/Projects/MyApp", text: $ui.draft.directory)
                            .font(.system(size: 12.5, design: .monospaced))
                            .textFieldStyle(.plain)
                            .accessibilityLabel(localized("Working directory path"))
                        recentFolders
                        Button(action: chooseFolder) {
                            Text(localized("Choose…")).font(.system(size: 12))
                                .padding(.horizontal, 9).frame(height: 26)
                        }
                        .buttonStyle(SoftButton(filled: true))
                    }
                    .padding(.horizontal, 10).frame(height: 39)
                    .background(inputBackground)
                }
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        fieldTitle(localized("Command"))
                        Spacer()
                        Text(localized("Multiple lines supported")).font(.system(size: 11)).foregroundStyle(Theme.dim)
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
                    Toggle(localized("Favorite"), isOn: $ui.draft.pinned)
                    Toggle(localized("Confirm before running"), isOn: $ui.draft.confirm)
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
                ShortcutButton(title: localized("Save"), keys: "⌘↩", tint: Theme.accent) { ui.save() }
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
        let description = ui.draft.usesTerminal ? localized("Interactive") : localized("Log Only")
        return Menu {
            Picker(localized("Terminal Input"), selection: $ui.draft.terminalInput) {
                Text(localized("Detect Automatically")).tag(nil as Bool?)
                Text(localized("Always Interactive")).tag(true as Bool?)
                Text(localized("Log Only")).tag(false as Bool?)
            }
        } label: {
            Label(automatic ? localized("Auto · \(description)") : description, systemImage: "keyboard")
                .foregroundStyle(ui.draft.usesTerminal ? Theme.accent : Theme.label)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help(localized("Auto mode uses an interactive terminal for .command files, shell and Python scripts, and commands that read input."))
    }

    private var recentFolders: some View {
        Menu {
            if engine.recentDirectories.isEmpty {
                Text(localized("Save a command to see its folder here."))
            } else {
                ForEach(engine.recentDirectories, id: \.self) { path in
                    Button { ui.draft.directory = path } label: {
                        Label(path, systemImage: ui.draft.shortPath == path ? "checkmark" : "folder")
                    }
                }
                Divider()
                Button(localized("Clear Recent Folders")) { ui.attempt { try engine.clearRecentDirectories() } }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "clock.arrow.circlepath")
                Text(localized("Recent"))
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
        .help(localized("Last 10 working directories"))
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
        ui.prompt = Prompt(title: localized("Replace this command?"),
                           message: "\(useFolder ? command.shortPath : ui.draft.directory)\n\(command.script)",
                           button: localized("Apply"), destructive: false, perform: apply)
    }

    private func chooseFile() {
        guard let url = pick(folder: false) else { return }
        guard let command = DeckCommand.forFile(url) else {
            ui.editError = localized("Choose a Python file, shell script, executable or app.")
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
        picker.title = folder ? localized("Choose a Working Directory") : localized("Choose a File to Run")
        picker.prompt = localized("Select")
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
        field.setAccessibilityLabel(localized("Command"))
        field.string = text
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let field = scroll.documentView as? NSTextView, !field.hasMarkedText() else { return }
        if field.string != text { field.string = text }
    }
}
