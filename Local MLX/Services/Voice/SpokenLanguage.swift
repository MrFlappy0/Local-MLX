import Foundation

/// The language spoken to the app: for dictation, voice conversations and recordings.
/// It is separate from the interface language, which many people keep in English.
nonisolated enum SpokenLanguage {
    /// Empty or missing means automatic.
    static let preferenceKey = "localMLX.spokenLanguage"

    static let identifiers = [
        "en-US", "fr-FR", "de-DE", "es-ES", "it-IT", "pt-BR",
        "zh-CN", "ja-JP", "ko-KR", "ru-RU", "ar-SA", "hi-IN",
    ]

    /// The first of the device's languages the app can listen to, keeping its region when it has one.
    static func automatic(preferred: [String] = Locale.preferredLanguages) -> String {
        for identifier in preferred {
            let language = Locale(identifier: identifier).language
            guard let code = language.languageCode?.identifier,
                  let offered = identifiers.first(where: { $0.hasPrefix(code + "-") }) else { continue }
            if let region = language.region?.identifier { return "\(code)-\(region)" }
            return offered
        }
        return "en-US"
    }

    static func locale(stored: String?, preferred: [String] = Locale.preferredLanguages) -> Locale {
        if let stored, !stored.isEmpty { return Locale(identifier: stored) }
        return Locale(identifier: automatic(preferred: preferred))
    }

    static var current: Locale {
        locale(stored: UserDefaults.standard.string(forKey: preferenceKey))
    }

    /// The entry of `identifiers` closest to a locale, for pickers.
    static func closest(to locale: Locale) -> String {
        let code = locale.language.languageCode?.identifier ?? "en"
        return identifiers.first { $0 == locale.identifier(.bcp47) }
            ?? identifiers.first { $0.hasPrefix(code + "-") }
            ?? "en-US"
    }
}
