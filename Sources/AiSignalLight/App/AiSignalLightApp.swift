import SwiftUI

@main
struct AiSignalLightApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = SignalStore.shared
    @StateObject private var localization = LocalizationStore.shared

    var body: some Scene {
        MenuBarExtra(localization.t("app.menuTitle"), systemImage: menuBarSymbol) {
            SettingsPopoverView(store: store)
                .frame(width: SettingsPopoverView.preferredSize.width)
                .padding(4)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsPopoverView(store: store)
                .frame(width: SettingsPopoverView.preferredSize.width)
                .padding(4)
        }
    }

    private var menuBarSymbol: String {
        switch store.currentSignal {
        case .permission, .blocked:
            return "exclamationmark.triangle.fill"
        case .attention, .done:
            return "bell.badge.fill"
        case .working:
            return "progress.indicator"
        case .off:
            return "lightswitch.off"
        default:
            return "light.beacon.max.fill"
        }
    }
}
