import EventBridge
import Foundation
import Observation
import SessionState
import Testing
@testable import NotchPet

@Observable
private final class Model {
    var value = 0
}

@MainActor
struct ObservationLoopTests {
    private func settle() async throws {
        try await Task.sleep(for: .milliseconds(40))
    }

    @Test func sendsTheStartingValueThenEachSeparateChange() async throws {
        let model = Model()
        var seen: [Int] = []
        let loop = ObservationLoop({ model.value }) { seen.append($0) }
        defer { loop.cancel() }
        #expect(seen == [0])
        model.value = 1
        try await settle()
        // A second change fails if the loop did not re-arm after the first.
        model.value = 2
        try await settle()
        #expect(seen == [0, 1, 2])
    }

    @Test func skipsChangesThatLeaveTheValueEqual() async throws {
        let model = Model()
        var seen: [Bool] = []
        let loop = ObservationLoop({ model.value > 0 }) { seen.append($0) }
        defer { loop.cancel() }
        model.value = 1
        try await settle()
        model.value = 2
        try await settle()
        #expect(seen == [false, true])
    }

    @Test func staysSilentAfterCancel() async throws {
        let model = Model()
        var seen: [Int] = []
        let loop = ObservationLoop({ model.value }) { seen.append($0) }
        loop.cancel()
        model.value = 1
        try await settle()
        #expect(seen == [0])
    }

    @Test func shortcutInputsRefreshOnlyWhenTheVisibleCountCrossesTwo() async throws {
        let suite = "bunlet-shortcut-observation-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = BunletSettings(defaults: defaults)
        settings.setKey(.j, for: .switchSession)
        let sessions = SessionStore()
        let windowState = NotchWindowState()
        windowState.setExpanded(true)

        func apply(_ hook: String, to session: String) throws {
            let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
            let id = UUID().uuidString.lowercased()
            let frame = Data("""
            {"version":1,"event_id":"\(id)","agent":"codex","session_id":"\(session)","hook_event_name":"\(hook)","observed_at_ms":\(nowMs),"turn_id":"turn"}

            """.utf8)
            let event = try HookEnvelopeV1.decode(frame: frame)
            let observation = SessionObservationV1(envelope: event, receiptWallMs: nowMs,
                                                   receiptMonotonicNs: DispatchTime.now().uptimeNanoseconds)
            #expect(sessions.apply(observation) == .applied)
        }

        try apply("UserPromptSubmit", to: "one")
        var canSwitch: [Bool] = []
        let loop = NotchPanelController.observeShortcutInputs(settings: settings, actions: nil,
                                                              sessions: sessions, windowState: windowState) {
            canSwitch.append(settings.visibleSessions(sessions.sessions).count > 1)
        }
        defer { loop.cancel() }
        #expect(canSwitch == [false])

        try apply("UserPromptSubmit", to: "two")
        try await settle()
        #expect(canSwitch == [false, true])

        try apply("Stop", to: "one")
        try await settle()
        #expect(canSwitch == [false, true])

        let hidden = try #require(sessions.sessions.first { $0.key.sessionID == "two" })
        settings.removeFromList([hidden], current: sessions.sessions)
        try await settle()
        #expect(canSwitch == [false, true, false])
    }
}
