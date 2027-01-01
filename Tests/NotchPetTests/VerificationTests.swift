import EventBridge
import Foundation
import HookReplies
import SessionState
import Testing
import Usage
@testable import NotchPet

@MainActor
struct VerificationTests {
    private static let suite = "local.notchpet.verify.unit-test"

    private func withFolder(mode: Int = 0o700, _ body: (String) throws -> Void) throws {
        let path = "/private/tmp/bunlet-verify-\(UUID().uuidString.prefix(8))"
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: mode])
        defer { try? FileManager.default.removeItem(atPath: path) }
        try body(path)
    }

    @Test func isolatedCopyKeepsEverythingInsideItsFolder() throws {
        try withFolder { path in
            let environment = try VerificationFolder(path: path, suite: Self.suite).environment
            #expect(!environment.usesPersonalSetup)
            #expect(environment.endpoint.directory == path + "/socket")
            #expect(environment.endpoint.directory != BridgeEndpoint.standard.directory)
            #expect(environment.support?.path == path + "/support")
            #expect(environment.tokenStore.path.hasPrefix(path + "/"))
            #expect(environment.tokenFolders.isEmpty)
            #expect(environment.defaults !== UserDefaults.standard)
            defer { environment.defaults.removePersistentDomain(forName: Self.suite) }
            // Consent for the fictional question must not reach another set of preferences in this process.
            let key = "agents.codex.answerQuestions"
            #expect(environment.defaults.bool(forKey: key))
            let other = try #require(UserDefaults(suiteName: "bunlet-other-\(UUID().uuidString)"))
            #expect(other.object(forKey: key) == nil)
        }
    }

    @Test func refusesFoldersThatAreMissingSharedOrOutsideTemporaryStorage() throws {
        for path in [NSHomeDirectory(), "relative", "/private/tmp", "/private/tmp/../../Users"] {
            #expect(throws: VerificationFolder.Refusal.path) { try VerificationFolder(path: path, suite: Self.suite) }
        }
        #expect(throws: VerificationFolder.Refusal.access) {
            try VerificationFolder(path: "/private/tmp/bunlet-verify-missing", suite: Self.suite)
        }
        try withFolder(mode: 0o755) { path in
            #expect(throws: VerificationFolder.Refusal.access) { try VerificationFolder(path: path, suite: Self.suite) }
        }
        try withFolder { path in
            let link = path + "-link"
            try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: path)
            defer { try? FileManager.default.removeItem(atPath: link) }
            #expect(throws: VerificationFolder.Refusal.access) { try VerificationFolder(path: link, suite: Self.suite) }
        }
    }

    @Test(arguments: [nil, "local.notchpet.dev", "local.notchpet.verify."])
    func refusesPersonalPreferences(suite: String?) throws {
        try withFolder { path in
            #expect(throws: VerificationFolder.Refusal.preferences) { try VerificationFolder(path: path, suite: suite) }
        }
    }

    @Test func aDisabledHotKeyCenterTakesNoShortcut() {
        let center = HotKeyCenter()
        center.isEnabled = false
        #expect(!center.register(.controlI) {})
    }

    @Test(arguments: [true, false])
    func onlyAnIslandThatFollowsTheMouseClosesOnAnOutsidePress(followsMouse: Bool) throws {
        let suite = "bunlet-outside-press-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let island = NotchPanelController(sessionStore: SessionStore(), usageStore: UsageStore(),
                                          features: FeatureSettingsModel(apply: { installed, _ in installed }),
                                          onOpenFeatures: {}, settings: BunletSettings(defaults: defaults))
        island.followsMouse = followsMouse
        // The window stays hidden, so the real pointer is never inside the island.
        island.state.setExpanded(true)
        island.pressedOutsideIfNeeded()
        #expect(island.state.expanded != followsMouse)
    }

    @Test func commandsChangeTheReportAndRejectBadInput() throws {
        let state = NotchWindowState()
        let actions = ActionStore()
        let sessions = SessionStore()
        func report() -> IslandReport { IslandReport(state: state, actions: actions, sessions: sessions) }
        func run(_ json: String) throws {
            try JSONDecoder().decode(IslandCommand.self, from: Data(json.utf8))
                .perform(state: state, actions: nil, setExpanded: { state.setExpanded($0) }, capture: {}, quit: {})
        }
        #expect(throws: IslandCommand.Failure.closed) { try run(#"{"id":1,"action":"page","page":"tokens"}"#) }
        state.reducePageMotion = true
        try run(#"{"id":2,"action":"open"}"#)
        #expect(report().expanded && report().page == "sessions")
        for page in ["tokens", "system", "awake"] {
            try run(#"{"id":3,"action":"page","page":"\#(page)"}"#)
            #expect(report().page == page && !report().moving)
        }
        #expect(throws: IslandCommand.Failure.page) { try run(#"{"id":4,"action":"page","page":"settings"}"#) }
        #expect(throws: IslandCommand.Failure.question) { try run(#"{"id":5,"action":"question"}"#) }
        #expect(throws: IslandCommand.Failure.question) { try run(#"{"id":6,"action":"answer","option":0}"#) }
        #expect(throws: DecodingError.self) { try run(#"{"id":7,"action":"approve"}"#) }
        try run(#"{"id":8,"action":"close"}"#)
        #expect(!report().expanded)
    }
}
