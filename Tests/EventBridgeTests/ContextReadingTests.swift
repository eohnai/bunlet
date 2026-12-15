import EventBridge
import Foundation
import Testing

struct ContextReadingTests {
    @Test(arguments: ["0", "100", "-1", "101", "true", "null", "42.5", #""23""#])
    func onlyWholePercentagesCrossTheBridge(_ value: String) throws {
        let raw = Data(#"{"session_id":"s","hook_event_name":"Stop","context_window":{"remaining_percentage":\#(value),"extra":"private-marker"}}"#.utf8)
        let frame = try ClaudeEventAdapter.project(rawHook: raw).frame()
        let reading = try HookEnvelopeV1.decode(frame: frame).contextRemainingPercent
        #expect(reading == (value == "0" || value == "100" ? Int(value) : nil))
        #expect(!String(decoding: frame, as: UTF8.self).contains("private-marker"))
    }

    @Test(arguments: ["-1", "101", "true", "null", "42.5", #""23""#])
    func malformedWireReadingIsRejected(_ value: String) throws {
        let frame = Data(#"{"version":1,"agent":"claude","session_id":"s","hook_event_name":"Stop","observed_at_ms":1,"event_id":"00000000-0000-0000-0000-000000000001","context_remaining_percent":\#(value)}"#.utf8) + Data([10])
        #expect(throws: BridgeError.self) { try HookEnvelopeV1.decode(frame: frame) }
    }
}
