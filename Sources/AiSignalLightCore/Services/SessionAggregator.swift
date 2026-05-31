import Foundation

public enum SessionAggregator {
    public static func prune(
        sessions: inout [String: SessionRecord],
        now: TimeInterval = Date().timeIntervalSince1970,
        ttl: TimeInterval = 86_400
    ) {
        sessions = sessions.filter { _, record in
            record.updatedAt > 0 && now - record.updatedAt <= ttl
        }
    }

    public static func aggregate(_ sessions: [String: SessionRecord]) -> SignalKind {
        let signals = sessions.values.map(\.signal)

        if signals.contains(where: \.isRedAlert) {
            return .permission
        }

        if signals.contains(where: \.isYellowAlert) {
            return .attention
        }

        if signals.contains(where: \.isWorking) {
            return .working
        }

        return .idle
    }
}
