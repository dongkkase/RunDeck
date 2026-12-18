import XCTest
@testable import RunDeckCore

final class GroupTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let storage = try Storage(root: root)
        try storage.save(DeckData(commands: [], runs: []))
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: root)
    }

    @MainActor
    func testLayoutPreferenceIsIndependentAndPersists() async throws {
        var engine: DeckEngine? = try DeckEngine(root: root)
        XCTAssertEqual(engine!.layout, .list)
        XCTAssertEqual(engine!.historyLayout, .list)
        try engine!.setLayout(.grid)
        engine = nil
        engine = try DeckEngine(root: root)
        XCTAssertEqual(engine!.layout, .grid)
        XCTAssertEqual(engine!.historyLayout, .list)
        try engine!.setLayout(.grid, history: true)
        try engine!.setLayout(.smallGrid)
        engine = nil
        let reopened = try DeckEngine(root: root)
        XCTAssertEqual(reopened.layout, .smallGrid)
        XCTAssertEqual(reopened.historyLayout, .grid)
    }

    @MainActor
    func testTwoProjectsCollapseSearchAndMove() async throws {
        var engine: DeckEngine? = try DeckEngine(root: root)
        for i in 1...8 {
            let command = DeckCommand(name: "작업 \(i)", script: "echo \(i)", pinned: i == 3)
            try engine!.save(command, groupName: i <= 2 ? "북매니저" : "리디북")
        }
        let groups = engine!.groups
        XCTAssertEqual(groups.map(\.name), ["북매니저", "리디북"])
        XCTAssertEqual(engine!.sections(matching: "").map { $0.commands.count }, [2, 6])
        try engine!.setCollapsed(true, groupID: groups[1].id)
        engine = nil

        let reopened = try DeckEngine(root: root)
        XCTAssertEqual(reopened.sections(matching: "").map(\.collapsed), [false, true])
        XCTAssertEqual(reopened.sections(matching: "리디북").map(\.collapsed), [false])
        XCTAssertEqual(reopened.sections(matching: "리디북 4").first?.commands.map(\.name), ["작업 4"])
        let filtered = reopened.sections(matching: "", filter: .group(groups[1].id))
        XCTAssertEqual(filtered.count, 1)
        XCTAssertFalse(filtered[0].collapsed)
        XCTAssertEqual(filtered[0].commands.first?.name, "작업 3")
        XCTAssertEqual(reopened.sections(matching: "", filter: .favorites).first?.commands.count, 1)

        try reopened.moveGroup(groups[1].id, by: -1)
        XCTAssertEqual(reopened.sections(matching: "").map(\.title), ["리디북", "북매니저"])
        try reopened.moveGroup(groups[1].id, by: 1)
        let selected = Set(reopened.commands.prefix(3).map(\.id))
        try reopened.saveGroup(groups[0], members: selected)
        XCTAssertEqual(reopened.sections(matching: "").map { $0.commands.count }, [3, 3, 2])
        XCTAssertEqual(reopened.sections(matching: "", filter: .ungrouped).first?.commands.count, 2)
        try reopened.deleteGroup(groups[0].id)
        XCTAssertEqual(reopened.commands.count, 8)
        XCTAssertEqual(reopened.sections(matching: "").map { $0.commands.count }, [3, 5])
    }

    @MainActor
    func testRenamePreservesHistoricalGroupAndPreventsDuplicates() async throws {
        let engine = try DeckEngine(root: root)
        let command = DeckCommand(name: "테스트", directory: root.path, script: "echo ok")
        try engine.save(command, groupName: "  BookManager  ")
        let saved = try XCTUnwrap(engine.command(command.id))
        let id = try engine.start(saved)
        for _ in 0..<100 {
            if engine.run(id)?.status != .running { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertEqual(engine.run(id)?.status, .succeeded)
        var group = try XCTUnwrap(engine.group(saved.groupID))
        XCTAssertEqual(group.name, "BookManager")
        XCTAssertThrowsError(try engine.saveGroup(DeckGroup(name: "bookmanager"), members: []))
        XCTAssertThrowsError(try engine.saveGroup(DeckGroup(name: "  "), members: []))
        group.name = "북매니저"
        try engine.saveGroup(group, members: [saved.id])
        XCTAssertEqual(engine.run(id)?.groupName, "BookManager")
        XCTAssertEqual(engine.group(saved.groupID)?.name, "북매니저")
        try engine.deleteGroup(group.id)
        XCTAssertNil(engine.command(saved.id)?.groupID)
        XCTAssertEqual(engine.run(id)?.groupName, "BookManager")
        XCTAssertTrue(FileManager.default.fileExists(atPath: engine.logURL(id).path))
    }

    @MainActor
    func testOldLibraryAndEmptyGroup() async throws {
        let legacy = DeckCommand(name: "기존 명령어", script: "true")
        try Storage(root: root).save(DeckData(commands: [legacy], runs: []))
        XCTAssertFalse(try String(contentsOf: root.appendingPathComponent("Deck.json"), encoding: .utf8).contains("group"))
        let engine = try DeckEngine(root: root)
        XCTAssertEqual(engine.commands, [legacy])
        XCTAssertTrue(engine.groups.isEmpty)
        let group = DeckGroup(name: "그룹")
        try engine.saveGroup(group, members: [])
        XCTAssertTrue(engine.sections(matching: "").first!.commands.isEmpty)
        try engine.save(legacy, groupName: group.name)
        XCTAssertEqual(engine.command(legacy.id)?.groupID, group.id)
    }
}
