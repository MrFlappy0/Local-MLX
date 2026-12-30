import SwiftUI

enum SettingsCategory: String, CaseIterable, Hashable, Identifiable {
    case general
    case chatAndGeneration
    case performance
    case storage
    case skills
    case voice
    case memory
    case webSearch
    case mcp
    case localAPI
    case privacy

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .general: "General"
        case .chatAndGeneration: "Chat & Generation"
        case .performance: "Models & Runtime"
        case .storage: "Storage & iCloud"
        case .skills: "Skills"
        case .voice: "Voice"
        case .memory: "Memory"
        case .webSearch: "Web Search"
        case .mcp: "MCP & Integrations"
        case .localAPI: "Local API"
        case .privacy: "Privacy & About"
        }
    }

    func localizedTitle(locale: Locale) -> String {
        switch self {
        case .general: localizedString("General", locale: locale)
        case .chatAndGeneration: localizedString("Chat & Generation", locale: locale)
        case .performance: localizedString("Models & Runtime", locale: locale)
        case .storage: localizedString("Storage & iCloud", locale: locale)
        case .skills: localizedString("Skills", locale: locale)
        case .voice: localizedString("Voice", locale: locale)
        case .memory: localizedString("Memory", locale: locale)
        case .webSearch: localizedString("Web Search", locale: locale)
        case .mcp: localizedString("MCP & Integrations", locale: locale)
        case .localAPI: localizedString("Local API", locale: locale)
        case .privacy: localizedString("Privacy & About", locale: locale)
        }
    }

    var searchTerms: String {
        switch self {
        case .general: "general menu bar intro history appearance theme light dark system language region avatar companion général barre menus historique apparence thème clair sombre langue compagnon"
        case .chatAndGeneration: "chat generation sampling temperature top-p thinking seed context json stop génération échantillonnage température réflexion graine contexte"
        case .performance: "runtime engine moteur performance mlx hardware memory unload benchmark profile gpu bandwidth models context length guardrails memory limit defaults matériel mémoire décharger profil bande passante modèles contexte garde-fous limite défauts"
        case .storage: "models storage hugging face cache clear download folder icloud sync drive backup conversations container conflict tombstones modèles stockage cache téléchargement dossier synchronisation sauvegarde conteneur conflits"
        case .skills: "skills import markdown zip instructions safety permissions compétences importer sécurité autorisations"
        case .voice: "voice speech dictation read aloud whisper tts voix dictée lecture audio"
        case .memory: "memory remember facts export markdown obsidian mémoire souvenirs informations exporter"
        case .webSearch: "web search internet provider searxng brave tavily duckduckgo api key recherche moteur clé"
        case .mcp: "mcp tools integrations filesystem git sqlite localhost stdio outils intégrations système fichiers local"
        case .localAPI: "local api server loopback token openai keychain serveur local jeton trousseau"
        case .privacy: "privacy security shortcuts about license github confidentialité sécurité raccourcis à propos licence"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .chatAndGeneration: "slider.horizontal.3"
        case .performance: "gauge.with.dots.needle.67percent"
        case .storage: "internaldrive"
        case .skills: "sparkles.rectangle.stack"
        case .voice: "waveform"
        case .memory: "brain"
        case .webSearch: "globe"
        case .mcp: "wrench.and.screwdriver"
        case .localAPI: "network"
        case .privacy: "lock.shield"
        }
    }
}
