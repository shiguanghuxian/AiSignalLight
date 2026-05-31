import Foundation

enum AppLanguage: String, CaseIterable, Identifiable {
    case automatic
    case zhHans = "zh-Hans"
    case english = "en"

    var id: String { rawValue }

    var localizationKey: String {
        switch self {
        case .automatic:
            return "language.automatic"
        case .zhHans:
            return "language.zhHans"
        case .english:
            return "language.english"
        }
    }

    var resolved: AppLanguage {
        switch self {
        case .automatic:
            return Self.systemPreferredLanguage
        case .zhHans, .english:
            return self
        }
    }

    var resourceName: String {
        switch self {
        case .automatic:
            return resolved.resourceName
        case .zhHans:
            return "zh-Hans"
        case .english:
            return "en"
        }
    }

    static var systemPreferredLanguage: AppLanguage {
        let preferred = Locale.preferredLanguages.first?.lowercased() ?? ""
        if preferred.hasPrefix("zh") {
            return .zhHans
        }
        return .english
    }
}
