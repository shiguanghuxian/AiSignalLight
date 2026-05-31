import AiSignalLightCore
import AiSignalLightAppSupport
import AppKit
import SwiftUI

struct SettingsPopoverView: View {
    @ObservedObject var store: SignalStore
    @ObservedObject private var localization = LocalizationStore.shared
    @State private var sessionFolderMessage: LocalizedAppMessage?
    private let sessionFolderAccessStore = SessionFolderAccessStore()

    static var preferredHeight: Double {
        let visibleHeight = NSScreen.main?.visibleFrame.height ?? 720
        return min(620, max(420, visibleHeight - 120))
    }

    static var preferredSize: NSSize {
        NSSize(width: 440, height: preferredHeight)
    }

    var body: some View {
        ZStack {
            TechBackdrop()

            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        header
                        languageControls
                        hookConnectionControls
                        sessionOverview
                        manualControls
                        geometryControls
                        errorView
                    }
                    .padding(16)
                }
                .scrollIndicators(.visible)

                footerControls
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(
                        Rectangle()
                            .fill(Color.panelInk.opacity(0.38))
                            .overlay(alignment: .top) {
                                Rectangle()
                                    .fill(Color.panelCyan.opacity(0.16))
                                    .frame(height: 0.7)
                            }
                    )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: Self.preferredHeight)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [.panelCyan.opacity(0.55), .white.opacity(0.16), .signalGreen.opacity(0.28)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .shadow(color: .panelCyan.opacity(0.18), radius: 24, x: 0, y: 10)
        .environment(\.colorScheme, .dark)
        .foregroundStyle(Color.white.opacity(0.92))
        .onAppear {
            store.refreshHookStatus()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                StatusGlyph(signal: store.currentSignal)
                    .frame(width: 46, height: 46)

                VStack(alignment: .leading, spacing: 3) {
                    Text("AI SIGNAL LIGHT")
                        .font(.caption.monospaced().weight(.semibold))
                        .foregroundStyle(Color.panelCyan)
                    Text(store.currentSignal.localizedDisplayName(using: localization))
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Color.white.opacity(0.96))
                    Text(store.currentSignal.localizedSummary(using: localization))
                        .font(.callout)
                        .foregroundStyle(Color.white.opacity(0.68))
                        .lineLimit(2)
                }

                Spacer()
            }

            SignalPreviewStrip(signal: store.currentSignal)
                .frame(height: 10)
        }
    }

    private var languageControls: some View {
        TechSection(title: localization.t("settings.language.title"), systemImage: "globe") {
            Picker("", selection: $localization.language) {
                ForEach(AppLanguage.allCases) { language in
                    Text(localization.t(language.localizationKey))
                        .tag(language)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
    }

    private var hookConnectionControls: some View {
        TechSection(title: localization.t("settings.connectAgent.title"), systemImage: "link") {
            VStack(spacing: 10) {
                HookProviderRow(
                    title: "Codex",
                    status: store.codexHookStatus,
                    installTitle: localization.t("common.install"),
                    removeTitle: localization.t("common.remove"),
                    installAction: store.installCodexHook,
                    removeAction: store.removeCodexHook
                )

                if store.codexHookStatus.connectionState != .notInstalled {
                    CodexReviewNotice(isConnected: store.codexHookStatus.isInstalled)
                }

                HookProviderRow(
                    title: "Claude Code",
                    status: store.claudeHookStatus,
                    installTitle: localization.t("common.install"),
                    removeTitle: localization.t("common.remove"),
                    installAction: store.installClaudeHook,
                    removeAction: store.removeClaudeHook
                )

                if let hookStatusMessage = store.hookStatusMessage {
                    Text(hookStatusMessage.text(using: localization))
                        .font(.caption.monospaced())
                        .foregroundStyle(Color.panelCyan)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private var manualControls: some View {
        TechSection(title: localization.t("settings.manualStatus.title"), systemImage: "slider.horizontal.3") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 116), spacing: 8)], spacing: 8) {
                ForEach(SignalKind.userSelectableSignals) { signal in
                    Button {
                        store.setSignal(signal)
                    } label: {
                        SignalModeButton(signal: signal, isActive: store.currentSignal == signal.displaySignal)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var sessionOverview: some View {
        TechSection(title: localization.t("settings.sessionLights.title"), systemImage: "rectangle.3.group") {
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(store.indicatorLights) { light in
                        SessionLightRow(
                            light: light,
                            isFolderAuthorized: sessionFolderAccessStore.hasStoredAuthorization(
                                for: light.workingDirectory
                            )
                        ) {
                            openSessionFolder(for: light)
                        }
                    }
                }
            }
            .scrollIndicators(.visible)
            .frame(maxHeight: sessionListHeight)

            if let sessionFolderMessage {
                Text(sessionFolderMessage.text(using: localization))
                    .font(.caption.monospaced())
                    .foregroundStyle(Color.panelCyan)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
        }
    }

    private var sessionListHeight: Double {
        let count = store.indicatorLights.count
        if count <= 2 { return Double(count * 42) }
        return min(172, Double(count * 42))
    }

    private func openSessionFolder(for light: IndicatorLight) {
        guard let path = light.workingDirectory else {
            sessionFolderMessage = .key("session.folder.noDirectory")
            return
        }

        let prompt = SessionFolderAccessPrompt(
            title: localization.t("session.folder.select.title"),
            message: localization.t("session.folder.select.message", path),
            prompt: localization.t("session.folder.select.prompt")
        )

        do {
            try sessionFolderAccessStore.openFolder(at: path, prompt: prompt)
            sessionFolderMessage = .format("session.folder.opened", path)
        } catch {
            sessionFolderMessage = LocalizedAppMessage.error(error)
        }
    }

    private var geometryControls: some View {
        TechSection(title: localization.t("settings.notchBar.title"), systemImage: "rectangle.topthird.inset.filled") {
            VStack(spacing: 9) {
                layoutModeRow
                sliderRow(localization.t("settings.width"), value: $store.barWidth, range: 120...300, suffix: "px")
                sliderRow(localization.t("settings.height"), value: $store.barHeight, range: 5...16, suffix: "px")
                sliderRow(localization.t("settings.edgeGap"), value: $store.verticalGap, range: 0...10, suffix: "px")
                sliderRow(localization.t("settings.brightness"), value: $store.opacity, range: 0.55...1, suffix: "")

                Button {
                    store.resetGeometry()
                } label: {
                    Label(localization.t("settings.resetDefaults"), systemImage: "arrow.counterclockwise")
                        .font(.caption.weight(.medium))
                }
                .buttonStyle(.borderless)
                .foregroundStyle(Color.panelCyan)
                .controlSize(.small)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var layoutModeRow: some View {
        HStack(spacing: 10) {
            Text(localization.t("settings.layout"))
                .font(.caption.monospaced().weight(.medium))
                .foregroundStyle(Color.white.opacity(0.70))
                .frame(width: 76, alignment: .leading)

            HStack(spacing: 8) {
                ForEach(IndicatorLayoutMode.allCases) { mode in
                    Button {
                        store.layoutMode = mode
                    } label: {
                        LayoutChoiceButton(
                            title: mode.localizedDisplayName(using: localization),
                            systemImage: mode == .horizontal ? "rectangle.split.3x1" : "rectangle.split.1x2",
                            isActive: store.layoutMode == mode
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer(minLength: 0)
        }
    }

    private var footerControls: some View {
        HStack(spacing: 10) {
            Button {
                store.clearSessions()
            } label: {
                Label(localization.t("settings.clearSessions"), systemImage: "xmark.circle")
            }

            Spacer()

            Button {
                NSApp.terminate(nil)
            } label: {
                Label(localization.t("settings.quit"), systemImage: "power")
            }
        }
        .font(.caption.weight(.medium))
        .buttonStyle(.borderless)
        .foregroundStyle(Color.white.opacity(0.72))
        .controlSize(.small)
    }

    @ViewBuilder
    private var errorView: some View {
        if let error = store.lastError {
            Text(error.text(using: localization))
                .font(.caption)
                .foregroundStyle(Color.signalRed)
                .textSelection(.enabled)
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.signalRed.opacity(0.10))
                )
        }
    }

    private func sliderRow(
        _ title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        suffix: String
    ) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.caption.monospaced().weight(.medium))
                .foregroundStyle(Color.white.opacity(0.70))
                .frame(width: 76, alignment: .leading)

            Slider(value: value, in: range)
                .tint(.panelCyan)

            Text(value.wrappedValue.formatted(.number.precision(.fractionLength(suffix.isEmpty ? 2 : 0))) + suffix)
                .font(.caption.monospacedDigit())
                .foregroundStyle(Color.panelCyan)
                .frame(width: 52, alignment: .trailing)
        }
    }
}

private struct TechBackdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    .panelInk.opacity(0.96),
                    Color(red: 0.025, green: 0.055, blue: 0.095).opacity(0.94),
                    Color(red: 0.065, green: 0.04, blue: 0.095).opacity(0.92)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Canvas { context, size in
                let spacing: CGFloat = 18
                var path = Path()
                var x: CGFloat = 0
                while x <= size.width {
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: size.height))
                    x += spacing
                }
                var y: CGFloat = 0
                while y <= size.height {
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: size.width, y: y))
                    y += spacing
                }
                context.stroke(path, with: .color(.panelCyan.opacity(0.07)), lineWidth: 0.5)
            }

            LinearGradient(
                colors: [.clear, .panelCyan.opacity(0.12), .clear],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .blendMode(.screen)
        }
    }
}

private struct TechSection<Content: View>: View {
    let title: String
    let systemImage: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.monospaced().weight(.semibold))
                .foregroundStyle(Color.panelCyan)

            content
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white.opacity(0.055))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.panelCyan.opacity(0.20), lineWidth: 0.8)
        )
    }
}

