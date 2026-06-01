import Foundation

public struct HookInput {
    public var eventName: String
    public var payload: [String: Any]

    public init(eventName: String, payload: [String: Any]) {
        self.eventName = eventName
        self.payload = payload
    }
}

public enum CodexHookMapper {
    public static let eventToSignal: [String: SignalKind] = [
        "SessionStart": .sessionStart,
        "UserPromptSubmit": .thinking,
        "PreToolUse": .working,
        "PostToolUse": .toolDone,
        "PostToolUseFailure": .blocked,
        "PreCompact": .working,
        "SubagentStart": .working,
        "SubagentStop": .toolDone,
        "PermissionRequest": .permission,
        "Notification": .attention,
        "Stop": .turnEnd,
        "SessionEnd": .sessionEnd
    ]

    private static let failureSignals: Set<String> = [
        "error",
        "failed",
        "failure",
        "exception"
    ]

    public static func readInput(
        argv: [String],
        stdinText: String,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> HookInput {
        var eventName = eventFromArguments(argv)
        var payload: [String: Any] = [:]

        let trimmed = stdinText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty,
           let data = trimmed.data(using: .utf8),
           let decoded = try? JSONSerialization.jsonObject(with: data),
           let object = decoded as? [String: Any] {
            payload = object
            eventName = eventName ?? eventFromPayload(object)
        } else if !trimmed.isEmpty {
            payload = ["raw": stdinText]
        }

        let fallback = environment["CODEX_HOOK_EVENT"]
            ?? environment["HOOK_EVENT"]
            ?? "Stop"

        return HookInput(eventName: eventName ?? fallback, payload: payload)
    }

    public static func chooseSignal(for input: HookInput) -> SignalKind {
        if let explicit = firstString(in: input.payload, keys: ["signal", "signal_name", "lamp_signal"]),
           let signal = SignalKind(loosely: explicit) {
            return signal
        }

        if let status = firstString(in: input.payload, keys: ["status", "state"]) {
            let normalized = status.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if let signal = SignalKind(loosely: normalized) {
                return signal
            }
            if failureSignals.contains(normalized) {
                return .blocked
            }
        }

        if structuredFailureMarker(in: input.payload) != nil {
            return .blocked
        }

        return eventToSignal[input.eventName]
            ?? eventToSignal[input.eventName.trimmingCharacters(in: .whitespacesAndNewlines)]
            ?? .attention
    }

    public static func sessionKey(
        for input: HookInput,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> String {
        let directKeys = [
            "session_id",
            "conversation_id",
            "thread_id",
            "chat_id",
            "codex_session_id"
        ]

        if let explicit = firstString(in: input.payload, keys: directKeys) {
            return explicit.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        if let nested = findNestedString(in: input.payload, keys: directKeys) {
            return nested
        }

        for key in ["CODEX_SESSION_ID", "CODEX_CONVERSATION_ID", "CODEX_THREAD_ID"] {
            if let value = environment[key],
               !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return value.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        let directoryKeys = ["cwd", "workspace", "workspace_dir", "project_dir"]
        if let cwd = firstString(in: input.payload, keys: directoryKeys) {
            return "cwd:\(cwd.trimmingCharacters(in: .whitespacesAndNewlines))"
        }

        if let cwd = findNestedString(in: input.payload, keys: directoryKeys) {
            return "cwd:\(cwd.trimmingCharacters(in: .whitespacesAndNewlines))"
        }

        return "global"
    }

    public static func workingDirectory(
        for input: HookInput,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        currentDirectory: String = FileManager.default.currentDirectoryPath
    ) -> String? {
        let directoryKeys = ["cwd", "workspace", "workspace_dir", "project_dir"]

        if let direct = firstString(in: input.payload, keys: directoryKeys),
           let normalized = normalizedDirectory(direct, relativeTo: currentDirectory) {
            return normalized
        }

        if let nested = findNestedString(in: input.payload, keys: directoryKeys),
           let normalized = normalizedDirectory(nested, relativeTo: currentDirectory) {
            return normalized
        }

        let fallback = currentDirectory.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? environment["PWD"]
            : currentDirectory
        return normalizedDirectory(fallback, relativeTo: nil)
    }

    public static func successStdoutData(for input: HookInput) -> Data? {
        switch input.eventName.trimmingCharacters(in: .whitespacesAndNewlines) {
        case "Stop", "SubagentStop":
            return Data("{\"continue\":true}\n".utf8)
        default:
            return nil
        }
    }

    private static func eventFromArguments(_ argv: [String]) -> String? {
        for (index, value) in argv.enumerated() {
            if (value == "--event" || value == "-e"), index + 1 < argv.count {
                return argv[index + 1]
            }
            if value.hasPrefix("--event=") {
                return String(value.dropFirst("--event=".count))
            }
        }

        if let first = argv.first, !first.hasPrefix("-") {
            return first
        }

        return nil
    }

    private static func eventFromPayload(_ payload: [String: Any]) -> String? {
        firstString(in: payload, keys: ["hook_event_name", "event_name", "event", "hook", "type"])
    }

    private static func firstString(in payload: [String: Any], keys: [String]) -> String? {
        for key in keys {
            if let value = payload[key] as? String,
               !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return value
            }
        }
        return nil
    }

    private static func normalizedDirectory(_ value: String?, relativeTo currentDirectory: String?) -> String? {
        guard let value else {
            return nil
        }

        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != "/" else {
            return nil
        }

        let path: String
        if trimmed.hasPrefix("/") {
            path = trimmed
        } else if let currentDirectory = SessionRecord.normalizedWorkingDirectory(currentDirectory) {
            path = URL(fileURLWithPath: currentDirectory, isDirectory: true)
                .appendingPathComponent(trimmed, isDirectory: true)
                .standardizedFileURL
                .path
        } else {
            path = trimmed
        }

        return SessionRecord.normalizedWorkingDirectory(
            URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL.path
        )
    }

    private static func findNestedString(in value: Any, keys: [String]) -> String? {
        if let object = value as? [String: Any] {
            if let direct = firstString(in: object, keys: keys) {
                return direct.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            for child in object.values {
                if let found = findNestedString(in: child, keys: keys) {
                    return found
                }
            }
        } else if let array = value as? [Any] {
            for child in array {
                if let found = findNestedString(in: child, keys: keys) {
                    return found
                }
            }
        }
        return nil
    }

    private static func structuredFailureMarker(in payload: [String: Any]) -> String? {
        findFailureMarker(
            in: payload,
            keys: [
                "error",
                "failure",
                "exception",
                "error_type",
                "error_message",
                "failure_reason",
                "exit_status",
                "tool_error"
            ]
        )
    }

    private static func findFailureMarker(in value: Any, keys: Set<String>) -> String? {
        if let object = value as? [String: Any] {
            for (key, child) in object {
                let normalizedKey = key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if failureSignals.contains(normalizedKey) || keys.contains(normalizedKey),
                   let marker = failureMarker(from: child) {
                    return marker
                }
                if let found = findFailureMarker(in: child, keys: keys) {
                    return found
                }
            }
        } else if let array = value as? [Any] {
            for child in array {
                if let found = findFailureMarker(in: child, keys: keys) {
                    return found
                }
            }
        }
        return nil
    }

    private static func failureMarker(from value: Any) -> String? {
        if let bool = value as? Bool {
            return bool ? "error" : nil
        }
        if value is NSNull {
            return nil
        }
        if let number = value as? NSNumber {
            return number.doubleValue == 0 ? nil : "failed"
        }
        if let string = value as? String {
            let normalized = string.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if normalized.isEmpty || ["0", "false", "no", "none", "null", "success", "ok"].contains(normalized) {
                return nil
            }
            if let marker = failureSignals.first(where: { normalized.contains($0) }) {
                return marker
            }
            return "error"
        }
        return "error"
    }
}
