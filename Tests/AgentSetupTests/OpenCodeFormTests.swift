import Foundation
import Testing
@testable import AgentSetup

struct OpenCodeFormTests {
    @Test func onlyUnchangedPendingFormsReceiveMappedValues() throws {
        let source = try OpenCodePlugin.source(helper: "/fictional/NotchPetHook")
        let script = String(decoding: source, as: UTF8.self)
            .replacingOccurrences(of: "export default {", with: "const plugin = {")
            .replacingOccurrences(of: "send(payload);", with: "observations.push(payload);")
            .replacingOccurrences(of: #"import { spawn } from "node:child_process";"#, with: "")
        let harness = #"""
        import assert from "node:assert/strict";
        import { EventEmitter } from "node:events";
        import { PassThrough } from "node:stream";
        const observations = [], replies = [], offers = [], reads = new Set();
        const spawn = (path, args) => {
          assert.deepEqual(args, ["--agent", "opencode", "--form"]);
          const child = new EventEmitter();
          child.kill = () => child.emit("close", null);
          child.stdin = new EventEmitter();
          child.stdout = new PassThrough();
          child.stdin.end = raw => {
            const data = JSON.parse(raw);
            offers.push(data);
            const values = [{labels:["North"]}, {labels:["Red, green","Blue"]}, {text:"東京"}];
            if (data.id === "forged") values[0] = {text:"invalid"};
            queueMicrotask(() => {
              const bytes = Buffer.from(JSON.stringify(values) + "\n");
              child.stdout.write(bytes.subarray(0, -5));
              child.stdout.write(bytes.subarray(-5));
              child.emit("close", 0);
            });
          };
          queueMicrotask(() => child.stdout.write(Buffer.from("ready\n")));
          return child;
        };
        const fields = [
          {key:"region",title:"Pick a region",type:"string",options:[{label:"North",value:"n"},{label:"South",value:"s"}]},
          {key:"colors",title:"Colors",type:"multiselect",options:[{label:"Red, green",value:"rg"},{label:"Blue",value:"b"}]},
          {key:"city",title:"City",type:"string"}
        ];
        const forms = ["ok","stale","closed","answered","resolvedDuringReply","cancelled","forged","hidden","conditional","unsupported","idle"].map(id =>
          ({sessionID:id === "idle" ? "other" : "s", id, title:"Setup", fields:structuredClone(fields),metadata:{private:"private"}}));
        forms.find(f=>f.id==="hidden").fields[0].hidden = true;
        forms.find(f=>f.id==="conditional").fields[1].when = [{}];
        forms.find(f=>f.id==="unsupported").fields[1].type = "external";
        const inputs = forms.map(form => ({type:"form.created",data:{form}}));
        inputs.splice(inputs.findIndex(e=>e.data.form.id==="cancelled")+1,0,{type:"form.cancelled",data:{sessionID:"s",id:"cancelled"}});
        inputs.push({type:"session.idle",data:{sessionID:"other"}});
        const cleanup = await plugin.setup({
          event: {subscribe: () => inputs},
          session: {get: async ({sessionID}) => ({id:sessionID}), form: {
            list: async ({sessionID}) => ({items:forms.filter(f=>f.sessionID===sessionID && f.id!=="closed")}),
            get: async ({formID}) => {
              const form = structuredClone(forms.find(f=>f.id===formID));
              if (reads.has(formID) && formID==="stale") form.fields[0].options[0].value="changed";
              const resolved = formID==="answered" || (reads.has(formID) && formID==="resolvedDuringReply");
              reads.add(formID);
              return {...form,state:{status:resolved ? "answered" : "pending"}};
            },
            reply: async value => replies.push(value)
          }}
        });
        await new Promise(resolve => setImmediate(resolve));
        await cleanup();
        assert.deepEqual(replies,[{sessionID:"s",formID:"ok",answer:{region:"n",colors:["rg","b"],city:"東京"}}]);
        assert.deepEqual(offers.map(o=>o.id).sort(),["forged","ok","resolvedDuringReply","stale"]);
        assert.ok(!JSON.stringify(offers).includes("private"));
        assert.ok(!JSON.stringify(observations).includes("North"));
        """#
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["node", "--input-type=module", "-e", script + "\n" + harness]
        try process.run()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
    }
}
