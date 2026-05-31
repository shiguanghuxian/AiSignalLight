import AiSignalLightCore
import Foundation

enum RuntimeInfo {
    static var bundledCLI: URL {
        Bundle.main.bundleURL
            .appendingPathComponent("Contents")
            .appendingPathComponent("MacOS")
            .appendingPathComponent("aisignalctl")
    }

    static var projectRoot: URL? {
        let bundleURL = Bundle.main.bundleURL
        let distURL = bundleURL.deletingLastPathComponent()
        guard distURL.lastPathComponent == "dist" else {
            return nil
        }
        return distURL.deletingLastPathComponent()
    }

    static var cliCommandPrefix: String {
        if FileManager.default.fileExists(atPath: bundledCLI.path) {
            return shellEscaped(bundledCLI.path)
        }

        if let root = projectRoot {
            let script = root.appendingPathComponent("scripts/aisignalctl")
            if FileManager.default.fileExists(atPath: script.path) {
                return shellEscaped(script.path)
            }
        }

        return "aisignalctl"
    }

    static var hookCommand: String {
        "\(cliCommandPrefix) codex-hook"
    }

    static var codexHookSnippet: String {
        let command = hookCommand
        return """
        {
          "hooks": {
            "SessionStart": [{ "command": "\(command) SessionStart" }],
            "UserPromptSubmit": [{ "command": "\(command) UserPromptSubmit" }],
            "PreToolUse": [{ "command": "\(command) PreToolUse" }],
            "PostToolUse": [{ "command": "\(command) PostToolUse" }],
            "PermissionRequest": [{ "command": "\(command) PermissionRequest" }],
            "Stop": [{ "command": "\(command) Stop" }],
            "SessionEnd": [{ "command": "\(command) SessionEnd" }]
          }
        }
        """
    }

    static var quickCommands: String {
        return """
        \(cliCommandPrefix) play working
        \(cliCommandPrefix) play attention
        \(cliCommandPrefix) play permission
        \(cliCommandPrefix) play idle
        \(cliCommandPrefix) status
        """
    }

    private static func shellEscaped(_ path: String) -> String {
        guard path.contains(where: { $0.isWhitespace || $0 == "'" }) else {
            return path
        }
        return "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
