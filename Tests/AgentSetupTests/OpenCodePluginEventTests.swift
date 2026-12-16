import Foundation
import Testing
@testable import AgentSetup

struct OpenCodePluginEventTests {
    @Test func terminalOrderingAndResumedAncestors() throws {
        let source = String(decoding: try OpenCodePlugin.source(helper: "/fictional/helper"), as: UTF8.self)
        // Replace only delivery. Exercise the generated module with fictional OpenCode events.
        let script = source.replacingOccurrences(of: "send(payload);", with: "events.push(payload);")
            .replacingOccurrences(of: "send({ hook_event_name:", with: "events.push({ hook_event_name:")
            .replacingOccurrences(of: "export default {", with: "const plugin = {")
        let harness = #"""
        import assert from "node:assert/strict";
        const events = [];
        const parents = { leaf: "middle", middle: "root", cycle: "cycle" };
        const inputs = [];
        const emit = (sessionID, type, extra = {}) => inputs.push({type, data: {sessionID, ...extra}});
        emit("first", "session.text.ended", {text: "partial"});
        emit("first", "session.idle");
        emit("first", "session.execution.failed");
        emit("second", "session.execution.failed");
        emit("second", "session.idle");
        emit("fallback", "session.status", {status: {type: "idle"}});
        emit("fallback", "session.idle");
        emit("again", "session.idle");
        emit("again", "session.execution.started");
        emit("again", "session.execution.failed");
        emit("leaf", "session.execution.succeeded");
        emit("cycle", "session.execution.succeeded");
        emit("slow", "session.created", {parentID: "known"});
        const calls = [];
        let rejectSlow;
        const cleanup = await plugin.setup({
          session: {get: async ({sessionID}) => {
            calls.push(sessionID);
            if (sessionID === "slow") return new Promise((_, reject) => { rejectSlow = reject; });
            return {parentID: parents[sessionID]};
          }},
          event: {subscribe: () => inputs}
        });
        await new Promise(resolve => setTimeout(resolve, lookupLimitMs + 100));
        rejectSlow(new Error("late rejection"));
        await new Promise(resolve => setImmediate(resolve));
        assert.ok(!calls.includes("known"), "expired lookup requested another ancestor");
        assert.deepEqual(events.filter(e => e.session_id === "known"),
          [{session_id: "known", hook_event_name: "SubagentStart", agent_id: "slow"}]);
        await cleanup();
        const rows = id => events.filter(e => e.session_id === id);
        for (const id of ["first", "second"]) {
          assert.deepEqual(rows(id), [{session_id: id, hook_event_name: "StopFailure"}]);
        }
        assert.deepEqual(rows("fallback").map(e => e.hook_event_name), ["Stop"]);
        assert.deepEqual(rows("again").map(e => e.hook_event_name), ["Stop", "StopFailure"]);
        assert.deepEqual(rows("root"), [{session_id: "root", hook_event_name: "SubagentStop", agent_id: "leaf"}]);
        assert.equal(rows("cycle").length, 1);
        assert.equal(events.length, 8);
        """#
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["node", "--input-type=module", "-e", script + "\n" + harness]
        try process.run()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
    }
}