private struct SignalPreviewStrip: View {
    let signal: SignalKind

    var body: some View {
        if signal.isWorking {
            TimelineView(.periodic(from: .now, by: 0.055)) { timeline in
                strip(at: timeline.date)
            }
        } else {
            strip(at: .now)
        }
    }

    private func strip(at date: Date) -> some View {
        HStack(spacing: 5) {
            previewSegment(.signalRed, intensity: intensity(for: .permission, at: date))
            previewSegment(.signalYellow, intensity: intensity(for: .attention, at: date))
            previewSegment(.signalGreen, intensity: intensity(for: .idle, at: date))
        }
        .padding(3)
        .background(
            Capsule(style: .continuous)
                .fill(.black.opacity(0.24))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(.white.opacity(0.20), lineWidth: 0.6)
        )
    }

    private func previewSegment(_ color: Color, intensity: Double) -> some View {
        let active = intensity > 0.2

        return Capsule(style: .continuous)
            .fill(color.opacity(0.14 + 0.86 * intensity))
            .overlay(
                Capsule(style: .continuous)
                    .stroke(color.opacity(active ? 0.50 : 0.16), lineWidth: 0.45)
            )
            .frame(maxWidth: .infinity)
    }

    private func intensity(for lamp: SignalKind, at date: Date) -> Double {
        if signal.isWorking {
            return WorkingTraceAnimation.intensity(for: lamp, at: date)
        }

        switch lamp {
        case .permission:
            return signal.isRedAlert ? 1.0 : 0.0
        case .attention:
            return signal.isYellowAlert ? 1.0 : 0.0
        case .idle:
            return signal == .idle ? 1.0 : 0.0
        default:
            return 0.0
        }
    }
}

