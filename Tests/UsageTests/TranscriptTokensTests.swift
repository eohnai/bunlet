import EventBridge
import Foundation
import Testing
@testable import Usage

/// Decision 0040: token counts, and nothing else, come from local transcripts. Fictional data only.
struct TranscriptTokensTests {
    private func parse(_ line: String, _ agent: Agent, previous: TranscriptParser.CodexTotal? = nil) -> TranscriptLine {
        var total = previous
        return TranscriptParser.parse(Data(line.utf8), agent: agent, codexTotal: &total)
    }

    private func usage(_ line: TranscriptLine) -> TokenUsage? {
        if case .response(let response) = line { response.usage } else { nil }
    }

    // MARK: Claude Code

    private func claude(id: String = "msg_1", model: String = "claude-fictional", usage: String) -> String {
        #"{"type":"assistant","timestamp":"2026-12-03T04:05:06.789Z","requestId":"req_1","cwd":"/private-marker","message":{"id":"\#(id)","model":"\#(model)","content":[{"type":"text","text":"private-marker"}],"usage":\#(usage)}}"#
    }

    @Test func claudeResponsesKeepEachKindOfTokenApart() {
        let line = claude(usage: #"{"input_tokens":3,"cache_creation_input_tokens":40,"cache_read_input_tokens":500,"output_tokens":6}"#)
        guard case .response(let response) = parse(line, .claude) else { Issue.record("Not counted"); return }
        #expect(response.usage == TokenUsage(input: 3, cacheWrite: 40, cacheRead: 500, output: 6))
        #expect(response.usage.total == 549)
        #expect(response.timestampMs == 1_796_270_706_789)
        #expect(!String(describing: response).contains("private-marker") && !response.id.contains("msg_1"))
    }

    @Test func claudeLinesWithoutARealResponseAreIgnored() {
        #expect(parse(claude(model: "<synthetic>", usage: #"{"input_tokens":0,"output_tokens":0}"#), .claude) == .ignored)
        #expect(parse(claude(usage: #"{"input_tokens":0,"output_tokens":0}"#), .claude) == .ignored)
        #expect(parse(#"{"type":"user","message":{"content":"a \"usage\" question"}}"#, .claude) == .ignored)
        #expect(parse(#"{"type":"user","toolUseResult":{"usage":{"input_tokens":9}}}"#, .claude) == .ignored)
        #expect(parse("not json \"usage\"", .claude) == .ignored)
    }

    @Test(arguments: [#"{"tokens_in":3,"output_tokens":6}"#, #"{"input_tokens":"3","output_tokens":6}"#,
                      #"{"input_tokens":-3,"output_tokens":6}"#, #"{"input_tokens":9000000000000,"output_tokens":6}"#])
    func claudeResponsesInAnUnknownFormAreReported(usage: String) {
        #expect(parse(claude(usage: usage), .claude) == .unreadable)
    }

    // MARK: Codex

    private func codex(total: (Int64, Int64), last: String, time: String = "2026-12-03T04:05:06.789Z") -> String {
        #"{"timestamp":"\#(time)","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":\#(total.0),"output_tokens":\#(total.1)},"last_token_usage":\#(last)},"rate_limits":null}}"#
    }

    @Test func codexTakesCachedTokensOutOfItsInput() {
        let last = #"{"input_tokens":1000,"cached_input_tokens":900,"cache_write_input_tokens":20,"output_tokens":50,"reasoning_output_tokens":30}"#
        #expect(usage(parse(codex(total: (1000, 50), last: last), .codex))
                == TokenUsage(input: 80, cacheWrite: 20, cacheRead: 900, output: 50))
    }

    @Test func codexCountsTheLastResponseAndNotAnInheritedTotal() {
        // A forked session's first record already holds its parent's total.
        let line = codex(total: (5_000_000, 9000), last: #"{"input_tokens":100,"cached_input_tokens":0,"output_tokens":5}"#)
        #expect(usage(parse(line, .codex)) == TokenUsage(input: 100, output: 5))
    }

    @Test func codexRecordsWithAnUnchangedTotalAddNothing() {
        let line = codex(total: (1000, 50), last: #"{"input_tokens":1000,"cached_input_tokens":0,"output_tokens":50}"#)
        #expect(parse(line, .codex, previous: .init(input: 1000, output: 50)) == .ignored)
        #expect(usage(parse(line, .codex, previous: .init(input: 900, output: 40))) != nil)
        let limitsOnly = #"{"timestamp":"2026-12-03T04:05:06.789Z","type":"event_msg","payload":{"type":"token_count","info":null}}"#
        #expect(parse(limitsOnly, .codex) == .ignored)
        #expect(parse(#"{"type":"response_item","payload":{"type":"message","text":"\"token_count\""}}"#, .codex) == .ignored)
    }

    @Test(arguments: [#"{"input":1000}"#, #"{"input_tokens":100,"cached_input_tokens":900,"output_tokens":5}"#,
                      #"{"input_tokens":-1,"cached_input_tokens":0,"output_tokens":5}"#])
    func codexRecordsInAnUnknownFormAreReported(last: String) {
        #expect(parse(codex(total: (1000, 50), last: last), .codex) == .unreadable)
    }

    @Test func cursorIsNotCounted() {
        #expect(TranscriptParser.marker(for: .cursor) == nil)
        #expect(parse(claude(usage: #"{"input_tokens":3,"output_tokens":6}"#), .cursor) == .ignored)
    }
}
