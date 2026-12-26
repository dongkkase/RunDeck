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

    func testProjectIconDiscoveryPrioritizesAppAssetsAndSkipsDependencies() async throws {
        let fm = FileManager.default
        let folder = root.appendingPathComponent("테스트 프로젝트")
        func write(_ path: String, _ size: Int) throws {
            let url = folder.appendingPathComponent(path)
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try png(width: size, height: size).write(to: url)
        }
        try write("ios/App/Assets.xcassets/AppIcon.appiconset/phone.png", 32)
        try write("ios/App/Assets.xcassets/AppIcon.appiconset/store.png", 120)
        try write("android/app/src/main/res/mipmap-mdpi/ic_launcher.png", 26)
        try write("android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png", 100)
        try write("assets/logo.PNG", 64)
        try write("public/logo.png", 64)
        try write("브랜드.png", 96)
        for (i, path) in ["build", "node_modules/pkg", "ios/Pods", ".git", "dist", "vendor"].enumerated() {
            try write("\(path)/icon.png", 50 + i)
        }
        try write("docs/screenshot.png", 82)
        try Data("broken".utf8).write(to: folder.appendingPathComponent("AppIcon.png"))
        let outside = root.appendingPathComponent("outside")
        try fm.createDirectory(at: outside, withIntermediateDirectories: true)
        try png(width: 72, height: 72).write(to: outside.appendingPathComponent("icon.png"))
        try fm.createSymbolicLink(at: folder.appendingPathComponent("linked"), withDestinationURL: outside)
        try fm.createSymbolicLink(at: folder.appendingPathComponent("link.png"),
                                  withDestinationURL: outside.appendingPathComponent("icon.png"))

        let icons = await ProjectIcon.discover(in: folder)
        XCTAssertEqual(icons.count, 4, "\(icons.map(\.path))")
        XCTAssertEqual(Set(icons.prefix(2).map(\.path)), [
            "ios/App/Assets.xcassets/AppIcon.appiconset/store.png",
            "android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png"
        ])
        XCTAssertEqual(icons.filter { $0.path.lowercased().hasSuffix("logo.png") }.count, 1)
        XCTAssertEqual(icons.last?.path, "브랜드.png")
        let missing = await ProjectIcon.discover(in: root.appendingPathComponent("missing"))
        XCTAssertTrue(missing.isEmpty)
    }

    func testProjectIconSuggestionsAreBounded() async throws {
        for i in 0..<20 {
            try png(width: 40 + i, height: 40 + i).write(to: root.appendingPathComponent("logo\(i).png"))
        }
        let icons = await ProjectIcon.discover(in: root)
        XCTAssertEqual(icons.count, 12)
        XCTAssertEqual(Set(icons.map(\.path)).count, 12)
    }

    func testProjectIconReusesPendingAndSavedThumbnails() async throws {
        let file = root.appendingPathComponent("icon.png")
        try png().write(to: file)
        let icon = try ImportedIcon(from: file)
        let pending = await ProjectIcon.discover(in: root, pending: icon)
        XCTAssertEqual(pending.first?.id, icon.id)
        let saved = root.appendingPathComponent("saved.dat")
        try icon.png.write(to: saved)
        let images = await ProjectIcon.discover(in: root, existing: [icon.id: saved])
        XCTAssertEqual(images.first?.id, icon.id)
        try png(width: 90, height: 90).write(to: file)
        let changed = await ProjectIcon.discover(in: root, existing: [icon.id: saved])
        XCTAssertNotNil(changed.first)
        XCTAssertNotEqual(changed.first?.id, icon.id)
    }

    @MainActor
    func testFrequentIconsCountSavedCommandsAndGroupsSeparatelyFromBadges() throws {
        let engine = try DeckEngine(root: root)
        let file = root.appendingPathComponent("logo.png")
        try png().write(to: file)
        let image = try ImportedIcon(from: file)
        var first = DeckCommand(name: "Phone", script: "true", icon: .bug)
        first.customIconID = image.id
        first.subIcon = IconBadge(.apple)
        try engine.save(first, importing: image)
        var second = first
        second.id = UUID()
        second.subIcon = IconBadge(.android)
        try engine.save(second)
        var group = DeckGroup(name: "Apps")
        group.icon = .build
        group.subIcon = IconBadge(.apple, tint: .orange)
        try engine.saveGroup(group, members: [])
        let frequent = engine.frequentIcons()
        XCTAssertEqual(Array(frequent.prefix(2)), [.image(image.id), .symbol(.build)])
        XCTAssertFalse(frequent.contains(.symbol(.bug)))
        XCTAssertEqual(frequent.filter { $0 == .image(image.id) }.count, 1)
        XCTAssertEqual(engine.frequentIcons(badges: true), [.symbol(.apple), .symbol(.android)])
        try engine.deleteCommand(first.id)
        XCTAssertEqual(engine.frequentIcons().first, .symbol(.build))
        try engine.deleteCommand(second.id)
        XCTAssertFalse(engine.frequentIcons().contains(.image(image.id)))
    }

    @MainActor
    func testBadgePreservesMainImageAndRunSnapshotAcrossRelaunch() async throws {
        let file = root.appendingPathComponent("icon.png")
        try png().write(to: file)
        let image = try ImportedIcon(from: file)
        var command = DeckCommand(name: "App", directory: root.path, script: "true")
        var group = DeckGroup(name: "Devices")
        XCTAssertNil(try JSONDecoder().decode(DeckCommand.self, from: JSONEncoder().encode(command)).subIcon)
        XCTAssertNil(try JSONDecoder().decode(DeckGroup.self, from: JSONEncoder().encode(group)).subIcon)
        command.customIconID = image.id
        command.subIcon = IconBadge(.android, tint: .green)
        group.icon = .folder
        group.subIcon = IconBadge(.tv)
        command.groupID = group.id
        let run: UUID
        do {
            let engine = try DeckEngine(root: root)
            try engine.saveGroup(group, members: [])
            try engine.save(command, importing: image)
            run = try engine.start(command)
            for _ in 0..<150 where !engine.active.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
            XCTAssertEqual(engine.run(run)?.status, .succeeded)
            command.subIcon = nil
            try engine.save(command)
        }
        try FileManager.default.removeItem(at: file)
        let reopened = try DeckEngine(root: root)
        XCTAssertEqual(reopened.command(command.id), command)
        XCTAssertEqual(reopened.group(group.id), group)
        XCTAssertEqual(reopened.run(run)?.command.subIcon, IconBadge(.android, tint: .green))
        XCTAssertEqual(try Data(contentsOf: reopened.iconURL(image.id)), image.png)
        XCTAssertEqual(reopened.frequentIcons(badges: true), [.symbol(.tv)])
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
