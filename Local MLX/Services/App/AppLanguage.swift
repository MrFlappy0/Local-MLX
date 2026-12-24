import Foundation

/// The interface language picked in Settings, readable from views and services alike.
nonisolated enum AppLanguage {
    static let storageKey = LocalMLXPreferenceKeys.interfaceLanguage
    static let defaultCode = "en"

    static var locale: Locale {
        locale(for: UserDefaults.standard.string(forKey: storageKey) ?? defaultCode)
    }

    static func locale(for code: String) -> Locale {
        switch code {
        case "en", "fr", "zh-Hans", "es", "hi", "ar", "pt-BR", "ru": Locale(identifier: code)
        default: .current
        }
    }
}

/// Looks up a displayed string in the interface language. `String(localized:locale:)` only
/// formats with its locale; `LocalizedStringResource` also uses it to pick the translation.
/// Do not use it for model prompts or stored values.
nonisolated func localizedString(_ key: String.LocalizationValue, locale: Locale = AppLanguage.locale) -> String {
    String(localized: LocalizedStringResource(key, locale: locale))
}

/// Byte counts written in the interface language.
nonisolated func formattedBytes(_ bytes: some BinaryInteger, style: ByteCountFormatStyle.Style = .file) -> String {
    Int64(clamping: bytes).formatted(.byteCount(style: style).locale(AppLanguage.locale))
}
