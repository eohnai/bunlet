import AppKit

final class ActionNotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    var previous: NSRunningApplication?

    weak var islandState: NotchWindowState?

    override func sendEvent(_ event: NSEvent) {
        if event.type == .scrollWheel, islandState?.scroll(event) == true { return }
        super.sendEvent(event)
    }

    func requestInput() {
        if NSWorkspace.shared.frontmostApplication?.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            previous = NSWorkspace.shared.frontmostApplication
        }
        // Incoming observations never call this method.
        NSApplication.shared.activate(ignoringOtherApps: true)
        makeKeyAndOrderFront(nil)
    }

    func endInput(restore: Bool) {
        let ownedFocus = isKeyWindow && NSWorkspace.shared.frontmostApplication?.processIdentifier == ProcessInfo.processInfo.processIdentifier
        let previous = self.previous
        self.previous = nil
        resignKey()
        if restore, ownedFocus, let previous, !previous.isTerminated {
            _ = previous.activate(options: [])
        }
    }
}
