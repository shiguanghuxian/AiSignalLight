import AppKit
import Combine
import SwiftUI

@MainActor
final class OverlayPanelController {
    private let store: SignalStore
    private var panel: NSPanel?
    private var hostingView: NSHostingView<IndicatorBarView>?
    private var popover: NSPopover?
    private var cancellables: Set<AnyCancellable> = []

    init(store: SignalStore) {
        self.store = store
        createPanel()
        bind()
    }

    func show() {
        positionPanel()
        panel?.orderFrontRegardless()
    }

    private func createPanel() {
        let initialFrame = ScreenGeometry.overlayFrame(
            width: store.barWidth,
            height: store.barHeight,
            verticalGap: store.verticalGap,
            layoutMode: store.layoutMode,
            lightCount: store.indicatorLights.count
        )
        let panel = NSPanel(
            contentRect: initialFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = false
        panel.isMovableByWindowBackground = false

        let rootView = IndicatorBarView(store: store) { [weak self] in
            self?.togglePopover()
        }
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.frame = NSRect(origin: .zero, size: initialFrame.size)
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentView = hostingView

        self.panel = panel
        self.hostingView = hostingView
    }

    private func bind() {
        store.$barWidth
            .combineLatest(store.$barHeight, store.$verticalGap)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.positionPanel() }
            .store(in: &cancellables)

        store.$layoutMode
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.positionPanel() }
            .store(in: &cancellables)

        store.$document
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.positionPanel() }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.positionPanel() }
            .store(in: &cancellables)
    }

    private func positionPanel() {
        guard let panel else { return }
        let frame = ScreenGeometry.overlayFrame(
            width: store.barWidth,
            height: store.barHeight,
            verticalGap: store.verticalGap,
            layoutMode: store.layoutMode,
            lightCount: store.indicatorLights.count
        )
        panel.setFrame(frame, display: true, animate: false)
        hostingView?.frame = NSRect(origin: .zero, size: frame.size)
    }

    private func togglePopover() {
        guard let hostingView else { return }

        if popover?.isShown == true {
            popover?.performClose(nil)
            return
        }

        NSApp.activate(ignoringOtherApps: true)

        let popover = NSPopover()
        popover.behavior = .transient
        popover.contentSize = SettingsPopoverView.preferredSize
        popover.contentViewController = NSHostingController(
            rootView: SettingsPopoverView(store: store)
                .frame(width: SettingsPopoverView.preferredSize.width)
                .padding(4)
        )
        popover.show(relativeTo: hostingView.bounds, of: hostingView, preferredEdge: .maxY)
        self.popover = popover
    }
}
