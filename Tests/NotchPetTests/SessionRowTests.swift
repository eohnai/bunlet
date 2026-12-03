import AppKit
import EventBridge
import SwiftUI
import Testing
@testable import NotchPet

/// What a session row's headline shows. Fictional data only.
@MainActor
struct SessionRowTests {
    @Test(arguments: [Agent.codex, .claude])
    func badgeShowsTheBundledLogoBesideTheName(agent: Agent) {
        #expect(width(ProviderBadge(agent: agent)) > width(ProviderBadge(agent: agent, logo: nil)))
    }

    @Test func cursorBadgeStaysTextOnly() {
        #expect(width(ProviderBadge(agent: .cursor)) == width(ProviderBadge(agent: .cursor, logo: nil)))
    }

    private func width(_ view: some View) -> CGFloat { NSHostingView(rootView: view).fittingSize.width }
}
