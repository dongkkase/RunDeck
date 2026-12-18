import Foundation
import XCTest
@testable import RunDeckCore

final class LocalizationTests: XCTestCase {
    func testOnlyPrimaryLanguageDeterminesStartupLanguage() {
        for tag in ["ko", "ko-KR", "ko_KR", "KO-kr", "ko-US", "ko-Kore-KR"] {
            XCTAssertEqual(AppLanguage.resolve([tag, "en"]), .korean, tag)
        }
        for tag in ["en", "en-GB", "ja-JP", "fr", "zh-Hant-TW", "de-DE", "ar", ""] {
            XCTAssertEqual(AppLanguage.resolve([tag, "ko-KR", "en"]), .english, tag)
        }
        XCTAssertEqual(AppLanguage.resolve([]), .english)
    }

    func testMessagesAndInterpolations() {
        let name = "테스트 100% %@"
        XCTAssertEqual(AppLanguage.korean.text("New Command"), "새 명령어")
        XCTAssertEqual(AppLanguage.english.text("New Command"), "New Command")
        XCTAssertEqual(AppLanguage.korean.text("Run “\(name)”?"), "‘\(name)’ 실행")
        XCTAssertEqual(AppLanguage.english.text("Run “\(name)”?"), "Run “\(name)”?")
        XCTAssertEqual(AppLanguage.korean.text("Exit code \(42)"), "종료 코드 42")
        XCTAssertEqual(AppLanguage.english.text("Exit code \(42)"), "Exit code 42")
        XCTAssertEqual(AppLanguage.korean.text("\(3)m \(5)s"), "3분 5초")
        XCTAssertEqual(AppLanguage.english.text("\(3)m \(5)s"), "3m 5s")
        XCTAssertEqual(AppLanguage.korean.text("RunDeck · Awaiting input (\(2))\n"), "RunDeck · 입력 대기 2개\n")
    }

    func testResourceTablesMatchInEveryLanguage() throws {
        for table in ["Localizable", "Icons", "InfoPlist"] {
            let reference = try strings(table, in: .english)
            XCTAssertFalse(reference.isEmpty)
            for (key, value) in reference {
                XCTAssertNil(value.range(of: "[가-힣]", options: .regularExpression), key)
            }
            for language in AppLanguage.allCases {
                let translations = try strings(table, in: language)
                XCTAssertEqual(Set(translations.keys), Set(reference.keys), table)
                for (key, value) in translations {
                    XCTAssertFalse(value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, key)
                    let source = try XCTUnwrap(reference[key])
                    XCTAssertEqual(placeholders(value), placeholders(source), key)
                }
            }
        }
    }

    func testIconNamesAreSearchableRegardlessOfInterfaceLanguage() throws {
        for language in AppLanguage.allCases {
            let labels = try strings("Icons", in: language)
            for icon in CommandIcon.allCases {
                let name = icon.name(in: language)
                XCTAssertEqual(name, labels["icon.\(icon.rawValue)"])
                XCTAssertEqual(IconSection.matching(name).first?.icons.first, icon, name)
            }
            for category in IconCategory.allCases {
                XCTAssertNotNil(labels["category.\(category.rawValue)"])
            }
            for color in IconTint.allCases {
                XCTAssertNotNil(labels["tint.\(color.rawValue)"])
            }
        }
    }

    func testStarterNamesFollowTheInterfaceAndSavedContentIsPreserved() throws {
        let temporary = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temporary) }
        let storage = try Storage(root: temporary)
        var deck = try storage.load()
        let korean = AppLanguage.current == .korean
        XCTAssertEqual(deck.commands.first?.name, korean ? "Mac 시스템 정보" : "Mac System Info")
        XCTAssertEqual(deck.groups?.last?.name, korean ? "개발 도구" : "Developer Tools")
        deck.commands[0].name = korean ? "My Command" : "나의 명령어"
        deck.commands[0].script = "echo '작업 완료 100%'"
        deck.groups?[0].name = "직접 만든 그룹"
        var run = RunRecord(command: deck.commands[0], groupName: deck.groups?.first?.name)
        run.status = .failed
        run.exitCode = 9
        run.detail = "Test 오류"
        XCTAssertEqual(run.resultText, korean ? "종료 코드 9" : "Exit code 9")
        XCTAssertEqual(run.duration(at: run.startedAt.addingTimeInterval(1.5)), korean ? "1.5초" : "1.5s")
        deck.runs = [run]
        try storage.save(deck)
        XCTAssertEqual(try storage.load(), deck)
    }

    private func strings(_ table: String, in language: AppLanguage) throws -> [String: String] {
        let url = try XCTUnwrap(language.bundle.url(forResource: table, withExtension: "strings"))
        let data = try Data(contentsOf: url)
        let plist = try PropertyListSerialization.propertyList(from: data, format: nil)
        return try XCTUnwrap(plist as? [String: String])
    }

    private func placeholders(_ value: String) -> [String] {
        value.matches(of: #/%(?:lld|@)/#).map { String($0.output) }
    }
}
