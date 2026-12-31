import Foundation
import Observation

enum AppLanguage: String, Codable, CaseIterable, Identifiable {
    case portuguese = "pt-PT"
    case english = "en"

    var id: String { rawValue }

    /// The language's own name, which is how the picker shows it in either language.
    var nativeName: String {
        switch self {
        case .portuguese: return "Português (PT-PT)"
        case .english: return "English"
        }
    }

    var locale: Locale {
        switch self {
        case .portuguese: return Locale(identifier: "pt_PT")
        case .english: return Locale(identifier: "en_GB")
        }
    }

    /// Portuguese when the device speaks any Portuguese, English otherwise.
    static var systemDefault: AppLanguage {
        let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
        return preferred.hasPrefix("pt") ? .portuguese : .english
    }
}

/// Holds the language chosen inside the app and resolves every visible string against it,
/// so switching language takes effect at once and does not depend on the system setting.
@Observable
final class LanguageManager {
    private(set) var language: AppLanguage
    @ObservationIgnored private var bundle: Bundle

    init(language: AppLanguage) {
        self.language = language
        self.bundle = LanguageManager.bundle(for: language)
    }

    func set(_ language: AppLanguage) {
        guard language != self.language else { return }
        bundle = LanguageManager.bundle(for: language)
        self.language = language
    }

    var locale: Locale { language.locale }

    private static func bundle(for language: AppLanguage) -> Bundle {
        if let path = Bundle.main.path(forResource: language.rawValue, ofType: "lproj"), let bundle = Bundle(path: path) {
            return bundle
        }
        return .main
    }

    /// The text for a key in the current language.
    func t(_ key: String) -> String {
        // Reading `language` registers the dependency, so views refresh when it changes.
        _ = language
        return bundle.localizedString(forKey: key, value: key, table: nil)
    }

    func t(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: t(key), locale: locale, arguments: arguments)
    }

    func callAsFunction(_ key: String) -> String { t(key) }

    /// A sentence the careers hand over as a key plus arguments, some of which are keys themselves.
    func t(_ text: KeyedText) -> String {
        String(format: t(text.key), locale: locale, arguments: text.formatArguments(resolving: { t($0) }))
    }

    /// A manager-career sentence: positional arguments, with money arriving in a neutral form.
    func t(_ key: String, career arguments: [String]) -> String {
        let shown = CareerText.display(arguments) { Money.compact($0, locale: locale) }
        return String(format: t(key), locale: locale, arguments: shown)
    }

    func t(_ text: LocalisedText) -> String { t(text.key, career: text.arguments) }

    func has(_ key: String) -> Bool {
        bundle.localizedString(forKey: key, value: "\u{1}", table: nil) != "\u{1}"
    }

    /// Picks one of the numbered variants of a key (`key.1` ... `key.n`) in a repeatable way.
    func variant(_ key: String, count: Int, seed: Int) -> String {
        guard count > 0 else { return t(key) }
        return t("\(key).\(abs(seed) % count + 1)")
    }
}