private struct SignalModeButton: View {
    let signal: SignalKind
    let isActive: Bool
    @ObservedObject private var localization = LocalizationStore.shared

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: iconName)
                .foregroundStyle(color)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 16)

            Text(signal.localizedDisplayName(using: localization))
                .font(.caption.weight(.medium))
                .foregroundStyle(Color.white.opacity(0.92))
                .lineLimit(1)
                .minimumScaleFactor(0.72)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isActive ? color.opacity(0.20) : Color.white.opacity(0.075))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .stroke(isActive ? color.opacity(0.62) : Color.white.opacity(0.10), lineWidth: 0.8)
        )
        .shadow(color: isActive ? color.opacity(0.35) : .clear, radius: 8, x: 0, y: 0)
    }

    private var iconName: String {
        switch signal.displaySignal {
        case .idle:
            return "circle.fill"
        case .working:
            return "arrow.triangle.2.circlepath"
        case .attention, .done:
            return "bell.fill"
        case .permission:
            return "lock.trianglebadge.exclamationmark.fill"
        case .blocked:
            return "xmark.octagon.fill"
        case .off:
            return "power"
        default:
            return "circle"
        }
    }

    private var color: Color {
        switch signal.displaySignal {
        case .idle:
            return .signalGreen
        case .working, .attention, .done:
            return .signalYellow
        case .permission, .blocked:
            return .signalRed
        default:
            return Color.white.opacity(0.62)
        }
    }
}

