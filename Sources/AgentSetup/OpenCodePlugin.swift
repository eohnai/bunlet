import Foundation

/// The plugin file Bunlet owns in `~/.config/opencode/plugins/` (decision 0048). OpenCode loads every script in that
/// folder, so Bunlet never edits `opencode.json`. The script hands each event to the hook launcher, which applies the
/// same field limits as every other agent. It catches its own errors and never answers OpenCode.
enum OpenCodePlugin {
    /// The first line identifies Bunlet's file to the connection check without running or parsing it.
    static let marker = "// Bunlet observation plugin."
    /// Prompts longer than this are cut before they leave OpenCode; the helper keeps only a short preview anyway.
    static let promptLimit = 4_000
    /// How long an event may wait for a resumed session's folder before it is sent without one.
    static let lookupLimitMs = 500
    /// The hooks the plugin sends, for the connection check.
    static let eventCount = 7
    /// Events waiting for the helper beyond this are dropped, like any other missed delivery.
    static let queueLimit = 64
    /// The helper stops itself after 250 ms; a helper that hangs longer no longer holds up the queue.
    static let helperLimitMs = 1_000

    static func source(helper: String) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        let literal = String(decoding: try encoder.encode(helper), as: UTF8.self)
        return Data((header + "const helper = \(literal);\n" + body).utf8)
    }

    private static let header = """
    \(marker) Connect writes this file and Remove deletes it. Bunlet does not remove an edited copy.
    // It sends session, prompt, tool and stop events to Bunlet's hook helper and never answers OpenCode.
    import { spawn } from "node:child_process";

    """

    private static let body = """
    const promptLimit = \(promptLimit);
    const lookupLimitMs = \(lookupLimitMs);
    const queueLimit = \(queueLimit);
    const helperLimitMs = \(helperLimitMs);

    // One helper at a time, so a fast tool's end cannot reach Bunlet before its start.
    let queue = Promise.resolve();
    let waiting = 0;

    function run(payload) {
      return new Promise((resolve) => {
        const timer = setTimeout(resolve, helperLimitMs);
        const done = () => {
          clearTimeout(timer);
          resolve();
        };
        try {
          const child = spawn(helper, ["--agent", "opencode"], { stdio: ["pipe", "ignore", "ignore"] });
          child.on("error", done);
          child.on("close", done);
          child.stdin.on("error", () => {});
          child.stdin.end(JSON.stringify(payload));
        } catch {
          done();
        }
      });
    }

    function send(payload) {
      if (waiting >= queueLimit) return;
      waiting += 1;
      queue = queue.then(() => run(payload)).finally(() => {
        waiting -= 1;
      });
    }

    function text(value) {
      return typeof value === "string" && value.length > 0 ? value : undefined;
    }

    export default {
      id: "bunlet",
      async setup(ctx) {
        const folders = new Map();
        const lookups = new Map();
        const children = new Set();
        const stopped = new Set();
        const cleanups = [];
        // A session resumed after OpenCode restarts sent no session.created, so ask once for its folder.
        const locate = (id) => {
          if (!lookups.has(id)) {
            const lookup = (async () => {
              try {
                const session = await ctx.session.get({ sessionID: id });
                if (text(session?.parentID)) children.add(id);
                const folder = text(session?.location?.directory);
                if (folder?.startsWith("/") && !folders.has(id)) folders.set(id, folder);
              } catch {}
            })();
            const limit = new Promise((resolve) => setTimeout(resolve, lookupLimitMs));
            lookups.set(id, Promise.race([lookup, limit]));
          }
          return lookups.get(id);
        };
        const emit = async (name, sessionID, extra = {}) => {
          const id = text(sessionID);
          if (!id) return;
          await locate(id);
          if (children.has(id)) return;
          const payload = { hook_event_name: name, session_id: id, ...extra };
          const folder = folders.get(id);
          if (folder) payload.cwd = folder;
          send(payload);
        };
        // OpenCode can report the end of one turn several ways; the row needs one Stop.
        const stop = (id, failed = false) => {
          if (stopped.has(id)) return;
          stopped.add(id);
          emit(failed ? "StopFailure" : "Stop", id);
        };
        const tool = (e) => {
          const name = text(e.tool);
          if (!name) return undefined;
          const call = text(e.callID);
          return call ? { tool_name: name, tool_use_id: call } : { tool_name: name };
        };
        const hook = async (owner, name, handler) => {
          try {
            const cleanup = await owner?.hook?.(name, (e) => {
              try { handler(e ?? {}); } catch {}
            });
            if (typeof cleanup === "function") cleanups.push(cleanup);
          } catch {}
        };
        await hook(ctx.session, "prompt", (e) => {
          stopped.delete(e.sessionID);
          const prompt = text(typeof e.prompt === "object" ? e.prompt?.text : e.prompt) ?? text(e.text);
          emit("UserPromptSubmit", e.sessionID, prompt ? { prompt: prompt.slice(0, promptLimit) } : {});
        });
        await hook(ctx.tool, "execute.before", (e) => {
          const fields = tool(e);
          if (fields) emit("PreToolUse", e.sessionID, fields);
        });
        await hook(ctx.tool, "execute.after", (e) => {
          const fields = tool(e);
          if (fields) emit("PostToolUse", e.sessionID, fields);
        });
        const handle = (event) => {
          const data = event?.data ?? {};
          const id = text(data.sessionID);
          if (!id) return;
          switch (event.type) {
            case "session.created": {
              if (text(data.parentID)) {
                children.add(id);
                return;
              }
              const folder = text(data.location?.directory);
              if (folder?.startsWith("/")) folders.set(id, folder);
              emit("SessionStart", id);
              return;
            }
            case "session.execution.started":
              stopped.delete(id);
              return;
            case "session.execution.failed":
              stop(id, true);
              return;
            case "session.execution.succeeded":
            case "session.execution.interrupted":
            case "session.idle":
              stop(id);
              return;
            case "session.status":
              if (data.status?.type === "idle") stop(id);
              return;
            case "session.deleted":
              emit("SessionEnd", id).finally(() => {
                folders.delete(id);
                lookups.delete(id);
                children.delete(id);
                stopped.delete(id);
              });
              return;
          }
        };
        const abort = new AbortController();
        (async () => {
          try {
            for await (const event of ctx.event.subscribe({ signal: abort.signal })) {
              try { handle(event); } catch {}
            }
          } catch {}
        })();
        return async () => {
          abort.abort();
          for (const cleanup of cleanups) {
            try { await cleanup(); } catch {}
          }
        };
      },
    };

    """
}
