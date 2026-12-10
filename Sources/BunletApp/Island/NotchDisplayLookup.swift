import AppKit

/// Display lookup and cutout measurements for the notch panel.
/// Reads only window bounds via CoreGraphics, never window names or contents.
@MainActor
enum NotchDisplayLookup {
    static func identifier(_ screen: NSScreen) -> UInt32? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    /// Main display is the menu-bar screen. Automatic follows the screen holding the active app's front window.
    static func preferredScreen(mode: BunletSettings.IslandDisplay, previousDisplayID: UInt32?) -> NSScreen? {
        let screens = NSScreen.screens
        if mode == .automatic, let screen = activeAppScreen(screens) { return screen }
        let previous = previousDisplayID.flatMap { wanted in screens.first(where: { identifier($0) == wanted }) }
        return screens.first ?? previous ?? NSScreen.main
    }

    static func cutoutWidth(_ screen: NSScreen) -> CGFloat {
        guard let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea else { return 0 }
        return max(0, right.minX - left.maxX)
    }

    /// A fullscreen app's window covers its whole screen.
    static func frontAppIsFullscreen(on screen: NSScreen) -> Bool {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              pid != ProcessInfo.processInfo.processIdentifier,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]], let primary = NSScreen.screens.first else { return false }
        return windows.contains { window in
            guard (window[kCGWindowOwnerPID as String] as? pid_t) == pid,
                  (window[kCGWindowLayer as String] as? Int) == 0,
                  let bounds = window[kCGWindowBounds as String] as? [String: CGFloat] else { return false }
            let frame = CGRect(x: bounds["X"] ?? 0, y: primary.frame.maxY - (bounds["Y"] ?? 0) - (bounds["Height"] ?? 0),
                               width: bounds["Width"] ?? 0, height: bounds["Height"] ?? 0)
            return frame.equalTo(screen.frame)
        }
    }

    private static func activeAppScreen(_ screens: [NSScreen]) -> NSScreen? {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]],
              let front = windows.first(where: {
                  ($0[kCGWindowOwnerPID as String] as? pid_t) == pid && ($0[kCGWindowLayer as String] as? Int) == 0
              }),
              let bounds = front[kCGWindowBounds as String] as? [String: CGFloat],
              let primary = screens.first else { return nil }
        let center = CGPoint(x: (bounds["X"] ?? 0) + (bounds["Width"] ?? 0) / 2,
                             y: primary.frame.maxY - (bounds["Y"] ?? 0) - (bounds["Height"] ?? 0) / 2)
        return screens.first { $0.frame.contains(center) }
    }
}