private struct LayoutChoiceButton: View {
    let title: String
    let systemImage: String
    let isActive: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
            Text(title)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(isActive ? Color.white : Color.white.opacity(0.68))
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(
            Capsule(style: .continuous)
                .fill(isActive ? Color.panelCyan.opacity(0.28) : Color.white.opacity(0.075))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(isActive ? Color.panelCyan.opacity(0.72) : Color.white.opacity(0.12), lineWidth: 0.8)
        )
        .shadow(color: isActive ? Color.panelCyan.opacity(0.30) : .clear, radius: 8)
    }
}

private struct SessionLightRow: View {
    let light: IndicatorLight
    let isFolderAuthorized: Bool
    let openFolder: () -> Void
    @ObservedObject private var localization = LocalizationStore.shared

    var body: some View {
        HStack(spacing: 10) {
            MiniTrafficLight(signal: light.signal)
                .frame(width: 58, height: 8)

            VStack(alignment: .leading, spacing: 2) {
                Text(light.localizedTitle(using: localization))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.white.opacity(0.92))
                    .lineLimit(1)
                Text(light.signal.localizedDisplayName(using: localization))
                    .font(.caption2.monospaced())
                    .foregroundStyle(statusColor.opacity(0.92))
            }

            Spacer()

            Button(action: openFolder) {
                Image(systemName: "folder")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .foregroundStyle(hasFolder ? Color.panelCyan : Color.white.opacity(0.24))
            .background(
                Circle()
                    .fill(hasFolder ? Color.panelCyan.opacity(0.13) : Color.white.opacity(0.055))
            )
            .overlay(
                Circle()
                    .stroke(hasFolder ? Color.panelCyan.opacity(0.34) : Color.white.opacity(0.10), lineWidth: 0.7)
            )
            .disabled(!hasFolder)
            .help(folderHelp)
        }
        .padding(.horizontal, 10)
        .frame(height: 34)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.white.opacity(0.065))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(statusColor.opacity(0.26), lineWidth: 0.7)
        )
    }

    private var hasFolder: Bool {
        light.workingDirectory != nil
    }

    private var folderHelp: String {
        guard light.workingDirectory != nil else {
            return localization.t("session.folder.noDirectory")
        }

        if isFolderAuthorized {
            return localization.t("session.folder.openInFinder")
        }

        return localization.t("session.folder.authorizeAndOpen")
    }

    private var statusColor: Color {
        switch light.signal.displaySignal {
        case .idle:
            return .signalGreen
        case .working, .attention, .done:
            return .signalYellow
        case .permission, .blocked:
            return .signalRed
        default:
            return Color.white.opacity(0.60)
        }
    }
}

private struct MiniTrafficLight: View {
    let signal: SignalKind

    var body: some View {
        if signal.isWorking {
            TimelineView(.periodic(from: .now, by: 0.055)) { timeline in
                strip(at: timeline.date)
            }
        } else {
            strip(at: .now)
        }
    }

    private func strip(at date: Date) -> some View {
        HStack(spacing: 3) {
            miniSegment(.signalRed, intensity: intensity(for: .permission, at: date))
            miniSegment(.signalYellow, intensity: intensity(for: .attention, at: date))
            miniSegment(.signalGreen, intensity: intensity(for: .idle, at: date))
        }
        .padding(2)
        .background(
            Capsule(style: .continuous)
                .fill(.black.opacity(0.26))
        )
    }

    private func miniSegment(_ color: Color, intensity: Double) -> some View {
        let active = intensity > 0.2

        return Capsule(style: .continuous)
            .fill(color.opacity(0.12 + 0.88 * intensity))
            .overlay(
                Capsule(style: .continuous)
                    .stroke(color.opacity(active ? 0.46 : 0.14), lineWidth: 0.4)
            )
            .frame(maxWidth: .infinity)
    }

    private func intensity(for lamp: SignalKind, at date: Date) -> Double {
        if signal.isWorking {
            return WorkingTraceAnimation.intensity(for: lamp, at: date)
        }

        switch lamp {
        case .permission:
            return signal.isRedAlert ? 1.0 : 0.0
        case .attention:
            return signal.isYellowAlert ? 1.0 : 0.0
        case .idle:
            return signal == .idle ? 1.0 : 0.0
        default:
            return 0.0
        }
    }
}

private struct StatusGlyph: View {
    let signal: SignalKind

