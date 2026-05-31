import Foundation

public struct SessionRecord: Codable, Equatable, Sendable {
    public var signal: SignalKind
    public var updatedAt: TimeInterval
    public var eventName: String?
    public var message: String?
    public var workingDirectory: String?

    public init(
        signal: SignalKind,
        updatedAt: TimeInterval = Date().timeIntervalSince1970,
        eventName: String? = nil,
        message: String? = nil,
        workingDirectory: String? = nil
    ) {
        self.signal = signal
        self.updatedAt = updatedAt
        self.eventName = eventName
        self.message = message
        self.workingDirectory = workingDirectory
    }

    public func resolvedWorkingDirectory(sessionKey: String) -> String? {
        if let workingDirectory = Self.normalizedWorkingDirectory(workingDirectory) {
            return workingDirectory
        }
        return Self.workingDirectory(fromSessionKey: sessionKey)
    }

    public static func workingDirectory(fromSessionKey sessionKey: String) -> String? {
        guard sessionKey.hasPrefix("cwd:") else {
            return nil
        }
        return normalizedWorkingDirectory(String(sessionKey.dropFirst(4)))
    }

    public static func normalizedWorkingDirectory(_ value: String?) -> String? {
        guard let value else {
            return nil
        }

        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != "/" else {
            return nil
        }
        return trimmed
    }
}

public struct SignalDocument: Codable, Equatable, Sendable {
    public var version: Int
    public var signal: SignalKind
    public var sessions: [String: SessionRecord]
    public var updatedAt: TimeInterval
    public var source: String
    public var message: String?

    public init(
        version: Int = 1,
        signal: SignalKind = .idle,
        sessions: [String: SessionRecord] = [:],
        updatedAt: TimeInterval = Date().timeIntervalSince1970,
        source: String = "app",
        message: String? = nil
    ) {
        self.version = version
        self.signal = signal
        self.sessions = sessions
        self.updatedAt = updatedAt
        self.source = source
        self.message = message
    }

    public static var idle: SignalDocument {
        SignalDocument(signal: .idle, source: "default")
    }
}
