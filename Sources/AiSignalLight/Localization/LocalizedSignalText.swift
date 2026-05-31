import AiSignalLightCore
import Foundation

extension SignalKind {
    func localizedDisplayName(using localization: LocalizationStore) -> String {
        localization.t("signal.\(rawValue).name")
    }

    func localizedSummary(using localization: LocalizationStore) -> String {
        localization.t("signal.\(rawValue).summary")
    }

    func localizedHumanAction(using localization: LocalizationStore) -> String {
        localization.t("signal.\(displaySignal.rawValue).action")
    }
}

extension IndicatorLayoutMode {
    func localizedDisplayName(using localization: LocalizationStore) -> String {
        switch self {
        case .horizontal:
            return localization.t("settings.layout.horizontal")
        case .vertical:
            return localization.t("settings.layout.vertical")
        }
    }
}

extension IndicatorLight {
    func localizedTitle(using localization: LocalizationStore) -> String {
        switch title {
        case "session:manual":
            return localization.t("session.manual")
        case "session:untitled":
            return localization.t("session.untitled")
        default:
            return title
        }
    }

    func accessibilityLabel(using localization: LocalizationStore) -> String {
        localization.t(
            "indicator.accessibility",
            localizedTitle(using: localization),
            signal.localizedDisplayName(using: localization),
            signal.localizedHumanAction(using: localization)
        )
    }
}

extension HookInstallationStatus {
    func localizedDetail(using localization: LocalizationStore) -> String {
        switch connectionState {
        case .installed:
            return localization.t("hook.status.installed")
        case .codexFeatureDisabled:
            return localization.t("hook.status.codexFeatureDisabled")
        case .notInstalled:
            return localization.t("hook.status.notInstalled")
        }
    }
}
