import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var overlayController: OverlayPanelController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let store = SignalStore.shared
        store.start()

        overlayController = OverlayPanelController(store: store)
        overlayController?.show()
    }

    func applicationWillTerminate(_ notification: Notification) {
        SignalStore.shared.stop()
    }
}
