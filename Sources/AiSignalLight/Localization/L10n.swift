import Foundation

enum L10n {
    static func text(_ key: String, language: AppLanguage, arguments: [CVarArg] = []) -> String {
        let resolvedLanguage = language.resolved
        let format = localizedFormat(for: key, language: resolvedLanguage)

        guard !arguments.isEmpty else {
            return format
        }

        return String(format: format, locale: locale(for: resolvedLanguage), arguments: arguments)
    }

    private static func localizedFormat(for key: String, language: AppLanguage) -> String {
        for bundle in bundles(for: language) {
            let value = NSLocalizedString(key, tableName: nil, bundle: bundle, value: "", comment: "")
            if !value.isEmpty {
                return value
            }
        }
        return key
    }

    private static func bundles(for language: AppLanguage) -> [Bundle] {
        var bundles: [Bundle] = []

        if let bundle = localizedBundle(in: .main, language: language) {
            bundles.append(bundle)
        }

        #if SWIFT_PACKAGE
        if let bundle = localizedBundle(in: .module, language: language) {
            bundles.append(bundle)
        }
        bundles.append(.module)
        #else
        bundles.append(.main)
        #endif

        return bundles
    }

    private static func localizedBundle(in root: Bundle, language: AppLanguage) -> Bundle? {
        guard let path = root.path(forResource: language.resourceName, ofType: "lproj") else {
            return nil
        }
        return Bundle(path: path)
    }

    private static func locale(for language: AppLanguage) -> Locale {
        Locale(identifier: language.resourceName)
    }
}
