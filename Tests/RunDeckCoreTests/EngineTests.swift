import XCTest
@testable import RunDeckCore

final class EngineTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("RunDeck 한글 ' \(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: root)
    }

    @MainActor
    private func finished(_ engine: DeckEngine, _ id: UUID) async throws -> RunRecord {
        for _ in 0..<400 {
            if let run = engine.run(id), run.status != .running { return run }
            try await Task.sleep(nanoseconds: 25_000_000)
        }
        engine.stop(id)
        throw NSError(domain: "test timeout", code: 1)
    }

    @MainActor
    func testStreamFailureAndSnapshotSurviveRelaunch() async throws {
        let oldName = "빌드"
        var command = DeckCommand(name: oldName, directory: root.path, script: """
            printf '첫 출력\\n'
            sleep 1
            printf '마지막 오류\\n' >&2
            exit 17
            """)
        var engine: DeckEngine? = try DeckEngine(root: root)
        try engine!.save(command)
        let id = try engine!.start(command)
        let url = engine!.logURL(id)
        for _ in 0..<200 {
            if try String(contentsOf: url, encoding: .utf8).contains("첫 출력") { break }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(engine!.run(id)?.status, .running)
        XCTAssertTrue(try String(contentsOf: url, encoding: .utf8).contains("첫 출력"))
        XCTAssertEqual(try engine!.start(command), id)
        let final = try await finished(engine!, id)
        XCTAssertEqual(final.exitCode, 17)
        XCTAssertEqual(final.status, .failed)
        XCTAssertEqual(engine!.unreadFailures.count, 1)
        command.name = "편집됨"
        try engine!.save(command)
        try engine!.deleteCommand(command.id)
        engine = nil

        let reopened = try DeckEngine(root: root)
        XCTAssertNil(reopened.command(command.id))
        XCTAssertEqual(reopened.runs.first?.command.name, oldName)
        XCTAssertEqual(reopened.unreadFailures.first?.id, id)
        XCTAssertTrue(try String(contentsOf: url, encoding: .utf8).contains("첫 출력\n마지막 오류\n"))
        reopened.markRead(id)
        XCTAssertTrue(reopened.unreadFailures.isEmpty)
        try reopened.deleteHistory([id])
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    @MainActor
    func testWorkingDirectoryAndConcurrentRuns() async throws {
        let engine = try DeckEngine(root: root)
        let command = DeckCommand(name: "test", directory: root.path, script: "pwd; printf 'done' > result", shell: .bash)
        let a = try engine.start(command)
        let b = try engine.start(DeckCommand(name: "2", directory: root.path, script: "echo 'other'; exit 0", shell: .zsh))
        XCTAssertNotEqual(a, b)
        let first = try await finished(engine, a)
        let second = try await finished(engine, b)
        XCTAssertEqual(first.status, .succeeded)
        XCTAssertEqual(second.status, .succeeded)
        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent("result"), encoding: .utf8), "done")
        XCTAssertTrue(try String(contentsOf: engine.logURL(b), encoding: .utf8).contains("other"))
        XCTAssertFalse(try String(contentsOf: engine.logURL(a), encoding: .utf8).contains("other"))
    }

    @MainActor
    func testStopIncludesChildAndPreservesLog() async throws {
        let engine = try DeckEngine(root: root)
        let command = DeckCommand(name: "stop", directory: root.path,
                                  script: "(sleep 1; touch unexpected) & echo ready; wait", shell: .zsh)
        let id = try engine.start(command)
        for _ in 0..<100 {
            if try String(contentsOf: engine.logURL(id), encoding: .utf8).contains("ready") { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertThrowsError(try engine.deleteCommand(command.id))
        try engine.deleteHistory([id])
        XCTAssertNotNil(engine.run(id))
        engine.stop(id)
        let final = try await finished(engine, id)
        XCTAssertEqual(final.status, .stopped)
        XCTAssertTrue(try String(contentsOf: engine.logURL(id), encoding: .utf8).contains("ready"))
        try await Task.sleep(nanoseconds: 1_100_000_000)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("unexpected").path))
    }

    @MainActor
    func testLaunchFailureAndRetention() async throws {
        let engine = try DeckEngine(root: root, historyLimit: 1)
        let command = DeckCommand(name: "missing", directory: root.appendingPathComponent("missing").path,
                                  script: "echo never")
        let id = try engine.start(command)
        XCTAssertEqual(engine.run(id)?.status, .failed)
        XCTAssertTrue(try String(contentsOf: engine.logURL(id), encoding: .utf8).contains("missing"))
        engine.markRead(id)
        let retry = try engine.start(DeckCommand(name: "retry", script: "true"))
        _ = try await finished(engine, retry)
        XCTAssertEqual(engine.runs.map(\.id), [retry])
        XCTAssertFalse(FileManager.default.fileExists(atPath: engine.logURL(id).path))
    }

    @MainActor
    func testInterruptedRecoveryAndExclusiveAccess() async throws {
        var storage: Storage? = try Storage(root: root)
        let run = RunRecord(command: DeckCommand(name: "crashed", script: "true"))
        try storage!.save(DeckData(commands: [], runs: [run]))
        XCTAssertThrowsError(try DeckEngine(root: root))
        storage = nil
        let engine = try DeckEngine(root: root)
        XCTAssertEqual(engine.run(run.id)?.status, .interrupted)
        XCTAssertTrue(engine.commands.isEmpty)
        XCTAssertTrue(engine.active.isEmpty)
        XCTAssertEqual(engine.unreadFailures.count, 1)
    }

    func testLogTailAndControlSequences() throws {
        let url = root.appendingPathComponent("file.log")
        try Data("안녕하세요\n\u{1b}[32m성공\u{1b}[0m\r\n0%\r90%\r100%\n".utf8).write(to: url)
        let log = try XCTUnwrap(LogReader.read(url))
        XCTAssertEqual(log.text, "안녕하세요\n성공\n100%\n")
        XCTAssertNil(try LogReader.read(url, unchangedSize: log.size))
        let tail = try XCTUnwrap(LogReader.read(url, limit: Int(log.size) - 1))
        XCTAssertTrue(tail.truncated)
        XCTAssertTrue(tail.text.hasPrefix("녕하세요"))
    }

    func testValidationAndSearch() {
        var command = DeckCommand(name: "Python 테스트", directory: root.path, script: "python3 main.py")
        XCTAssertNil(command.validationError)
        XCTAssertTrue(command.matches("py 테스트 MAIN 한글"))
        XCTAssertFalse(command.matches("build"))
        command.script = "\n "
        XCTAssertNotNil(command.validationError)
        command.script = "echo ok\0 fail"
        XCTAssertNotNil(command.validationError)
    }

    @MainActor
    func testLargePythonOutputAndExitCode() async throws {
        let engine = try DeckEngine(root: root)
        let script = """
            python3 -c 'import sys; print("first"); print("0123456789" * 150000); print("오류", file=sys.stderr); sys.exit(43)'
            """
        let id = try engine.start(DeckCommand(name: "Python", directory: root.path, script: script))
        let result = try await finished(engine, id)
        XCTAssertEqual(result.exitCode, 43)
        let log = engine.logURL(id)
        let snapshot = try XCTUnwrap(LogReader.read(log))
        XCTAssertTrue(snapshot.truncated)
        XCTAssertGreaterThan(snapshot.size, 1_500_000)
        XCTAssertLessThanOrEqual(snapshot.text.utf8.count, LogReader.limit)
        XCTAssertTrue(snapshot.text.hasSuffix("오류\n"))
        let data = try Data(contentsOf: log)
        XCTAssertTrue(String(decoding: data.prefix(1024), as: UTF8.self).contains("first"))
        let permissions = try FileManager.default.attributesOfItem(atPath: log.path)[.posixPermissions] as? NSNumber
        XCTAssertEqual(permissions?.intValue, 0o600)
    }

    @MainActor
    func testUnreadFailurePersistsAfterSuccessfulRetry() async throws {
        var engine: DeckEngine? = try DeckEngine(root: root, historyLimit: 1)
        var command = DeckCommand(name: "Retry", directory: root.path, script: "echo failure; exit 1")
        try engine!.save(command)
        let failed = try engine!.start(command)
        _ = try await finished(engine!, failed)
        command.script = "echo success"
        try engine!.save(command)
        let success = try engine!.start(command)
        _ = try await finished(engine!, success)
        engine = nil
        let reopened = try DeckEngine(root: root, historyLimit: 1)
        XCTAssertEqual(reopened.unreadFailures.map(\.id), [failed])
        XCTAssertEqual(reopened.latest(for: command.id)?.status, .succeeded)
        XCTAssertEqual(reopened.run(failed)?.command.script, "echo failure; exit 1")
        XCTAssertTrue(try String(contentsOf: reopened.logURL(failed), encoding: .utf8).contains("failure"))
        reopened.markRead(failed)
        let last = try reopened.start(command)
        _ = try await finished(reopened, last)
        XCTAssertEqual(reopened.runs.map(\.id), [last])
    }

    @MainActor
    func testForcedStopWhenCommandIgnoresTerm() async throws {
        let engine = try DeckEngine(root: root)
        let command = DeckCommand(name: "stop test", directory: root.path,
                                  script: "trap '' TERM; echo ready; sleep 15", shell: .bash)
        let id = try engine.start(command)
        for _ in 0..<100 {
            if try String(contentsOf: engine.logURL(id), encoding: .utf8).contains("ready") { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        engine.stop(id)
        let result = try await finished(engine, id)
        XCTAssertEqual(result.status, .stopped)
        XCTAssertEqual(result.signal, SIGKILL)
        XCTAssertTrue(engine.stopping.isEmpty)
    }

    @MainActor
    func testBrokenMetadataIsNeverReplaced() async throws {
        let file = root.appendingPathComponent("Deck.json")
        let content = Data("{".utf8)
        try content.write(to: file)
        XCTAssertThrowsError(try DeckEngine(root: root))
        XCTAssertEqual(try Data(contentsOf: file), content)
    }

    @MainActor
    func testImportQuotesFilenameAndUsesItsParent() async throws {
        let script = root.appendingPathComponent("-it's $(touch unexpected) 한글.py")
        try Data("print('file OK')".utf8).write(to: script)
        let command = try XCTUnwrap(DeckCommand.forFile(script))
        XCTAssertEqual(command.path, root.path)
        XCTAssertEqual(command.icon, .python)
        let engine = try DeckEngine(root: root)
        let id = try engine.start(command)
        let result = try await finished(engine, id)
        XCTAssertEqual(result.exitCode, 0)
        XCTAssertTrue(try String(contentsOf: engine.logURL(id), encoding: .utf8).contains("file OK"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("unexpected").path))
        XCTAssertNil(DeckCommand.forFile(root.appendingPathComponent("notes.txt")))
    }

    @MainActor
    func testBuildThenLaunchTestExecutable() async throws {
        let source = """
            #include <stdio.h>
            int main(void) {
                puts("Test executable started");
                fputs("Test diagnostic", stderr);
                return 7;
            }
            """
        try source.write(to: root.appendingPathComponent("test.c"), atomically: true, encoding: .utf8)
        let command = DeckCommand(name: "빌드 후 테스트", directory: root.path,
                                  script: "/usr/bin/cc test.c -o TestApp && ./TestApp", shell: .zsh)
        let engine = try DeckEngine(root: root)
        let id = try engine.start(command)
        let record = try await finished(engine, id)
        XCTAssertEqual(record.exitCode, 7)
        XCTAssertEqual(record.status, .failed)
        let output = try String(contentsOf: engine.logURL(id), encoding: .utf8)
        XCTAssertTrue(output.contains("Test executable started"))
        XCTAssertTrue(output.contains("Test diagnostic"))
    }
}
