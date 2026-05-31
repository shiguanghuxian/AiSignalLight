import AiSignalLightCore
import SwiftUI

struct IndicatorBarView: View {
    @ObservedObject var store: SignalStore
    @ObservedObject private var localization = LocalizationStore.shared
    let onTap: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.055)) { timeline in
            Button(action: onTap) {
                GeometryReader { proxy in
                    let lights = store.indicatorLights
                    let gap = lightGap(count: lights.count)
                    if store.layoutMode == .horizontal {
                        HStack(spacing: gap) {
                            ForEach(lights) { light in
                                trafficLight(light, at: timeline.date)
                                    .frame(
                                        width: itemWidth(in: proxy.size.width, count: lights.count, gap: gap),
                                        height: proxy.size.height
                                    )
                            }
                        }
                    } else {
                        VStack(spacing: gap) {
                            ForEach(lights) { light in
                                trafficLight(light, at: timeline.date)
                                    .frame(
                                        width: proxy.size.width,
                                        height: itemHeight(in: proxy.size.height, count: lights.count, gap: gap)
                                    )
                            }
                        }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(helpText)
        }
    }

    private var segmentGap: Double {
        max(1, min(4, store.barHeight * 0.30))
    }

    private var helpText: String {
        let lights = store.indicatorLights
        if lights.count == 1, let light = lights.first {
            return light.accessibilityLabel(using: localization)
        }
        return lights.map { $0.accessibilityLabel(using: localization) }.joined(separator: "\n")
    }

    private func lightGap(count: Int) -> Double {
        switch store.layoutMode {
        case .horizontal:
            if count >= 16 { return 2 }
            if count >= 9 { return 4 }
            return 8
        case .vertical:
            if count >= 18 { return 1.5 }
            if count >= 9 { return 3 }
            return 6
        }
    }

    private func itemWidth(in totalWidth: Double, count: Int, gap: Double) -> Double {
        let count = max(count, 1)
        let available = max(1, totalWidth - Double(count - 1) * gap)
        return max(1, min(store.barWidth, available / Double(count)))
    }

    private func itemHeight(in totalHeight: Double, count: Int, gap: Double) -> Double {
        let count = max(count, 1)
        let available = max(1, totalHeight - Double(count - 1) * gap)
        return max(1, min(store.barHeight, available / Double(count)))
    }

    private func trafficLight(_ light: IndicatorLight, at date: Date) -> some View {
        ZStack {
            HStack(spacing: segmentGap) {
                segment(color: .signalRed, intensity: intensity(for: .permission, signal: light.signal, at: date))
                segment(color: .signalYellow, intensity: intensity(for: .attention, signal: light.signal, at: date))
                segment(color: .signalGreen, intensity: intensity(for: .idle, signal: light.signal, at: date))
            }
            .padding(.horizontal, 2)
            .padding(.vertical, 1.5)

            if light.signal.isWorking {
                sweepOverlay(for: light.signal, at: date)
            }
        }
        .background(
            Capsule(style: .continuous)
                .fill(.black.opacity(0.30 * store.opacity))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(borderGradient(for: light.signal, at: date), lineWidth: 0.85)
        )
        .shadow(color: glowColor(for: light.signal, at: date), radius: glowRadius(for: light.signal, at: date), x: 0, y: 0)
        .opacity(light.signal == .off ? 0.32 : store.opacity)
        .accessibilityLabel(light.accessibilityLabel(using: localization))
    }

    private func segment(color: Color, intensity: Double) -> some View {
        let baseOpacity = 0.10 + 0.90 * intensity

        return Capsule(style: .continuous)
            .fill(
                LinearGradient(
                    colors: [
                        color.opacity(baseOpacity),
                        color.opacity(max(0.08, baseOpacity * 0.82))
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(
                Capsule(style: .continuous)
                    .fill(.white.opacity(0.10 * intensity))
                    .blendMode(.screen)
            )
            .overlay(
                Capsule(style: .continuous)
                    .stroke(color.opacity(0.20 + 0.34 * intensity), lineWidth: 0.55)
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func sweepOverlay(for signal: SignalKind, at date: Date) -> some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let sweepWidth = min(30, max(14, width * 0.14))
            let x = sweepX(in: width, sweepWidth: sweepWidth, at: date)

            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                .clear,
                                .white.opacity(0.035),
                                .white.opacity(0.13),
                                .white.opacity(0.045),
                                .clear
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: sweepWidth)
                    .offset(x: x)
                    .blendMode(.screen)
            }
            .clipShape(Capsule(style: .continuous))
        }
        .opacity(signal.isWorking ? 1 : 0)
        .allowsHitTesting(false)
    }

    private func intensity(for lamp: SignalKind, signal: SignalKind, at date: Date) -> Double {
        let seconds = date.timeIntervalSinceReferenceDate

        switch signal.displaySignal {
        case .idle:
            return lamp == .idle ? 1.0 : 0.035
        case .working, .thinking, .toolDone:
            return WorkingTraceAnimation.intensity(for: lamp, seconds: seconds)
        case .attention, .done:
            return lamp == .attention ? blink(seconds: seconds) : 0.035
        case .permission, .blocked:
            return lamp == .permission ? blink(seconds: seconds) : 0.035
        case .off:
            return 0.0
        default:
            return 0.04
        }
    }

    private func blink(seconds: TimeInterval) -> Double {
        let phase = seconds.truncatingRemainder(dividingBy: 0.72)
        return phase < 0.36 ? 1.0 : 0.035
    }

    private func sweepX(in width: Double, sweepWidth: Double, at date: Date) -> Double {
        let progress = WorkingTraceAnimation.sweepProgress(at: date)
        return progress * width - sweepWidth * 0.5
    }

    private func borderGradient(for signal: SignalKind, at date: Date) -> LinearGradient {
        LinearGradient(
            colors: [
                glowColor(for: signal, at: date).opacity(0.58),
                .white.opacity(0.22),
                glowColor(for: signal, at: date).opacity(0.38)
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    private func glowColor(for signal: SignalKind, at date: Date) -> Color {
        switch signal.displaySignal {
        case .permission, .blocked:
            return .signalRed.opacity(0.32)
        case .attention, .done:
            return .signalYellow.opacity(0.30)
        case .working, .thinking, .toolDone:
            let phase = Int((date.timeIntervalSinceReferenceDate / (WorkingTraceAnimation.cycleDuration / 3.0)).rounded(.down)) % 3
            let colors: [Color] = [.signalRed, .signalYellow, .signalGreen]
            return colors[phase].opacity(0.20)
        case .idle:
            return .signalGreen.opacity(0.28)
        default:
            return .clear
        }
    }

    private func glowRadius(for signal: SignalKind, at date: Date) -> Double {
        if signal.isWorking {
            return 2.8
        }
        return signal == .off ? 0 : 2.8
    }
}
