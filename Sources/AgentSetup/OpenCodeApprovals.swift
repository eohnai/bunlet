/// Part of the generated OpenCode 2 plugin. Observation never waits for an interactive child.
extension OpenCodePlugin {
    static var responses: String {
        #"""
        function responseChannel(ctx) {
          const active = new Map();
          const capacity = 32;
          const inputLimit = 16384;
          const path = helper.replace(/\/NotchPetHook$/, "/NotchPetActionHook");
          const keyFor = (sessionID, requestID, form) => JSON.stringify([sessionID, requestID, form]);

          function cancel(sessionID, requestID, form) {
            if (requestID) return active.get(keyFor(sessionID, requestID, form))?.end();
            for (const job of active.values()) {
              if (!sessionID || job.sessionID === sessionID) job.end();
            }
          }

          function offer(sessionID, requestID, form) {
            const api = form ? ctx.session?.form : ctx.permission;
            const lifetime = form ? 1800000 : 60000;
            if (path === helper || !api?.get || !api?.reply || (form && !api.list) || !ctx.session?.get ||
                active.size >= capacity || sessionID.length > 256 || requestID.length > 245) return;
            const key = keyFor(sessionID, requestID, form);
            if (active.has(key)) return;
            const expires = Date.now() + lifetime;
            let child;
            const end = () => {
              if (active.get(key) !== job) return;
              active.delete(key);
              clearTimeout(timer);
              try { child?.kill(); } catch {}
            };
            const job = { sessionID, requestID, end };
            active.set(key, job);
            const timer = setTimeout(end, lifetime);
            const live = () => active.get(key) === job && Date.now() < expires;
            const read = async () => {
              if (form) return pendingForm(api, sessionID, requestID);
              const request = await api.get({ sessionID, requestID });
              if (!live() || request?.sessionID !== sessionID || request.id !== requestID) return;
              const { action, resources } = request;
              if (!text(action) || action.length > 256 || !Array.isArray(resources) ||
                  !resources.length || resources.length > 32 ||
                  !resources.every(r => text(r) && r.length <= inputLimit)) return;
              const input = JSON.stringify({sessionID, id:requestID, action, resources});
              if (Buffer.byteLength(input) <= inputLimit) return {input};
            };
            const run = async () => {
              const session = await ctx.session.get({sessionID});
              if (!live() || session?.id !== sessionID || session.parentID != null) return;
              const request = await read();
              if (!request || !live()) return;
              const response = await new Promise(resolve => {
                const args = ["--agent", "opencode"];
                if (form) args.push("--form");
                child = spawn(path, args, {stdio:["pipe", "pipe", "ignore"]});
                let output = "";
                child.stdout.setEncoding("utf8");
                let sent = false;
                child.on("error", () => resolve(false));
                child.stdin.on("error", end);
                child.stdout.on("error", end);
                child.stdout.on("data", chunk => {
                  if (!live() || Buffer.byteLength(output) + Buffer.byteLength(chunk) > 65536) return end();
                  output += chunk;
                  if (sent) return;
                  if (!"ready\n".startsWith(output)) return end();
                  if (output === "ready\n") {
                    sent = true;
                    output = "";
                    child.stdin.end(request.input);
                  }
                });
                child.on("close", code => {
                  child = undefined;
                  resolve(code === 0 && sent && output.endsWith("\n") ? output : undefined);
                });
              });
              // The native prompt stays active. A changed or vanished request invalidates the click.
              if (!response || !live() || JSON.stringify(await read()) !== JSON.stringify(request) || !live()) return;
              if (form) {
                const answer = formAnswer(request.bindings, response);
                if (answer) await api.reply({sessionID, formID:requestID, answer});
              } else if (response === "once\n") {
                await api.reply({sessionID, requestID, decision:"once"});
              }
            };
            run().catch(() => {}).finally(end);
          }
          return {offer, cancel};
        }

        """#
    }
}
