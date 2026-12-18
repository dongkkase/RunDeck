import XCTest
@testable import RunDeckCore

final class OrganizationTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Storage(root: root).save(DeckData(commands: [], runs: []))
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: root)
    }

    @MainActor
    func testLegacyFavoritesAndManualOrderAcrossRelaunch() async throws {
        let group = DeckGroup(name: "테스트")
        var a = DeckCommand(name: "A", script: "true")
        var b = DeckCommand(name: "B", script: "true", pinned: true)
        var c = DeckCommand(name: "C", script: "true")
        a.groupID = group.id
        b.groupID = group.id
        c.groupID = group.id
        try Storage(root: root).save(DeckData(commands: [a, b, c], runs: [], groups: [group]))
        var engine: DeckEngine? = try DeckEngine(root: root)
        XCTAssertEqual(engine!.sections(matching: "").first?.commands, [b, a, c])
        try engine!.moveCommand(b.id, to: .after(c.id))
        try engine!.moveCommand(c.id, to: .before(a.id))
        XCTAssertEqual(engine!.sections(matching: "").first?.commands, [c, a, b])
        engine = nil
        let next = try DeckEngine(root: root)
        XCTAssertEqual(next.sections(matching: "").first?.commands, [c, a, b])
        a.name = "이름 변경"
        try next.save(a)
        XCTAssertEqual(next.commands, [c, a, b])
        XCTAssertEqual(next.sections(matching: "", filter: .favorites).first?.commands, [b])
    }

    @MainActor
    func testEmptyGroupsAndCrossGroupInserts() async throws {
        let engine = try DeckEngine(root: root)
        let one = DeckGroup(name: "하나")
        var two = DeckGroup(name: "둘")
        two.collapsed = true
        try engine.saveGroup(one, members: [])
        try engine.saveGroup(two, members: [])
        XCTAssertEqual(engine.sections(matching: "").map { $0.commands.count }, [0, 0])
        let a = DeckCommand(name: "A", script: "true")
        let b = DeckCommand(name: "B", script: "true")
        let c = DeckCommand(name: "C", script: "true")
        for command in [a, b, c] { try engine.save(command, groupName: one.name) }
        try engine.moveCommand(a.id, to: .endOfGroup(two.id))
        try engine.moveCommand(b.id, to: .before(a.id))
        try engine.moveCommand(c.id, to: .after(b.id))
        let sections = engine.sections(matching: "")
        XCTAssertTrue(sections[0].commands.isEmpty)
        XCTAssertTrue(sections[1].collapsed)
        XCTAssertEqual(sections[1].commands.map(\.name), ["B", "C", "A"])
        try engine.moveCommand(a.id, to: .endOfGroup(nil))
        XCTAssertNil(engine.command(a.id)?.groupID)
        XCTAssertEqual(engine.sections(matching: "", filter: .ungrouped).first?.commands, [a])
        XCTAssertEqual(Set(engine.commands.map(\.id)), [a.id, b.id, c.id])
    }

    @MainActor
    func testReorderWithHiddenRowsAndInvalidTargets() async throws {
        let engine = try DeckEngine(root: root)
        let a = DeckCommand(name: "match A", script: "true")
        let b = DeckCommand(name: "other", script: "true")
        let c = DeckCommand(name: "match C", script: "true")
        let d = DeckCommand(name: "other D", script: "true")
        for command in [d, c, b, a] { try engine.save(command) }
        XCTAssertEqual(engine.sections(matching: "match").first?.commands, [a, c])
        try engine.moveCommand(a.id, to: .after(c.id))
        XCTAssertEqual(engine.commands, [b, c, a, d])
        try engine.moveCommand(a.id, to: .before(a.id))
        try engine.moveCommand(a.id, to: .after(UUID()))
        try engine.moveCommand(a.id, to: .endOfGroup(UUID()))
        try engine.moveCommand(UUID(), to: .before(d.id))
        XCTAssertEqual(engine.commands, [b, c, a, d])
        XCTAssertTrue(engine.runs.isEmpty)
    }

    @MainActor
    func testFavoriteViewKeepsOriginalGroups() async throws {
        let engine = try DeckEngine(root: root)
        let a = DeckCommand(name: "A", script: "true", pinned: true)
        let b = DeckCommand(name: "B", script: "true", pinned: true)
        try engine.save(a, groupName: "첫 번째")
        try engine.save(b, groupName: "두 번째")
        let previous = engine.command(a.id)?.groupID
        try engine.moveCommand(a.id, to: .before(b.id), favoritesOnly: true)
        XCTAssertEqual(engine.sections(matching: "", filter: .favorites).first?.commands.map(\.id), [a.id, b.id])
        XCTAssertEqual(engine.command(a.id)?.groupID, previous)
        XCTAssertNotEqual(engine.command(b.id)?.groupID, previous)
    }

    @MainActor
    func testMoveDuringExecutionKeepsSnapshotAndDoesNotRelaunch() async throws {
        let engine = try DeckEngine(root: root)
        let command = DeckCommand(name: "테스트", directory: root.path, script: "echo started; sleep 0.25")
        try engine.save(command, groupName: "원래 그룹")
        let saved = try XCTUnwrap(engine.command(command.id))
        let group = DeckGroup(name: "새 그룹")
        try engine.saveGroup(group, members: [])
        let id = try engine.start(saved)
        try engine.moveCommand(command.id, to: .endOfGroup(group.id))
        XCTAssertEqual(engine.command(command.id)?.groupID, group.id)
        XCTAssertEqual(engine.run(id)?.groupName, "원래 그룹")
        XCTAssertEqual(try engine.start(XCTUnwrap(engine.command(saved.id))), id)
        for _ in 0..<150 {
            if engine.active.isEmpty { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertEqual(engine.run(id)?.command, saved)
        XCTAssertEqual(engine.run(id)?.status, .succeeded)
        XCTAssertEqual(engine.runs.count, 1)
    }

    @MainActor
    func testRecentDirectoriesLimitDeduplicationAndPersistence() async throws {
        var engine: DeckEngine? = try DeckEngine(root: root)
        var folders: [String] = []
        for index in 1...12 {
            let folder = root.appendingPathComponent("프로젝트 \(index)/src", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            folders.append(folder.path)
            try engine!.save(DeckCommand(name: "\(index)", directory: folder.path, script: "true"))
        }
        XCTAssertEqual(engine!.recentDirectories, Array(folders.reversed().prefix(10)))
        let usedAgain = DeckCommand(name: "중복", directory: folders[5] + "/", script: "true")
        try engine!.save(usedAgain)
        let expected = engine!.recentDirectories
        XCTAssertEqual(expected.first, folders[5])
        XCTAssertEqual(Set(expected).count, 10)
        var other = try XCTUnwrap(engine!.commands.last)
        other.pinned = true
        try engine!.save(other, rememberDirectory: false)
        try engine!.moveCommand(other.id, to: .after(usedAgain.id))
        engine = nil
        engine = try DeckEngine(root: root)
        XCTAssertEqual(engine!.recentDirectories, expected)
        try engine!.clearRecentDirectories()
        engine = nil
        let cleared = try DeckEngine(root: root)
        XCTAssertTrue(cleared.recentDirectories.isEmpty)
        XCTAssertEqual(cleared.commands.count, 13)
        XCTAssertTrue(FileManager.default.fileExists(atPath: folders[5]))
    }

    @MainActor
    func testExistingDirectoriesAreAvailableAfterUpgrade() async throws {
        let folder = root.path
        let saved = DeckCommand(name: "기존", directory: folder, script: "true")
        try Storage(root: root).save(DeckData(commands: [saved, DeckCommand()], runs: []))
        let engine = try DeckEngine(root: root)
        XCTAssertEqual(engine.recentDirectories, [folder])
        try engine.save(DeckCommand(name: "홈", directory: "~", script: "true"))
        try engine.save(DeckCommand(name: "홈", directory: NSHomeDirectory(), script: "true"))
        XCTAssertEqual(engine.recentDirectories, ["~", folder])
    }
}
