import AiSignalLightCore
import Foundation

enum WorkingTraceAnimation {
    static let cycleDuration: TimeInterval = 1.2
    static let inactiveIntensity = 0.08

    private static let lamps: [SignalKind] = [.permission, .attention, .idle]

    static func intensity(for lamp: SignalKind, at date: Date) -> Double {
        intensity(for: lamp, seconds: date.timeIntervalSinceReferenceDate)
    }

    static func intensity(for lamp: SignalKind, seconds: TimeInterval) -> Double {
        guard let index = lamps.firstIndex(of: lamp) else {
            return inactiveIntensity
        }

        let position = tracePosition(seconds: seconds)
        let activeIndex = Int(position) % lamps.count
        let previousIndex = (activeIndex + lamps.count - 1) % lamps.count
        let stepProgress = position - floor(position)

        if index == activeIndex {
            return 0.80 + 0.16 * smoothPulse(stepProgress)
        }

        if index == previousIndex {
            return 0.18 + 0.28 * (1.0 - stepProgress)
        }

        return inactiveIntensity
    }

    static func sweepProgress(at date: Date) -> Double {
        let position = tracePosition(seconds: date.timeIntervalSinceReferenceDate)
        return (position + 0.5) / Double(lamps.count)
    }

    private static func tracePosition(seconds: TimeInterval) -> Double {
        let progress = seconds.truncatingRemainder(dividingBy: cycleDuration) / cycleDuration
        return progress * Double(lamps.count)
    }

    private static func smoothPulse(_ progress: Double) -> Double {
        let clamped = min(1.0, max(0.0, progress))
        return 0.5 - 0.5 * cos(clamped * .pi * 2.0)
    }
}
