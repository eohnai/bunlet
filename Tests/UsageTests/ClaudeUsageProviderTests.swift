import Foundation
import Testing
@testable import Usage

struct ClaudeUsageProviderTests {
    private func answer(_ response: String, id: String = ClaudeUsageProvider.requestID) -> Data {
        Data(#"{"type":"control_response","response":{"subtype":"success","request_id":"\#(id)","response":\#(response)}}"#.utf8)
    }

    @Test func theRequestIsOneLineWithoutAPrompt() throws {
        #expect(ClaudeUsageProvider.request.filter { $0 == 10 }.count == 1 && ClaudeUsageProvider.request.last == 10)
        let object = try #require(try JSONSerialization.jsonObject(with: ClaudeUsageProvider.request) as? [String: Any])
        #expect(object["type"] as? String == "control_request")
        let request = try #require(object["request"] as? [String: Any])
        #expect(Set(request.keys) == ["subtype", "skip_behaviors"] && request["subtype"] as? String == "get_usage")
    }

    @Test func readsBothLimitsAndTheirResetTimes() throws {
        let line = answer("""
            {"rate_limits_available":true,"subscription_type":"pro","rate_limits":{
            "five_hour":{"utilization":3,"utilization_precise":2.4,"resets_at":"2026-12-03T12:59:59.959943+00:00"},
            "seven_day":{"utilization":39,"resets_at":"2026-12-04T01:00:00Z"},
            "seven_day_opus":{"utilization":80,"resets_at":null}}}
            """)
        #expect(try ClaudeUsageProvider.windows(in: line)?.get() == [
            UsageWindow(id: "five_hour", usedPercent: 3, durationMinutes: 300, resetsAtMs: 1_796_302_799_959),
            UsageWindow(id: "seven_day", usedPercent: 39, durationMinutes: 10_080, resetsAtMs: 1_796_346_000_000)
        ])
    }

    @Test func useBeyondThePlanReadsAsAllUsedAndMissingLimitsStayMissing() throws {
        let over = answer(#"{"rate_limits_available":true,"rate_limits":{"five_hour":{"utilization":104,"resets_at":null},"seven_day":null}}"#)
        #expect(try ClaudeUsageProvider.windows(in: over)?.get()
                == [UsageWindow(id: "five_hour", usedPercent: 100, durationMinutes: 300, resetsAtMs: nil)])
        let empty = answer(#"{"rate_limits_available":true,"rate_limits":{}}"#)
        #expect(try ClaudeUsageProvider.windows(in: empty) == .failure(.awaitingSource))
    }

    @Test func signedOutAndOlderVersionsAreNamed() throws {
        #expect(try ClaudeUsageProvider.windows(in: answer(#"{"rate_limits_available":false,"rate_limits":null}"#)) == .failure(.signedOut))
        for (error, failure) in [("Unsupported control request subtype: get_usage", UsageFailure.outdated),
                                 ("get_usage is not supported in this context", .outdated), ("PRIVATE", .sourceUnavailable)] {
            let line = Data(#"{"type":"control_response","response":{"subtype":"error","request_id":"bunlet-usage","error":"\#(error)"}}"#.utf8)
            #expect(try ClaudeUsageProvider.windows(in: line) == .failure(failure))
        }
    }

    @Test func otherLinesAreIgnored() throws {
        for line in [Data("not json".utf8), Data(), Data(#"{"type":"system","subtype":"init"}"#.utf8),
                     answer(#"{"rate_limits_available":false}"#, id: "another")] {
            #expect(try ClaudeUsageProvider.windows(in: line) == nil)
        }
    }

    @Test func changedFormatsAreRejected() {
        for response in ["{}", "null", #"{"rate_limits_available":true,"rate_limits":{"five_hour":{"utilization":-1}}}"#,
                         #"{"rate_limits_available":true,"rate_limits":{"five_hour":{"utilization":1,"resets_at":"soon"}}}"#,
                         #"{"rate_limits_available":true,"rate_limits":{"five_hour":{"utilization":"3"}}}"#] {
            #expect(throws: (any Error).self) { try ClaudeUsageProvider.windows(in: answer(response)) }
        }
    }
}
