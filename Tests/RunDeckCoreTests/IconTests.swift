import XCTest
import AppKit
import ImageIO
@testable import RunDeckCore

final class IconTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: root)
    }

    @MainActor
    func testIconCatalogAndSearch() {
        let icons = IconSection.all.flatMap(\.icons)
        XCTAssertEqual(icons, CommandIcon.allCases)
        XCTAssertEqual(icons.count, 240)
        XCTAssertEqual(Set(icons.map(\.symbol)).count, icons.count)
        XCTAssertEqual(icons.filter(\.isOriginal).count, 48)
        XCTAssertTrue(IconSection.all.allSatisfy { $0.icons.count == 24 })
        for icon in icons {
            XCTAssertNotNil(NSImage(systemSymbolName: icon.symbol, accessibilityDescription: nil), icon.symbol)
            XCTAssertEqual(IconSection.matching(icon.name).first?.icons.first, icon, icon.name)
        }
        XCTAssertEqual(IconSection.matching("  AdB ").first?.icons.first, .android)
        XCTAssertEqual(IconSection.matching("android").first?.icons.first, .android)
        XCTAssertEqual(IconSection.matching("미리보기").first?.icons.first, .preview)
        XCTAssertEqual(IconSection.matching("git 병합").first?.icons, [.merge])
        XCTAssertTrue(IconSection.matching("기기", in: .accounts).isEmpty)
        XCTAssertTrue(IconSection.matching("구독", in: .accounts).flatMap(\.icons).contains(.premium))
        XCTAssertEqual(IconSection.matching(" ", in: .network).first?.icons.count, 24)
    }

    func testNewIconsPreserveOriginalKeys() throws {
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        for icon in CommandIcon.allCases {
            var command = DeckCommand(name: "sample", script: "true", icon: icon)
            command.iconTint = .pink
            var group = DeckGroup(name: "test")
            group.icon = icon
            group.iconTint = .gold
            let commandData = try encoder.encode(command)
            let groupData = try encoder.encode(group)
            XCTAssertEqual(try decoder.decode(DeckCommand.self, from: commandData), command)
            XCTAssertEqual(try decoder.decode(DeckGroup.self, from: groupData), group)
            let commandJSON = try XCTUnwrap(JSONSerialization.jsonObject(with: commandData) as? [String: Any])
            let groupJSON = try XCTUnwrap(JSONSerialization.jsonObject(with: groupData) as? [String: Any])
            XCTAssertEqual(commandJSON["icon"] as? String, icon.isOriginal ? icon.rawValue : "terminal")
            XCTAssertEqual(groupJSON["icon"] as? String, icon.isOriginal ? icon.rawValue : "folder")
            XCTAssertEqual(groupJSON["iconVariant"] as? String, icon.isOriginal ? nil : icon.rawValue)
            command.icon = .build
            group.icon = nil
            XCTAssertNil(group.icon)
            XCTAssertEqual(command.icon, .build)
        }
    }

    @MainActor
    func testMacApplicationIcon() throws {
        let url = try XCTUnwrap(NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.finder"))
        let icon = try ImportedIcon(applicationAt: url)
        let bitmap = try XCTUnwrap(NSBitmapImageRep(data: icon.png))
        XCTAssertGreaterThanOrEqual(bitmap.pixelsWide, 32)
        XCTAssertLessThanOrEqual(bitmap.pixelsWide, 128)
        XCTAssertTrue(bitmap.hasAlpha)
        XCTAssertThrowsError(try ImportedIcon(applicationAt: root))
    }

    private func png(width: Int = 32, height: Int = 32) throws -> Data {
        let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width,
                                                   pixelsHigh: height, bitsPerSample: 8,
                                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        let context = try XCTUnwrap(NSGraphicsContext(bitmapImageRep: bitmap)?.cgContext)
        context.clear(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(NSColor.systemBlue.cgColor)
        context.fill(CGRect(x: 4, y: 4, width: width - 8, height: height - 8))
        return try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
    }

    private func bytes(_ value: Int, littleEndian: Bool = false) -> Data {
        var number = littleEndian ? UInt32(value).littleEndian : UInt32(value).bigEndian
        return withUnsafeBytes(of: &number) { Data($0) }
    }

    func testPNGICOAndICNSImportWithTransparency() throws {
        let image = try png()
        var ico = Data([0, 0, 1, 0, 1, 0, 32, 32, 0, 0, 1, 0, 32, 0])
        ico.append(bytes(image.count, littleEndian: true))
        ico.append(bytes(22, littleEndian: true))
        ico.append(image)
        var icns = Data("icns".utf8)
        icns.append(bytes(image.count + 16))
        icns.append(Data("icp5".utf8))
        icns.append(bytes(image.count + 8))
        icns.append(image)

        for (ext, blob) in [("png", image), ("ico", ico), ("icns", icns)] {
            let file = root.appendingPathComponent("내 아이콘.\(ext)")
            try blob.write(to: file)
            let icon = try ImportedIcon(from: file)
            let decoded = try XCTUnwrap(NSBitmapImageRep(data: icon.png))
            XCTAssertEqual(decoded.pixelsWide, 32, ext)
            XCTAssertTrue(decoded.hasAlpha, ext)
            XCTAssertEqual(decoded.colorAt(x: 0, y: 0)?.alphaComponent, 0, ext)
            XCTAssertEqual(decoded.colorAt(x: 16, y: 16)?.alphaComponent, 1, ext)
        }
    }

    func testMultipleSizesUseLargestRepresentation() throws {
        let small = try png()
        let large = try png(width: 256, height: 256)
        var ico = Data([0, 0, 1, 0, 2, 0])
        var icns = Data("icns".utf8)
        icns.append(bytes(small.count + large.count + 24))
        let entries: [(String, UInt8, Data)] = [("icp5", 32, small), ("ic08", 0, large)]
        var offset = 6 + entries.count * 16
        for (tag, width, image) in entries {
            ico.append(contentsOf: [width, width, 0, 0, 1, 0, 32, 0])
            ico.append(bytes(image.count, littleEndian: true))
            ico.append(bytes(offset, littleEndian: true))
            offset += image.count
            icns.append(Data(tag.utf8))
            icns.append(bytes(image.count + 8))
            icns.append(image)
        }
        ico.append(small)
        ico.append(large)
        for (ext, blob) in [("ico", ico), ("icns", icns)] {
            let file = root.appendingPathComponent("여러 크기.\(ext)")
            try blob.write(to: file)
            let decoded = try XCTUnwrap(NSBitmapImageRep(data: ImportedIcon(from: file).png))
            XCTAssertEqual(decoded.pixelsWide, 128, ext)
            XCTAssertEqual(decoded.pixelsHigh, 128, ext)
        }
    }

    func testDownsampleAndInvalidImages() throws {
        let file = root.appendingPathComponent("large.png")
        try png(width: 1024, height: 512).write(to: file)
        let icon = try ImportedIcon(from: file)
        let decoded = try XCTUnwrap(NSBitmapImageRep(data: icon.png))
        XCTAssertEqual(decoded.pixelsWide, 128)
        XCTAssertEqual(decoded.pixelsHigh, 64)
        try Data("broken".utf8).write(to: file)
        XCTAssertThrowsError(try ImportedIcon(from: file))
    }

    @MainActor
    func testSharedIconStaysUntilLastReferenceRemoved() async throws {
        let file = root.appendingPathComponent("original.png")
        try png().write(to: file)
        let icon = try ImportedIcon(from: file)
        var engine: DeckEngine? = try DeckEngine(root: root)
        var command = DeckCommand(name: "스크립트", directory: root.path, script: "true")
        command.customIconID = icon.id
        try engine!.save(command, importing: icon)
        let url = engine!.iconURL(icon.id)
        let run = try engine!.start(command)
        for _ in 0..<150 where !engine!.active.isEmpty {
            try await Task.sleep(for: .milliseconds(20))
        }
        var duplicate = command
        duplicate.id = UUID()
        try engine!.save(duplicate)
        var group = DeckGroup(name: "내 그룹")
        group.customIconID = icon.id
        try engine!.saveGroup(group, members: [duplicate.id], importing: icon)
        try FileManager.default.removeItem(at: file)
        engine = nil

        let reopened = try DeckEngine(root: root)
        XCTAssertEqual(reopened.group(group.id)?.customIconID, icon.id)
        XCTAssertEqual(reopened.command(command.id)?.customIconID, icon.id)
        XCTAssertEqual(try Data(contentsOf: url), icon.png)
        command.customIconID = nil
        command.icon = .library
        try reopened.save(command)
        try reopened.deleteCommand(duplicate.id)
        try reopened.deleteGroup(group.id)
        XCTAssertEqual(reopened.run(run)?.command.customIconID, icon.id)
        XCTAssertEqual(try Data(contentsOf: url), icon.png)
        try reopened.deleteHistory([run])
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        XCTAssertEqual(reopened.command(command.id)?.icon, .library)
    }
}
