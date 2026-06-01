import Foundation

public enum HookProvider: String, CaseIterable, Sendable {
    case codex = "Codex"
    case claude = "Claude Code"
}

public enum HookConnectionState: Equatable, Sendable {
    case notInstalled
    case installed
    case codexFeatureDisabled
}

public struct HookInstallationStatus: Equatable, Sendable {
    public var provider: HookProvider
    public var isInstalled: Bool
    public var connectionState: HookConnectionState
    public var configPath: String
    public var detail: String

    public init(
        provider: HookProvider,
        isInstalled: Bool,
        connectionState: HookConnectionState? = nil,
        configPath: String,
        detail: String
    ) {
        self.provider = provider
        self.isInstalled = isInstalled
        self.connectionState = connectionState ?? (isInstalled ? .installed : .notInstalled)
        self.configPath = configPath
        self.detail = detail
    }
}

public final class HookConfigurationInstaller {
    public let codexHooksFile: URL
    public let codexConfigFile: URL
    public let claudeSettingsFile: URL

    private let fileManager: FileManager

    public init(
        codexHooksFile: URL = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".codex/hooks.json"),
        codexConfigFile: URL = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".codex/config.toml"),
        claudeSettingsFile: URL = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".claude/settings.json"),
        fileManager: FileManager = .default
    ) {
        self.codexHooksFile = codexHooksFile
        self.codexConfigFile = codexConfigFile
        self.claudeSettingsFile = claudeSettingsFile
        self.fileManager = fileManager
    }

    public func status(for provider: HookProvider, commandPrefix: String) -> HookInstallationStatus {
        switch provider {
        case .codex:
            let hooksInstalled = hasManagedHooks(
                in: readJSONObject(at: codexHooksFile),
                events: Self.codexEvents,
                commandPrefix: commandPrefix,
                includesEventArgument: true
            )
            let featureEnabled = codexHooksFeatureEnabled(readText(at: codexConfigFile) ?? "")
            let connectionState: HookConnectionState
            if hooksInstalled && featureEnabled {
                connectionState = .installed
            } else if hooksInstalled {
                connectionState = .codexFeatureDisabled
            } else {
                connectionState = .notInstalled
            }
            return HookInstallationStatus(
                provider: provider,
                isInstalled: connectionState == .installed,
                connectionState: connectionState,
                configPath: codexHooksFile.path,
                detail: Self.detail(for: connectionState)
            )
        case .claude:
            let installed = hasManagedHooks(
                in: readJSONObject(at: claudeSettingsFile),
                events: Self.claudeEvents,
                commandPrefix: commandPrefix,
                includesEventArgument: false
            )
            return HookInstallationStatus(
                provider: provider,
                isInstalled: installed,
                connectionState: installed ? .installed : .notInstalled,
                configPath: claudeSettingsFile.path,
                detail: Self.detail(for: installed ? .installed : .notInstalled)
            )
        }
    }

    @discardableResult
    public func installCodex(commandPrefix: String) throws -> HookInstallationStatus {
        var root = readJSONObject(at: codexHooksFile)
        root["hooks"] = installingHooks(
            in: root["hooks"] as? [String: Any],
            events: Self.codexEvents,
            commandPrefix: commandPrefix,
            includesEventArgument: true
        )
        try writeJSONObject(root, to: codexHooksFile)

        let configText = readText(at: codexConfigFile) ?? ""
        try writeText(ensureCodexHooksFeature(in: configText), to: codexConfigFile)

        return status(for: .codex, commandPrefix: commandPrefix)
    }

    @discardableResult
    public func removeCodex(commandPrefix: String) throws -> HookInstallationStatus {
        var root = readJSONObject(at: codexHooksFile)
        root["hooks"] = removingHooks(
            from: root["hooks"] as? [String: Any],
            events: Self.codexEvents,
            commandPrefix: commandPrefix
        )
        try writeJSONObject(root, to: codexHooksFile)
        return status(for: .codex, commandPrefix: commandPrefix)
    }

    @discardableResult
    public func installClaude(commandPrefix: String) throws -> HookInstallationStatus {
        var root = readJSONObject(at: claudeSettingsFile)
        root["hooks"] = installingHooks(
            in: root["hooks"] as? [String: Any],
            events: Self.claudeEvents,
            commandPrefix: commandPrefix,
            includesEventArgument: false
        )
        try writeJSONObject(root, to: claudeSettingsFile)
        return status(for: .claude, commandPrefix: commandPrefix)
    }

    @discardableResult
    public func removeClaude(commandPrefix: String) throws -> HookInstallationStatus {
        var root = readJSONObject(at: claudeSettingsFile)
        root["hooks"] = removingHooks(
            from: root["hooks"] as? [String: Any],
            events: Self.claudeEvents,
            commandPrefix: commandPrefix
        )
        try writeJSONObject(root, to: claudeSettingsFile)
        return status(for: .claude, commandPrefix: commandPrefix)
    }

    private func installingHooks(
        in existingHooks: [String: Any]?,
        events: [String],
        commandPrefix: String,
        includesEventArgument: Bool
    ) -> [String: Any] {
        var hooks = existingHooks ?? [:]

        for event in events {
            let command = includesEventArgument ? "\(commandPrefix) codex-hook \(event)" : "\(commandPrefix) codex-hook"
            let timeout = event == "PermissionRequest" ? 10 : 5
            var groups = normalizedGroups(from: hooks[event])
            groups = groups.map { removeManagedCommands(from: $0, commandPrefix: commandPrefix) }
                .filter { !isEmptyManagedGroup($0) }
            groups.append([
                "hooks": [[
                    "type": "command",
                    "command": command,
                    "timeout": timeout
                ]],
                "matcher": ""
            ])
            hooks[event] = groups
        }

        return hooks
    }

    private func removingHooks(
        from existingHooks: [String: Any]?,
        events: [String],
        commandPrefix: String
    ) -> [String: Any] {
        var hooks = existingHooks ?? [:]

        for event in events {
            let groups = normalizedGroups(from: hooks[event])
                .map { removeManagedCommands(from: $0, commandPrefix: commandPrefix) }
                .filter { !isEmptyManagedGroup($0) }

            if groups.isEmpty {
                hooks.removeValue(forKey: event)
            } else {
                hooks[event] = groups
            }
        }

        return hooks
    }

    private func normalizedGroups(from value: Any?) -> [[String: Any]] {
        guard let groups = value as? [Any] else { return [] }
        return groups.compactMap { $0 as? [String: Any] }
    }

    private func removeManagedCommands(from group: [String: Any], commandPrefix: String) -> [String: Any] {
        var result = group
        guard let hookItems = group["hooks"] as? [Any] else {
            return group
        }

        let remaining = hookItems.compactMap { item -> [String: Any]? in
            guard let hook = item as? [String: Any] else { return nil }
            if isManagedCommand(hook["command"] as? String, commandPrefix: commandPrefix) {
                return nil
            }
            return hook
        }
        result["hooks"] = remaining
        return result
    }

    private func isEmptyManagedGroup(_ group: [String: Any]) -> Bool {
        guard let hooks = group["hooks"] as? [Any] else { return false }
        return hooks.isEmpty
    }

    private func hasManagedHooks(
        in root: [String: Any],
        events: [String],
        commandPrefix: String,
        includesEventArgument: Bool
    ) -> Bool {
        guard let hooks = root["hooks"] as? [String: Any] else { return false }

        return events.allSatisfy { event in
            let expected = includesEventArgument ? "\(commandPrefix) codex-hook \(event)" : "\(commandPrefix) codex-hook"
            return normalizedGroups(from: hooks[event]).contains { group in
                guard let hookItems = group["hooks"] as? [Any] else { return false }
                return hookItems.contains { item in
                    guard let hook = item as? [String: Any],
                          let command = hook["command"] as? String else {
                        return false
                    }
                    return command == expected || isManagedCommand(command, commandPrefix: commandPrefix)
                }
            }
        }
    }

    private func isManagedCommand(_ command: String?, commandPrefix: String) -> Bool {
        guard let command else { return false }
        return command.contains("codex-hook")
            && (command.contains("aisignalctl") || command.contains("AiSignalLight"))
    }

    private func readJSONObject(at url: URL) -> [String: Any] {
        guard let data = try? Data(contentsOf: url),
              let object = try? JSONSerialization.jsonObject(with: data),
              let dictionary = object as? [String: Any] else {
            return [:]
        }
        return dictionary
    }

    private func readText(at url: URL) -> String? {
        try? String(contentsOf: url, encoding: .utf8)
    }

    private func writeJSONObject(_ object: [String: Any], to url: URL) throws {
        let data = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
        try writeData(data + Data("\n".utf8), to: url)
    }

    private func writeText(_ text: String, to url: URL) throws {
        try writeData(Data(text.utf8), to: url)
    }

    private func writeData(_ data: Data, to url: URL) throws {
        try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try createBackupIfNeeded(for: url)
        try data.write(to: url, options: [.atomic])
    }

    private func createBackupIfNeeded(for url: URL) throws {
        guard fileManager.fileExists(atPath: url.path) else { return }
        let backup = URL(fileURLWithPath: url.path + ".ai-signal-light.bak")
        guard !fileManager.fileExists(atPath: backup.path) else { return }
        try fileManager.copyItem(at: url, to: backup)
    }

    private func ensureCodexHooksFeature(in text: String) -> String {
        var lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var featuresStart: Int?
        var featuresEnd = lines.count
        var inFeatures = false

        for index in lines.indices {
            if let sectionName = tomlSectionName(in: lines[index]) {
                if inFeatures {
                    featuresEnd = index
                    inFeatures = false
                }
                if sectionName == "features" {
                    featuresStart = index
                    inFeatures = true
                    featuresEnd = lines.count
                }
            }
        }

        if let featuresStart {
            let featureLines = Array(lines[(featuresStart + 1)..<featuresEnd])
            var normalizedFeatureLines: [String] = []
            var didWriteHooks = false

            for line in featureLines {
                switch tomlKey(in: line) {
                case "hooks":
                    if !didWriteHooks {
                        normalizedFeatureLines.append("hooks = true")
                        didWriteHooks = true
                    }
                case "codex_hooks":
                    continue
                default:
                    normalizedFeatureLines.append(line)
                }
            }

            if !didWriteHooks {
                normalizedFeatureLines.insert("hooks = true", at: 0)
            }

            lines.replaceSubrange((featuresStart + 1)..<featuresEnd, with: normalizedFeatureLines)
            return joinedTOMLLines(lines)
        }

        if !lines.isEmpty, lines.last?.isEmpty == false {
            lines.append("")
        }
        lines.append("[features]")
        lines.append("hooks = true")
        return joinedTOMLLines(lines)
    }

    private func joinedTOMLLines(_ lines: [String]) -> String {
        lines.joined(separator: "\n") + "\n"
    }

    private func codexHooksFeatureEnabled(_ text: String) -> Bool {
        var inFeatures = false
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            if let sectionName = tomlSectionName(in: String(line)) {
                inFeatures = sectionName == "features"
                continue
            }
            if inFeatures, tomlKey(in: String(line)) == "hooks" {
                return tomlBooleanValue(in: String(line)) == true
            }
        }
        return false
    }

    private func tomlSectionName(in line: String) -> String? {
        let uncommented = line.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
            .first?
            .trimmingCharacters(in: .whitespaces)
        guard let uncommented,
              uncommented.hasPrefix("["),
              uncommented.hasSuffix("]"),
              !uncommented.hasPrefix("[["),
              !uncommented.hasSuffix("]]") else {
            return nil
        }

        return String(uncommented.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
    }

    private func tomlKey(in line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty,
              !trimmed.hasPrefix("#"),
              !trimmed.hasPrefix("//"),
              let equalsIndex = trimmed.firstIndex(of: "=") else {
            return nil
        }

        let key = trimmed[..<equalsIndex].trimmingCharacters(in: .whitespaces)
        return key.isEmpty ? nil : key
    }

    private func tomlBooleanValue(in line: String) -> Bool? {
        let parts = line.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2 else { return nil }

        let value = parts[1]
            .split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
            .first?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        switch value {
        case "true":
            return true
        case "false":
            return false
        default:
            return nil
        }
    }

    private static let codexEvents = [
        "SessionStart",
        "UserPromptSubmit",
        "PreToolUse",
        "PostToolUse",
        "PermissionRequest",
        "Stop",
        "SessionEnd"
    ]

    private static let claudeEvents = [
        "SessionStart",
        "UserPromptSubmit",
        "PreToolUse",
        "PostToolUse",
        "PostToolUseFailure",
        "PreCompact",
        "SubagentStart",
        "SubagentStop",
        "PermissionRequest",
        "Notification",
        "Stop",
        "SessionEnd"
    ]

    private static func detail(for state: HookConnectionState) -> String {
        switch state {
        case .installed:
            return "已连接"
        case .codexFeatureDisabled:
            return "已写入，Codex hooks 开关未开启"
        case .notInstalled:
            return "未安装"
        }
    }
}
