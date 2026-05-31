import AppKit

enum ScreenGeometry {
    static func targetScreen() -> NSScreen {
        let screens = NSScreen.screens
        if let notched = screens.max(by: { notchReserve(for: $0) < notchReserve(for: $1) }),
           notchReserve(for: notched) > 0 {
            return notched
        }
        guard let screen = NSScreen.main ?? screens.first else {
            preconditionFailure("没有可用显示器。")
        }
        return screen
    }

    static func overlayFrame(
        width: Double,
        height: Double,
        verticalGap: Double,
        layoutMode: IndicatorLayoutMode,
        lightCount: Int
    ) -> NSRect {
        let screen = targetScreen()
        let frame = screen.frame
        let reserve = max(notchReserve(for: screen), menuBarReserve(for: screen), 24)
        let count = max(lightCount, 1)
        let unitWidth = min(max(width, 108), 260)
        let unitHeight = min(max(height, 6), 18)
        let stackGap = stackGap(for: layoutMode, count: count)
        let desiredWidth: CGFloat
        let desiredHeight: CGFloat

        switch layoutMode {
        case .horizontal:
            desiredWidth = CGFloat(count) * unitWidth + CGFloat(count - 1) * stackGap
            desiredHeight = unitHeight
        case .vertical:
            desiredWidth = unitWidth
            desiredHeight = CGFloat(count) * unitHeight + CGFloat(count - 1) * stackGap
        }

        let safeWidth = min(max(desiredWidth, 120), frame.width * 0.82)
        let safeHeight = min(max(desiredHeight, unitHeight), max(18, frame.height - reserve - 36))
        let x = min(max(frame.midX - safeWidth / 2, frame.minX + 12), frame.maxX - safeWidth - 12)
        let y = frame.maxY - reserve - safeHeight - max(verticalGap, 0)

        return NSRect(x: x, y: y, width: safeWidth, height: safeHeight)
    }

    private static func stackGap(for layoutMode: IndicatorLayoutMode, count: Int) -> CGFloat {
        switch layoutMode {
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

    private static func notchReserve(for screen: NSScreen) -> CGFloat {
        screen.safeAreaInsets.top
    }

    private static func menuBarReserve(for screen: NSScreen) -> CGFloat {
        max(0, screen.frame.maxY - screen.visibleFrame.maxY)
    }
}
