import Foundation
import Testing
@testable import AgentSetup

struct OpenCodeApprovalTests {
    @Test func onlyTheStillPendingRequestCanBeApproved() throws {
        let source = try OpenCodePlugin.source(helper: "/fictional/NotchPetHook")
        let script = String(decoding: source, as: UTF8.self)
            .replacingOccurrences(of: "export default {", with: "const plugin = {")
            .replacingOccurrences(of: "send(payload);", with: "observations.push(payload);")
            .replacingOccurrences(of: "send({ hook_event_name:", with: "observations.push({ hook_event_name:")
            .replacingOccurrences(of: #"import { spawn } from "node:child_process";"#, with: "")
        let harness = #"""
        import assert from "node:assert/strict";
        import { EventEmitter } from "node:events";
        import { PassThrough } from "node:stream";
        const observations = [], replies = [], offers = [];
        const spawn = (path, args) => {
          assert.equal(path, "/fictional/NotchPetActionHook");
          assert.deepEqual(args, ["--agent", "opencode"]);
          const child = new EventEmitter();
          child.kill = () => child.emit("close", null);
          child.stdin = new EventEmitter();
          child.stdout = new PassThrough();
          child.stdin.end = raw => {
            const data = JSON.parse(raw);
            offers.push(data);
            queueMicrotask(() => {
              child.stdout.write(Buffer.from(data.id === "bad" ? "reject\n" : "once\n"));
              child.emit("close", 0);
            });
          };
          queueMicrotask(() => child.stdout.write(Buffer.from("ready\n")));
          return child;
        };
        const inputs = [];
        for (const id of ["one", "two", "stale", "bad", "resolved", "child"]) {
          inputs.push({type:"permission.asked", data:{sessionID:id === "child" ? "child" : "s", id}});
        }
        inputs.push({type:"permission.replied", data:{sessionID:"s", requestID:"resolved"}});
        // Keep session s live while other sessions go idle or restart.
        for (const [sessionID, type] of [["idle","session.idle"], ["status","session.status"], ["next","session.execution.started"]]) {
          inputs.push({type:"permission.asked", data:{sessionID, id:"prior"}});
          inputs.push({type, data:{sessionID, status:{type:"idle"}}});
        }
        inputs.push({type:"permission.asked", data:{sessionID:"idle", id:"late"}});
        inputs.push({type:"session.execution.failed", data:{sessionID:"status"}});
        inputs.push({type:"permission.asked", data:{sessionID:"next", id:"current"}});
        const reads = new Map();
        const cleanup = await plugin.setup({
          event: { subscribe: () => inputs },
          session: { get: async ({sessionID}) => ({id: sessionID, parentID: sessionID === "child" ? "s" : undefined}) },
          permission: {
            get: async ({sessionID, requestID:id}) => {
              const changed = reads.has(id) && id === "stale";
              reads.set(id, true);
              return {id, sessionID, action:"read", resources:[changed ? "changed" : "example.txt"], metadata:"private"};
            },
            reply: async value => replies.push(value)
          }
        });
        await new Promise(resolve => setImmediate(resolve));
        await cleanup();
        assert.deepEqual(replies.filter(r => r.sessionID === "next"),
          [{sessionID:"next",requestID:"current",decision:"once"}]);
        assert.deepEqual(observations.filter(o => o.session_id === "status").map(o => o.hook_event_name),
          ["PermissionRequest", "StopFailure"]);
        assert.ok(!offers.some(o => o.id === "prior" || o.id === "late"));
        assert.deepEqual(replies.filter(r => r.sessionID === "s").map(r => r.requestID).sort(), ["one", "two"]);
        assert.ok(replies.every(r => r.decision === "once" && ["s","next"].includes(r.sessionID)));
        assert.ok(offers.every(o => !o.metadata && o.id !== "child"));
        assert.ok(!JSON.stringify(observations).includes("example.txt"));
        """#
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["node", "--input-type=module", "-e", script + "\n" + harness]
        try process.run()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
    }
}
