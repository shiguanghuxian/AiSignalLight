import AiSignalLightCore
import AppKit
import Foundation

enum HookConfigurationAccessError: Error, Equatable {
    case selectionCancelled
    case invalidDirectory(HookProvider)
}

@MainActor
final class HookConfigurationAccessStore {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func status(for provider: HookProvider, commandPrefix: String) -> HookInstallationStatus {
        withInstaller(for: provider, requiresAccess: directoryURL(for: provider) != nil) { installer in
            installer.status(for: provider, commandPrefix: commandPrefix)
        }
    }

    func install(provider: HookProvider, commandPrefix: String, localization: LocalizationStore) throws -> HookInstallationStatus {
        let installer = try authorizedInstaller(for: provider, localization: localization)

        return try withSecurityScope(for: provider) {
            switch provider {
            case .codex:
                return try installer.installCodex(commandPrefix: commandPrefix)
            case .claude:
                return try installer.installClaude(commandPrefix: commandPrefix)
            }
        }
    }

    func remove(provider: HookProvider, commandPrefix: String, localization: LocalizationStore) throws -> HookInstallationStatus {
        let installer = try authorizedInstaller(for: provider, localization: localization)

        return try withSecurityScope(for: provider) {
            switch provider {
            case .codex:
                return try installer.removeCodex(commandPrefix: commandPrefix)
            case .claude:
                return try installer.removeClaude(commandPrefix: commandPrefix)
            }
        }
    }

    private func authorizedInstaller(for provider: HookProvider, localization: LocalizationStore) throws -> HookConfigurationInstaller {
        if directoryURL(for: provider) == nil {
            guard let selectedURL = selectDirectory(for: provider, localization: localization) else {
                throw HookConfigurationAccessError.selectionCancelled
            }
            guard selectedURL.lastPathComponent == expectedDirectoryName(for: provider) else {
                throw HookConfigurationAccessError.invalidDirectory(provider)
            }
            try saveSecurityScopedBookmark(for: provider, directoryURL: selectedURL)
        }

        return installer(for: provider)
    }

    private func withInstaller<T>(
        for provider: HookProvider,
        requiresAccess: Bool,
        _ body: (HookConfigurationInstaller) -> T
    ) -> T {
        if requiresAccess {
            return withSecurityScope(for: provider) {
                body(installer(for: provider))
            }
        }

        return body(installer(for: provider))
    }

    private func withSecurityScope<T>(for provider: HookProvider, _ body: () throws -> T) rethrows -> T {
        guard let directoryURL = directoryURL(for: provider) else {
            return try body()
        }

        let didAccess = directoryURL.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                directoryURL.stopAccessingSecurityScopedResource()
            }
        }

        return try body()
    }

    private func installer(for provider: HookProvider) -> HookConfigurationInstaller {
        let codexDirectory = provider == .codex ? directoryURL(for: .codex) : nil
        let claudeDirectory = provider == .claude ? directoryURL(for: .claude) : nil

        return HookConfigurationInstaller(
            codexHooksFile: (codexDirectory ?? defaultCodexDirectory).appendingPathComponent("hooks.json"),
            codexConfigFile: (codexDirectory ?? defaultCodexDirectory).appendingPathComponent("config.toml"),
            claudeSettingsFile: (claudeDirectory ?? defaultClaudeDirectory).appendingPathComponent("settings.json")
        )
    }

    private func selectDirectory(for provider: HookProvider, localization: LocalizationStore) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.showsHiddenFiles = true
        panel.directoryURL = defaultDirectory(for: provider)
        panel.title = localization.t(selectionTitleKey(for: provider))
        panel.message = localization.t(selectionMessageKey(for: provider))
        panel.prompt = localization.t("hook.select.prompt")

        return panel.runModal() == .OK ? panel.url : nil
    }

    private func saveSecurityScopedBookmark(for provider: HookProvider, directoryURL: URL) throws {
        let data = try directoryURL.bookmarkData(
            options: [.withSecurityScope],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        defaults.set(data, forKey: bookmarkKey(for: provider))
    }

    private func directoryURL(for provider: HookProvider) -> URL? {
        guard let data = defaults.data(forKey: bookmarkKey(for: provider)) else {
            return nil
        }

        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: data,
            options: [.withSecurityScope],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) else {
            defaults.removeObject(forKey: bookmarkKey(for: provider))
            return nil
        }

        if isStale {
            defaults.removeObject(forKey: bookmarkKey(for: provider))
            return nil
        }

        return url
    }

    private func defaultDirectory(for provider: HookProvider) -> URL {
        switch provider {
        case .codex:
            return defaultCodexDirectory
        case .claude:
            return defaultClaudeDirectory
        }
    }

    private var defaultCodexDirectory: URL {
        URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
            .appendingPathComponent(".codex", isDirectory: true)
    }

    private var defaultClaudeDirectory: URL {
        URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
            .appendingPathComponent(".claude", isDirectory: true)
    }

    private func bookmarkKey(for provider: HookProvider) -> String {
        switch provider {
        case .codex:
            return "hook.codex.configurationDirectoryBookmark"
        case .claude:
            return "hook.claude.configurationDirectoryBookmark"
        }
    }

    private func selectionTitleKey(for provider: HookProvider) -> String {
        switch provider {
        case .codex:
            return "hook.select.codex.title"
        case .claude:
            return "hook.select.claude.title"
        }
    }

    private func selectionMessageKey(for provider: HookProvider) -> String {
        switch provider {
        case .codex:
            return "hook.select.codex.message"
        case .claude:
            return "hook.select.claude.message"
        }
    }

    private func expectedDirectoryName(for provider: HookProvider) -> String {
        switch provider {
        case .codex:
            return ".codex"
        case .claude:
            return ".claude"
        }
    }
}
