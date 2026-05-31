import Combine
import Foundation

final class LocalizationStore: ObservableObject {
    static let shared = LocalizationStore()

    @Published var language: AppLanguage {
        didSet {
            defaults.set(language.rawValue, forKey: Self.defaultsKey)
        }
    }

    private let defaults: UserDefaults
    private static let defaultsKey = "app.language"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let rawValue = defaults.string(forKey: Self.defaultsKey) ?? AppLanguage.automatic.rawValue
        self.language = AppLanguage(rawValue: rawValue) ?? .automatic
    }

    var resolvedLanguage: AppLanguage {
        language.resolved
    }

    func t(_ key: String, _ arguments: CVarArg...) -> String {
        L10n.text(key, language: language, arguments: arguments)
    }
}
