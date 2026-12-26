import XCTest
@testable import RunDeckCore

final class TerminalTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("RunDeck PTY \(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: root)
    }

    @MainActor
    private func wait(_ engine: DeckEngine, _ id: UUID, until predicate: () -> Bool) async throws {
        for _ in 0..<300 {
            if predicate() { return }
            try await Task.sleep(for: .milliseconds(20))
        }
        let output = (try? LogReader.read(engine.logURL(id))?.text) ?? ""
        engine.stop(id)
        XCTFail("Timed out. Output \(output.suffix(500)), state \(String(describing: engine.inputRequests[id]))")
        throw CocoaError(.userCancelled)
    }

    func testAutomaticModeAndExplicitOverrides() throws {
        var command = DeckCommand(script: "/opt/sample/install.command ios free")
        XCTAssertTrue(command.usesTerminal)
        command.script = "bash './실기기 빌드.command' ios premium"
        XCTAssertTrue(command.usesTerminal)
        command.terminalInput = false
        XCTAssertFalse(command.usesTerminal)
        command.script = "swift test"
        command.terminalInput = nil
        XCTAssertFalse(command.usesTerminal)
        command.terminalInput = true
        XCTAssertTrue(try JSONDecoder().decode(DeckCommand.self, from: JSONEncoder().encode(command)).usesTerminal)
    }

    func testSplitUnicodeAndCursorControls() throws {
        let stream = TerminalDecoder()
        let bytes = Data("before\n\u{1b}[?1049h\u{1b}[?1h\u{1b}[2J\u{1b}[4;1H\u{1b}[0;1;7m> 아이폰\u{1b}[m\u{1b}[5;3H다음".utf8)
        let transcript = bytes.reduce(into: Data()) { $0.append(stream.consume(Data([$1]))) }
        XCTAssertEqual(String(decoding: transcript, as: UTF8.self), "before\n")
        let frame = try XCTUnwrap(stream.screen)
        XCTAssertEqual(frame.lines[3].text, "> 아이폰")
        XCTAssertEqual(frame.lines[4].text, "  다음")
        XCTAssertEqual(frame.selectedIndex, 3)
        XCTAssertTrue(stream.applicationKeys)
        _ = stream.consume(Data("\u{1b}[4;3H\u{1b}[K\u{1b}[5;1H\u{1b}[7m> 변경\u{1b}[m".utf8))
        XCTAssertEqual(stream.screen?.lines[3].text, ">")
        XCTAssertEqual(stream.screen?.lines[4].text, "> 변경")
        XCTAssertEqual(stream.consume(Data("\u{1b}[?1049lafter\n".utf8)), Data("after\n".utf8))
        XCTAssertNil(stream.screen)
    }

    func testPromptRecognition() {
        XCTAssertEqual(TerminalSession.detectPrompt("기기를 입력하세요: ", mode: 0), .line(secure: false))
        XCTAssertEqual(TerminalSession.detectPrompt("Continue? [y/N] ", mode: 0), .line(secure: false))
        XCTAssertEqual(TerminalSession.detectPrompt("Password: ", mode: 2), .line(secure: true))
        XCTAssertEqual(TerminalSession.detectPrompt("Choose:", mode: 3), .keys)
        XCTAssertNil(TerminalSession.detectPrompt("Compiling 42%\r", mode: 0))
        XCTAssertNil(TerminalSession.detectPrompt("Warning:\n", mode: 0))
    }

    func testExitPromptMatchesOnlyTheLastNonblankLine() {
        XCTAssertTrue(TerminalSession.isExitPrompt("완료\n  Enter 키를 누르면 종료합니다. \n"))
        XCTAssertTrue(TerminalSession.isExitPrompt("Enter키를 누르면 종료합니다…"))
        XCTAssertFalse(TerminalSession.isExitPrompt("예시: Enter 키를 누르면 종료합니다"))
        XCTAssertFalse(TerminalSession.isExitPrompt("Enter 키를 누르면 종료합니다. 계속할까요?"))
        XCTAssertFalse(TerminalSession.isExitPrompt("Enter 키를 누르면 계속합니다"))
        XCTAssertFalse(TerminalSession.isExitPrompt("Enter 키를 누르면 종료합니다\nPassword: "))
    }

    @MainActor
    func testExitPromptAutomaticallySendsEnterAndPreservesExitCode() async throws {
        let engine = try DeckEngine(root: root)
        engine.onInputChange = { _, _ in XCTFail("Exit prompt should not request input") }
        let script = """
            printf 'Enter 키를 누르면 종료합니다'
            read -r answer && test -z "$answer" || exit 1
            printf 'done\\n'
            exit 17
            """
        let id = try engine.start(DeckCommand(name: "exit", directory: root.path, script: script, shell: .bash))
        try await wait(engine, id) { engine.active.isEmpty }
        XCTAssertEqual(engine.run(id)?.exitCode, 17)
        XCTAssertEqual(engine.run(id)?.status, .failed)
        XCTAssertTrue(try XCTUnwrap(LogReader.read(engine.logURL(id))).text.hasSuffix("done\n"))
    }

    @MainActor
    func testExitPromptDoesNotAnswerNextQuestion() async throws {
        let engine = try DeckEngine(root: root)
        let script = """
            printf '\\033[32mEnter 키를 누르면 종료합니다...\\033[0m\\n'
            read -r
            printf 'Enter 키를 누르면 종료합니다.\\nContinue? [y/N] '
            read -r answer && test "$answer" = y
            """
        let id = try engine.start(DeckCommand(name: "next", directory: root.path, script: script, shell: .bash))
        try await wait(engine, id) { engine.inputRequests[id] == .line(secure: false) }
        try engine.sendLine("y", to: id)
        try await wait(engine, id) { engine.active.isEmpty }
        XCTAssertEqual(engine.run(id)?.status, .succeeded)
    }

    func testNumberedOptionsSkipUnavailableRows() throws {
        let decoder = TerminalDecoder()
        _ = decoder.consume(Data("\u{1b}[?1049h\u{1b}[1;7m> 1. One\u{1b}[0;2m\r\n  2. Offline\u{1b}[m\r\n  3. Three".utf8))
        let screen = try XCTUnwrap(decoder.screen)
        XCTAssertEqual(screen.numberedOptions, [0, 2])
        XCTAssertNil(screen.steps(to: 1))
        XCTAssertEqual(screen.steps(to: 2), 1)
    }

    @MainActor
    func testMaskedReadAndSecondQuestion() async throws {
        let engine = try DeckEngine(root: root)
        let prompt = """
            printf 'Token: '; read -r secret
            printf '\\nNext: '; read -r answer
            printf 'length=%d answer=%s\\n' "${#secret}" "$answer"
            """
        let id = try engine.start(DeckCommand(name: "prompt", directory: root.path, script: prompt, shell: .bash))
        try await wait(engine, id) { engine.inputRequests[id] == .line(secure: true) }
        try engine.sendLine("hidden-check", to: id)
        try await wait(engine, id) { engine.inputRequests[id] == .line(secure: false) }
        try engine.sendLine("continue", to: id)
        try await wait(engine, id) { engine.active.isEmpty }
        let raw = try String(contentsOf: engine.logURL(id), encoding: .utf8)
        XCTAssertFalse(raw.contains("hidden-check"))
        XCTAssertTrue(raw.contains("length=12 answer=continue"))
        XCTAssertTrue(engine.waiting.isEmpty)
    }

    @MainActor
    func testInteractiveHeavyOutputAndExitCode() async throws {
        let engine = try DeckEngine(root: root)
        var command = DeckCommand(name: "long", directory: root.path,
                                  script: "python3 -c 'print(\"z\" * 2000000)'; echo final-diagnostic >&2; exit 17")
        command.terminalInput = true
        let id = try engine.start(command)
        try await wait(engine, id) { engine.active.isEmpty }
        XCTAssertEqual(engine.run(id)?.exitCode, 17)
        let text = try XCTUnwrap(LogReader.read(engine.logURL(id)))
        XCTAssertGreaterThan(text.size, 2_000_000)
        XCTAssertTrue(text.text.hasSuffix("final-diagnostic\n"))
        XCTAssertTrue(engine.waiting.isEmpty)
    }

    @MainActor
    func testCursesMenuAndSelection() async throws {
        let script = root.appendingPathComponent("select.command")
        try """
        #!/bin/bash
        set -eu
        test -t 0 && test -t 1 && test -t 2 || exit 21
        python3 -c '
        import curses,sys
        def choose(screen):
            items = ["아이폰", "아이패드", "시뮬레이터"]
            i = 0
            while True:
                screen.erase()
                screen.addstr(0,0,"설치할 기기 선택")
                for j,item in enumerate(items):
                    screen.addstr(j+3,0,("> " if i == j else "  ")+item,curses.A_REVERSE|curses.A_BOLD if i == j else 0)
                screen.refresh()
                key=screen.get_wch()
                if key==curses.KEY_DOWN: i=(i+1)%len(items)
                if key==curses.KEY_UP: i=(i-1)%len(items)
                if key in ("\\r","\\n"): return items[i]
                if key in ("q","\\x1b"): sys.exit(130)
        print("시작")
        print("선택", curses.wrapper(choose))
        print("마지막 오류",file=sys.stderr)'
        """.write(to: script, atomically: true, encoding: .utf8)
        let engine = try DeckEngine(root: root)
        var changes: [Bool] = []
        engine.onInputChange = { _, state in changes.append(state != nil) }
        let command = DeckCommand(name: "선택", directory: root.path, script: "bash ./select.command ios premium", shell: .bash)
        let id = try engine.start(command)
        func highlighted() -> String? {
            if case .menu(let screen) = engine.inputRequests[id], let index = screen.selectedIndex {
                return screen.lines[index].text
            }
            return nil
        }
        try await wait(engine, id) { highlighted() == "> 아이폰" }
        XCTAssertEqual(engine.waiting.map(\.id), [id])
        engine.sendKey(.down, to: id)
        try await wait(engine, id) { highlighted() == "> 아이패드" }
        engine.sendKey(.up, to: id)
        try await wait(engine, id) { highlighted() == "> 아이폰" }
        engine.sendKey(.enter, to: id)
        try await wait(engine, id) { engine.active.isEmpty }
        XCTAssertTrue(engine.waiting.isEmpty)
        XCTAssertEqual(changes, [true, false])
        XCTAssertEqual(engine.run(id)?.exitCode, 0)
        let output = try XCTUnwrap(LogReader.read(engine.logURL(id))).text
        XCTAssertTrue(output.contains("선택 아이폰"), output)
        XCTAssertTrue(output.contains("마지막 오류"))
        XCTAssertFalse(output.contains("1049"))
        XCTAssertFalse(output.contains("시뮬레이터"))
    }

    @MainActor
    func testConcurrentPromptsAndStop() async throws {
        let engine = try DeckEngine(root: root)
        let prompt = "printf '이름: '; read -r name; printf '받음 %s\\n' \"$name\""
        let a = try engine.start(DeckCommand(name: "one", directory: root.path, script: prompt, shell: .bash))
        let b = try engine.start(DeckCommand(name: "two", directory: root.path, script: prompt, shell: .zsh))
        try await wait(engine, a) { engine.waiting.count == 2 }
        XCTAssertEqual(engine.inputRequests[a], .line(secure: false))
        XCTAssertThrowsError(try engine.sendLine("one\ntwo", to: a))
        try engine.sendLine("확인 $test", to: a)
        try await wait(engine, a) { engine.run(a)?.status == .succeeded }
        XCTAssertEqual(engine.waiting.map(\.id), [b])
        engine.stop(b)
        try await wait(engine, b) { engine.active.isEmpty }
        XCTAssertTrue(engine.waiting.isEmpty)
        XCTAssertEqual(engine.run(b)?.status, .stopped)
        let output = try XCTUnwrap(LogReader.read(engine.logURL(a))).text
        XCTAssertTrue(output.contains("받음 확인 $test"), output)
        XCTAssertFalse(try XCTUnwrap(LogReader.read(engine.logURL(b))).text.contains("확인"))
        XCTAssertThrowsError(try engine.sendLine("stale", to: b))
    }
}
