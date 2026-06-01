import AiSignalLightCore
import AiSignalLightAppSupport
import Combine
import Foundation

enum IndicatorLayoutMode: String, CaseIterable, Identifiable {
    case horizontal
    case vertical

    var id: String { rawValue }
}

struct IndicatorLight: Identifiable, Equatable {
    let id: String
    let title: String
    let signal: SignalKind
    let updatedAt: TimeInterval
    let workingDirectory: String?
}

@MainActor
final class SignalStore: ObservableObject {
    static let shared = SignalStore()

    @Published private(set) var document: SignalDocument
    @Published var lastError: LocalizedAppMessage?

    @Published var barWidth: Double {
        didSet { defaults.set(barWidth, forKey: DefaultsKeys.barWidth) }
    }

    @Published var barHeight: Double {
        didSet { defaults.set(barHeight, forKey: DefaultsKeys.barHeight) }
    }

    @Published var verticalGap: Double {
        didSet { defaults.set(verticalGap, forKey: DefaultsKeys.verticalGap) }
    }

    @Published var opacity: Double {
        didSet { defaults.set(opacity, forKey: DefaultsKeys.opacity) }
    }

    @Published var layoutMode: IndicatorLayoutMode {
        didSet { defaults.set(layoutMode.rawValue, forKey: DefaultsKeys.layoutMode) }
    }

    @Published private(set) var codexHookStatus: HookInstallationStatus
    @Published private(set) var claudeHookStatus: HookInstallationStatus
    @Published var hookStatusMessage: LocalizedAppMessage?

    private let defaults: UserDefaults
    private let stateStore: SignalStateStore
    private let hookAccessStore: HookConfigurationAccessStore
    private var timer: Timer?

    var currentSignal: SignalKind {
        document.signal.displaySignal
    }

    var indicatorLights: [IndicatorLight] {
        if document.sessions.isEmpty {
            return [
                IndicatorLight(
                    id: "manual",
                    title: Self.manualSessionTitle,
                    signal: document.signal.displaySignal,
                    updatedAt: document.updatedAt,
                    workingDirectory: nil
                )
            ]
        }

        return document.sessions
            .map { key, record in
                let workingDirectory = record.resolvedWorkingDirectory(sessionKey: key)
                return IndicatorLight(
                    id: key,
                    title: SessionDisplayTitleResolver.title(
                        sessionKey: key,
                        workingDirectory: workingDirectory
                    ),
                    signal: record.signal.displaySignal,
                    updatedAt: record.updatedAt,
                    workingDirectory: workingDirectory
                )
            }
            .sorted { lhs, rhs in
                if lhs.title == rhs.title {
                    return lhs.id < rhs.id
                }
                return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
            }
    }

    var stateFilePath: String {
        stateStore.stateFile.path
    }

    init(
        defaults: UserDefaults = .standard,
        stateStore: SignalStateStore = SignalStateStore(),
        hookAccessStore: HookConfigurationAccessStore? = nil
    ) {
        self.defaults = defaults
        self.stateStore = stateStore
        self.hookAccessStore = hookAccessStore ?? HookConfigurationAccessStore(defaults: defaults)
        self.document = stateStore.read()
        self.barWidth = defaults.double(forKey: DefaultsKeys.barWidth, fallback: 210)
        self.barHeight = defaults.double(forKey: DefaultsKeys.barHeight, fallback: 8)
        self.verticalGap = defaults.double(forKey: DefaultsKeys.verticalGap, fallback: 2)
        self.opacity = defaults.double(forKey: DefaultsKeys.opacity, fallback: 0.96)
        self.layoutMode = IndicatorLayoutMode(
            rawValue: defaults.string(forKey: DefaultsKeys.layoutMode) ?? ""
        ) ?? .horizontal
        self.codexHookStatus = self.hookAccessStore.status(for: .codex, commandPrefix: RuntimeInfo.cliCommandPrefix)
        self.claudeHookStatus = self.hookAccessStore.status(for: .claude, commandPrefix: RuntimeInfo.cliCommandPrefix)
    }

    func start() {
        reload()
        guard timer == nil else { return }

        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.reload()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func reload() {
        let next = stateStore.read()
        if next != document {
            document = next
        }
        refreshHookStatus()
    }

    func setSignal(_ signal: SignalKind) {
        do {
            document = try stateStore.setSignal(signal, source: "app")
            lastError = nil
        } catch {
            lastError = LocalizedAppMessage.error(error)
        }
    }

    func clearSessions() {
        do {
            document = try stateStore.clearSessions(source: "app")
            lastError = nil
        } catch {
            lastError = LocalizedAppMessage.error(error)
        }
    }

    func resetGeometry() {
        barWidth = 210
        barHeight = 8
        verticalGap = 2
        opacity = 0.96
        layoutMode = .horizontal
    }

    func refreshHookStatus() {
        codexHookStatus = hookAccessStore.status(for: .codex, commandPrefix: RuntimeInfo.cliCommandPrefix)
        claudeHookStatus = hookAccessStore.status(for: .claude, commandPrefix: RuntimeInfo.cliCommandPrefix)
    }

    func installCodexHook() {
        performHookMutation(successMessage: .key("hook.message.codexInstalledReviewRequired")) {
            codexHookStatus = try hookAccessStore.install(
                provider: .codex,
                commandPrefix: RuntimeInfo.cliCommandPrefix,
                localization: LocalizationStore.shared
            )
        }
    }

    func removeCodexHook() {
        performHookMutation(successMessage: .key("hook.message.codexRemoved")) {
            codexHookStatus = try hookAccessStore.remove(
                provider: .codex,
                commandPrefix: RuntimeInfo.cliCommandPrefix,
                localization: LocalizationStore.shared
            )
        }
    }

    func installClaudeHook() {
        performHookMutation(successMessage: .key("hook.message.claudeInstalled")) {
            claudeHookStatus = try hookAccessStore.install(
                provider: .claude,
                commandPrefix: RuntimeInfo.cliCommandPrefix,
                localization: LocalizationStore.shared
            )
        }
    }

    func removeClaudeHook() {
        performHookMutation(successMessage: .key("hook.message.claudeRemoved")) {
            claudeHookStatus = try hookAccessStore.remove(
                provider: .claude,
                commandPrefix: RuntimeInfo.cliCommandPrefix,
                localization: LocalizationStore.shared
            )
        }
    }

    private func performHookMutation(successMessage: LocalizedAppMessage, _ mutation: () throws -> Void) {
        do {
            try mutation()
            refreshHookStatus()
            hookStatusMessage = successMessage
            lastError = nil
        } catch {
            lastError = LocalizedAppMessage.error(error)
            hookStatusMessage = nil
        }
    }

    private static var manualSessionTitle: String {
        "session:manual"
    }

}

private enum DefaultsKeys {
    static let barWidth = "indicator.barWidth"
    static let barHeight = "indicator.barHeight"
    static let verticalGap = "indicator.verticalGap"
    static let opacity = "indicator.opacity"
    static let layoutMode = "indicator.layoutMode"
}

private extension UserDefaults {
    func double(forKey key: String, fallback: Double) -> Double {
        object(forKey: key) == nil ? fallback : double(forKey: key)
    }
}
