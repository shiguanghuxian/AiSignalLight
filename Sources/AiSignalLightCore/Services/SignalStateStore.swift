import Darwin
import Foundation

public enum SignalStateStoreError: Error, CustomStringConvertible {
    case cannotOpenLock(String)
    case cannotEncode

    public var description: String {
        switch self {
        case .cannotOpenLock(let path):
            return "无法打开状态锁文件：\(path)"
        case .cannotEncode:
            return "无法编码状态文件。"
        }
    }
}

public final class SignalStateStore {
    public let stateFile: URL
    public let lockFile: URL

    private let decoder = JSONDecoder()
    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()

    public init(
        stateFile: URL = AppPaths.stateFile,
        lockFile: URL = AppPaths.lockFile
    ) {
        self.stateFile = stateFile
        self.lockFile = lockFile
    }

    public func read() -> SignalDocument {
        (try? withExclusiveLock { readUnlocked() }) ?? .idle
    }

    @discardableResult
    public func setSignal(
        _ signal: SignalKind,
        source: String = "manual",
        message: String? = nil
    ) throws -> SignalDocument {
        try withExclusiveLock {
            let document = SignalDocument(
                signal: signal.displaySignal,
                sessions: [:],
                updatedAt: Date().timeIntervalSince1970,
                source: source,
                message: message
            )
            try writeUnlocked(document)
            return document
        }
    }

    @discardableResult
    public func clearSessions(source: String = "manual") throws -> SignalDocument {
        try withExclusiveLock {
            let document = SignalDocument(signal: .idle, sessions: [:], source: source)
            try writeUnlocked(document)
            return document
        }
    }

    @discardableResult
    public func applySessionSignal(
        sessionKey: String,
        signal: SignalKind,
        eventName: String? = nil,
        message: String? = nil,
        workingDirectory: String? = nil,
        ttl: TimeInterval = 86_400
    ) throws -> SignalDocument {
        try withExclusiveLock {
            var document = readUnlocked()
            var sessions = document.sessions
            let now = Date().timeIntervalSince1970
            SessionAggregator.prune(sessions: &sessions, now: now, ttl: ttl)

            switch signal {
            case .sessionEnd, .off:
                sessions.removeValue(forKey: sessionKey)
            case .turnEnd:
                if sessions[sessionKey]?.signal.isRedAlert != true {
                    sessions.removeValue(forKey: sessionKey)
                }
            default:
                sessions[sessionKey] = SessionRecord(
                    signal: signal,
                    updatedAt: now,
                    eventName: eventName,
                    message: message,
                    workingDirectory: SessionRecord.normalizedWorkingDirectory(workingDirectory)
                )
            }

            let aggregate = SessionAggregator.aggregate(sessions)
            document.signal = aggregate
            document.sessions = sessions
            document.updatedAt = now
            document.source = "hook"
            document.message = message

            try writeUnlocked(document)
            return document
        }
    }

    private func readUnlocked() -> SignalDocument {
        guard let data = try? Data(contentsOf: stateFile),
              let document = try? decoder.decode(SignalDocument.self, from: data) else {
            return .idle
        }
        return document
    }

    private func writeUnlocked(_ document: SignalDocument) throws {
        try FileManager.default.createDirectory(
            at: stateFile.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let data = try encoder.encode(document)
        try data.write(to: stateFile, options: [.atomic])
    }

    private func withExclusiveLock<T>(_ body: () throws -> T) throws -> T {
        try FileManager.default.createDirectory(
            at: lockFile.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let descriptor = open(lockFile.path, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
        guard descriptor >= 0 else {
            throw SignalStateStoreError.cannotOpenLock(lockFile.path)
        }

        flock(descriptor, LOCK_EX)
        defer {
            flock(descriptor, LOCK_UN)
            close(descriptor)
        }

        return try body()
    }
}
