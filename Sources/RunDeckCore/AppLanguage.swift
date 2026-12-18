import Foundation

public enum AppLanguage: String, CaseIterable, Sendable {
    case english = "en"
    case korean = "ko"

    // Only the primary language counts. A secondary preference must not
    // override the English fallback when the Mac uses an unsupported language.
    public static let current = resolve(Locale.preferredLanguages)

    public static func resolve(_ preferences: [String]) -> AppLanguage {
        guard let first = preferences.first,
              let code = Locale.Language(identifier: first).languageCode?.identifier else { return .english }
        return AppLanguage(rawValue: code.lowercased()) ?? .english
    }

    public var locale: Locale { Locale(identifier: rawValue) }

    // The packaged app stores these next to InfoPlist.strings. SwiftPM puts
    // the same tables in its module bundle for swift run and swift test.
    static let resources = Bundle.main.bundleURL.pathExtension == "app" ? Bundle.main : Bundle.module
    private static let bundles: [AppLanguage: Bundle] = {
        var result = [AppLanguage: Bundle]()
        for language in allCases {
            if let url = resources.url(forResource: language.rawValue, withExtension: "lproj") {
                result[language] = Bundle(url: url)
            }
        }
        return result
    }()

    var bundle: Bundle { Self.bundles[self] ?? Self.bundles[.english] ?? Self.resources }

    public func text(_ message: String.LocalizationValue) -> String {
        String(localized: message, bundle: bundle, locale: locale)
    }

    func iconLabel(_ key: String) -> String {
        bundle.localizedString(forKey: key, value: nil, table: "Icons")
    }
}

public func localized(_ message: String.LocalizationValue) -> String {
    AppLanguage.current.text(message)
}