    var body: some View {
        ZStack {
            Circle()
                .fill(color.opacity(0.18))
                .shadow(color: color.opacity(0.48), radius: 12, x: 0, y: 0)
            Circle()
                .stroke(color.opacity(0.72), lineWidth: 1.2)
            Image(systemName: icon)
                .foregroundStyle(color)
                .font(.system(size: 19, weight: .semibold))
        }
    }

    private var icon: String {
        switch signal.displaySignal {
        case .idle:
            return "checkmark"
        case .working:
            return "arrow.triangle.2.circlepath"
        case .attention, .done:
            return "bell.fill"
        case .permission, .blocked:
            return "exclamationmark"
        case .off:
            return "power"
        default:
            return "circle"
        }
    }

    private var color: Color {
        switch signal.displaySignal {
        case .idle:
            return .signalGreen
        case .working, .attention, .done:
            return .signalYellow
        case .permission, .blocked:
            return .signalRed
        default:
            return .secondary
        }
    }
}

private struct CodexReviewNotice: View {
    let isConnected: Bool
    @ObservedObject private var localization = LocalizationStore.shared

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: isConnected ? "checkmark.shield" : "exclamationmark.shield")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(iconColor)
                .frame(width: 18)
                .padding(.top, 1)

            Text(localization.t("hook.message.codexInstalledReviewRequired"))
                .font(.caption)
                .foregroundStyle(Color.white.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.panelCyan.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(iconColor.opacity(0.22), lineWidth: 0.8)
        )
    }

    private var iconColor: Color {
        isConnected ? .signalGreen : .signalYellow
    }
}

private struct HookProviderRow: View {
    let title: String
    let status: HookInstallationStatus
    let installTitle: String
    let removeTitle: String
    let installAction: () -> Void
    let removeAction: () -> Void
    @ObservedObject private var localization = LocalizationStore.shared

    var body: some View {
        HStack(spacing: 10) {
            StatusPill(isInstalled: status.isInstalled, detail: status.localizedDetail(using: localization))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(Color.white.opacity(0.94))
                Text(status.localizedDetail(using: localization))
                    .font(.caption.monospaced())
                    .foregroundStyle(status.isInstalled ? Color.signalGreen : Color.white.opacity(0.60))
                    .lineLimit(2)
            }

            Spacer()

            Button(action: installAction) {
                TechActionLabel(
                    title: installTitle,
                    systemImage: status.isInstalled ? "checkmark.circle" : "plus.circle",
                    color: .panelBlue,
                    isProminent: true
                )
            }
            .buttonStyle(.plain)
            .disabled(status.isInstalled)
            .opacity(status.isInstalled ? 0.48 : 1)

            Button(action: removeAction) {
                TechActionLabel(title: "", systemImage: "minus.circle", color: .white.opacity(0.72), isProminent: false)
            }
            .buttonStyle(.plain)
            .disabled(!status.isInstalled)
            .opacity(status.isInstalled ? 1 : 0.38)
            .help(removeTitle)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.white.opacity(0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(status.isInstalled ? Color.signalGreen.opacity(0.34) : Color.white.opacity(0.12), lineWidth: 0.8)
        )
    }
}

private struct StatusPill: View {
    let isInstalled: Bool
    let detail: String

    var body: some View {
        Image(systemName: isInstalled ? "checkmark.circle.fill" : "circle")
            .foregroundStyle(isInstalled ? Color.signalGreen : Color.white.opacity(0.62))
            .font(.system(size: 17, weight: .semibold))
            .shadow(color: isInstalled ? Color.signalGreen.opacity(0.55) : .clear, radius: 6)
            .help(detail)
    }
}

private struct TechActionLabel: View {
    let title: String
    let systemImage: String
    let color: Color
    let isProminent: Bool

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: systemImage)
            if !title.isEmpty {
                Text(title)
            }
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(isProminent ? Color.white : color)
        .padding(.horizontal, title.isEmpty ? 9 : 11)
        .frame(height: 24)
        .background(
            Capsule(style: .continuous)
                .fill(isProminent ? color.opacity(0.72) : Color.white.opacity(0.08))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(color.opacity(isProminent ? 0.55 : 0.22), lineWidth: 0.8)
        )
        .shadow(color: color.opacity(isProminent ? 0.28 : 0.0), radius: 8, x: 0, y: 0)
    }
}
