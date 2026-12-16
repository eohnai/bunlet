import CryptoKit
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
    static let eventCount = 10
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

    // Only recognize exact previous releases after checking the recorded helper literal.
    static func legacyCount(_ script: Data, helper: String) throws -> Int? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        let literal = String(decoding: try encoder.encode(helper), as: UTF8.self)
        let prefix = Data((header + "const helper = " + literal + ";\n").utf8)
        guard script.starts(with: prefix) else { return nil }
        let normalized = Data((header + "const helper = \"\";\n").utf8) + script.dropFirst(prefix.count)
        switch SHA256.hash(data: normalized).map({ String(format: "%02x", $0) }).joined() {
        case "56122bee7af36af6863dd4db66f120715ed66ab5b6bd602d9f74e83e39af11a2": return 6
        case "e4205baeaf139776359a39a8c8c9c7670adf47102a1d7dc7060148bb8c35b960": return 7
        case "70256e4b93bf07ee9af0912d4457ddced0e4f88b8d7d6040fceeee08e726c853": return 10
        case "0627b01a894402244ea336c10693056a9ee7b7183e4cb378029ee4d8023e7c1d": return 10
        default: return nil
        }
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
        const children = new Map();
        const root = (id) => {
          const seen = new Set();
          while (children.has(id) && !seen.has(id)) {
            seen.add(id);
            id = children.get(id);
          }
          return id;
        };
        const replies = new Map();
        const stopped = new Set();
        const cleanups = [];
        // A session resumed after OpenCode restarts sent no session.created, so ask once for its folder.
        const locate = (id) => {
          if (!lookups.has(id)) {
            let expired = false;
            const lookup = (async () => {
              const seen = new Set();
              let current = id;
              while (!expired && current && !seen.has(current) && seen.size < 32) {
                seen.add(current);
                try {
                  const session = await ctx.session.get({ sessionID: current });
                  if (expired) return;
                  if (text(session?.parentID)) children.set(current, session.parentID);
                  const folder = text(session?.location?.directory);
                  if (folder?.startsWith("/") && !folders.has(current)) folders.set(current, folder);
                } catch {}
                current = children.get(current);
              }
            })();
            let timer;
            const limit = new Promise((resolve) => {
              timer = setTimeout(() => { expired = true; resolve(); }, lookupLimitMs);
            });
            lookups.set(id, Promise.race([lookup, limit]).finally(() => clearTimeout(timer)));
          }
          return lookups.get(id);
        };
        const emit = async (name, sessionID, extra = {}) => {
          const id = text(sessionID);
          if (!id) return;
          await locate(id);
          const parent = root(id);
          if (parent !== id) {
            if (name === "SessionStart" || name === "UserPromptSubmit") {
              send({ hook_event_name: "SubagentStart", session_id: parent, agent_id: id });
            } else if (["Stop", "StopFailure", "SessionEnd"].includes(name)) {
              send({ hook_event_name: "SubagentStop", session_id: parent, agent_id: id });
            }
            return;
          }
          const payload = { hook_event_name: name, session_id: id, ...extra };
          const folder = folders.get(id);
          if (folder) payload.cwd = folder;
          send(payload);
        };
        // OpenCode can report the end of one turn several ways; the row needs one Stop.
        const idleTimers = new Map();
        const stop = (id, failed = false) => {
          clearTimeout(idleTimers.get(id));
          idleTimers.delete(id);
          if (stopped.has(id)) return;
          stopped.add(id);
          const reply = replies.get(id);
          replies.delete(id);
          emit(failed ? "StopFailure" : "Stop", id, !failed && reply ? { reply } : {});
        };
        // Idle can precede an explicit execution result. Keep it as a bounded fallback.
        const idle = (id) => {
          if (stopped.has(id) || idleTimers.has(id)) return;
          idleTimers.set(id, setTimeout(() => stop(id), 250));
        };
        const begin = (id) => {
          if (idleTimers.has(id)) stop(id);
          stopped.delete(id);
          replies.delete(id);
        };
        const tool = (e) => {
          const name = text(e.tool);
          if (!name) return undefined;
          const call = text(e.id) ?? text(e.callID);
          return call ? { tool_name: name, tool_use_id: call } : { tool_name: name };
        };
        const hook = async (owner, name, handler) => {
          try {
            const cleanup = await owner?.hook?.(name, (e) => {
              try { handler(e ?? {}); } catch {}
            });
            if (typeof cleanup === "function") cleanups.push(cleanup);
            else if (typeof cleanup?.dispose === "function") cleanups.push(() => cleanup.dispose());
          } catch {}
        };
        await hook(ctx.session, "prompt", (e) => {
          begin(e.sessionID);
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
          const id = text(event.type === "form.created" ? data.form?.sessionID : data.sessionID);
          if (!id) return;
          switch (event.type) {
            case "session.created": {
              if (text(data.parentID)) {
                children.set(id, data.parentID);
              }
              const folder = text(data.location?.directory);
              if (folder?.startsWith("/")) folders.set(id, folder);
              emit("SessionStart", id);
              return;
            }
            case "permission.asked":
            case "permission.replied":
            case "form.created":
            case "form.replied":
            case "form.cancelled": {
              const form = event.type.startsWith("form.");
              const opening = event.type === "form.created" || event.type === "permission.asked";
              const key = text(form ? (opening ? data.form?.id : data.id) : (opening ? data.id : data.requestID));
              if (key && !stopped.has(id)) emit(opening ? "PermissionRequest" : "PostToolUse", id, {
                tool_name: form ? "AskUserQuestion" : "Permission",
                tool_use_id: (form ? "form:" : "permission:") + key,
              });
              return;
            }
            case "session.text.ended":
              if (!children.has(id) && !stopped.has(id) && text(data.text)) replies.set(id, data.text.slice(0, promptLimit));
              return;
            case "session.execution.started":
              begin(id);
              return;
            case "session.execution.failed":
              stop(id, true);
              return;
            case "session.execution.interrupted":
              replies.delete(id);
              stop(id);
              return;
            case "session.execution.succeeded":
              stop(id);
              return;
            case "session.idle":
              idle(id);
              return;
            case "session.status":
              if (data.status?.type === "idle") idle(id);
              return;
            case "session.deleted":
              if (idleTimers.has(id)) stop(id);
              emit("SessionEnd", id).finally(() => {
                folders.delete(id);
                lookups.delete(id);
                children.delete(id);
                replies.delete(id);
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
          for (const timer of idleTimers.values()) clearTimeout(timer);
          idleTimers.clear();
          for (const cleanup of cleanups) {
            try { await cleanup(); } catch {}
          }
        };
      },
    };

    """
}
