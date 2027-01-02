import AppKit
import EventBridge
import SwiftUI
import Testing
@testable import HookReplies
@testable import NotchPet
@testable import SessionState

/// Where things sit in an approval row. Fictional data only.
@MainActor
struct ApprovalRowLayoutTests {
    private static let width: CGFloat = 692

    @Test func everyApprovalButtonHasTheSameHeight() {
        func height(_ kind: IslandButtonStyle.Kind, _ label: some View) -> CGFloat {
            NSHostingView(rootView: Button {} label: { label }.buttonStyle(IslandButtonStyle(kind: kind))).fittingSize.height
        }
        let allow = height(.allow, Text("Allow once"))
        #expect(height(.allowAlways, Text("Always allow")) == allow)
        #expect(height(.deny, Text("Deny")) == allow)
        #expect(height(.jump, Label("Open", systemImage: "arrow.up.forward.app").labelStyle(.iconOnly)) == allow)
    }

    /// The gap between two requests is twice the gap inside one, so they do not read as one list.
    @Test func requestsSitFurtherApartThanTheirOwnParts() throws {
        let one = try approvals(1), two = try approvals(2)
        let controller = LocalActionController(store: one.store, sessions: SessionStore())
        let action = try #require(one.store.snapshots.first)
        let request = NSHostingView(rootView: LocalActionView(snapshot: action, controller: controller)
            .frame(width: 600)).fittingSize.height
        let button = NSHostingView(rootView: Button("Deny") {}.buttonStyle(IslandButtonStyle(kind: .deny))).fittingSize.height
        let command = NSHostingView(rootView: Text(verbatim: "$ ls").font(BunletFont.label.monospaced())).fittingSize.height
        #expect(request == command + 6 + button)
        #expect(row(two).fittingSize.height - row(one).fittingSize.height == 12 + request)
    }

    /// A centered rabbit moves down as requests make the row taller.
    @Test func theRabbitStaysLevelWithTheHeadline() throws {
        let one = try rabbitCenter(row(approvals(1))), two = try rabbitCenter(row(approvals(2)))
        #expect(one == two)
        // The headline is 20 points tall, below 10 points of padding.
        #expect(abs(one - 20) <= 2)
    }

    /// Stretched buttons put Deny far from the command, near the trash button.
    @Test func buttonsFitTheirLabelsOnTheLeft() throws {
        let host = try row(approvals(1))
        let allow = NSHostingView(rootView: Button("Allow once") {}.buttonStyle(IslandButtonStyle(kind: .allow))).fittingSize
        let (bitmap, scale) = try draw(host)
        // Three points into the button, above its text. The row ends 10 points below the buttons.
        let y = Int((host.bounds.height - 10 - allow.height + 3) * scale)
        let bright = (0..<bitmap.pixelsWide).filter { isBright(bitmap, x: $0, y: y) }
        let left = try #require(bright.first), right = try #require(bright.last)
        #expect(abs(CGFloat(left) / scale - 50) <= 2)
        #expect(abs(CGFloat(right + 1 - left) / scale - allow.width) <= 2)
    }

    private func approvals(_ count: Int) throws -> (session: SessionSnapshot, store: ActionStore) {
        let requests = (0..<count).map {
            SessionRequest(eventID: "event-\($0)", turnID: "turn", toolUseID: "call-\($0)", toolName: "Bash", kind: .approvalNeeded)
        }
        let session = SessionRowTests.session("a", kind: .approvalNeeded, pending: requests)
        let store = ActionStore()
        for request in requests {
            let offer = ActionOffer(version: 1, id: UUID(), provider: .claude, sessionID: "a", turnID: "turn",
                                    toolUseID: request.toolUseID, toolName: "Bash", kind: .permission, capturedAtMs: 1_000,
                                    input: Data(#"{"command":"git push origin main"}"#.utf8), questions: [])
            try #require(store.receive(offer, link: UUID(), nowMs: 1_000, nowNs: 1_000))
        }
        _ = store.reconcile(sessions: [session], providers: [.claude], nowNs: 1_000)
        try #require(SessionRowActions(session: session, offers: store.snapshots).approvals.count == count)
        return (session, store)
    }

    private func row(_ shown: (session: SessionSnapshot, store: ActionStore)) -> NSHostingView<some View> {
        let card = NotchSessionCard(snapshot: shown.session,
                                    presentation: NotchPresentation.card(for: shown.session, among: [shown.session]),
                                    nowMs: 7_000, isActive: false, detailsOpen: false, animates: false, onJump: {}, onRemove: {},
                                    onToggleDetails: {},
                                    actions: LocalActionController(store: shown.store, sessions: SessionStore()))
        return NSHostingView(rootView: card.frame(width: Self.width).background(.black))
    }

    /// The middle of the bright pixels in the icon column, in points from the top of the row.
    private func rabbitCenter(_ host: NSHostingView<some View>) throws -> CGFloat {
        let (bitmap, scale) = try draw(host)
        let rows = (0..<bitmap.pixelsHigh).filter { y in
            (Int(12 * scale)..<Int(38 * scale)).contains { isBright(bitmap, x: $0, y: y) }
        }
        let top = try #require(rows.first), bottom = try #require(rows.last)
        return CGFloat(top + bottom + 1) / 2 / scale
    }

    private func isBright(_ bitmap: NSBitmapImageRep, x: Int, y: Int) -> Bool {
        (bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB)?.redComponent ?? 0) > 0.6
    }

    private func draw(_ host: NSHostingView<some View>) throws -> (NSBitmapImageRep, CGFloat) {
        _ = NSApplication.shared
        host.frame = CGRect(origin: .zero, size: CGSize(width: Self.width, height: host.fittingSize.height))
        host.layoutSubtreeIfNeeded()
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        return (bitmap, CGFloat(bitmap.pixelsHigh) / host.bounds.height)
    }
}
