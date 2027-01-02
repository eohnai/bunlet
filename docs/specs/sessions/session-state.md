---
summary: One in-memory store turns events into per-session state. The latest event decides, and there is no unknown state.
---

# Track agent session state

## Behavior

`SessionStore` receives events from the inbox and keeps one record per agent and session ID. Each session's status is
idle, working, question needed, approval needed, response ready or ended. Turns are correlated by turn ID, and
pending requests are tracked by request identity. Previews, the current tool, running subagents, the reported terminal
and a failed-turn flag are display-only extras. State lives in memory only, so after a restart sessions need fresh
events.

Each snapshot lists the last eight changes to status, tool name, failure or running subagent count in acceptance order.
A matching tool completion clears the current tool. A timeline entry contains its event ID, capture time and those four values. Reopening an ended session starts a new
timeline. Claude, OpenCode and Antigravity subagents stay on their parent row. Their IDs never appear in the timeline.

A [context reading](observation-bridge.md#decisions) belongs to the current turn. A new prompt or session end
clears the previous percentage. Within a turn, the store keeps the last reported value.

The latest event decides a session's state ([0035](#decisions)):

- A prompt starts a new turn and shows working. It closes any request left from the previous turn, because an
  interrupted turn sends no stop.
- A tool event shows working, also after a stop. A request shows approval needed or question needed.
- A finished tool closes its request. A request without a tool-call ID is closed by a finished tool with the same name.
- An approval the user answered in Bunlet stays open until the agent's next event shows it continued. A new tool or
  request then closes it ([decision](#decisions)).
- A stop shows response ready and closes every open request. A stop that names another turn still counts.
- An end advances the capture-time watermark. A start or prompt can reopen that session ID after passing the
  capture-time and retired-turn checks.
- A session first seen in the middle of a turn, for example after an app restart, takes its state from that event.

A session keeps its last state until a new event changes it. A quiet session is normal: a finished session, or one
waiting for the user, sends no events ([0034](#decisions)).

Some events change nothing: an exact duplicate, a second event that reuses an event ID, an event captured before the
latest applied one, a late event from a retired turn, and anything except a start or prompt after an end. A wake or
clock change keeps every state and resets the capture times, so later events still apply. A full session forgets old
event and turn IDs instead of refusing events. Turning tracking off for a provider removes its sessions.

## Requirements

- Concurrent sessions stay distinct, including two in the same project folder.
- A finished response produces a response-ready state. It never claims the task succeeded.
- No session is ever shown as unknown. A new prompt always brings a session back to working.
- Elapsed time alone never changes a session's state.
- Sleep, wake and clock changes never freeze a session.
- The store follows the contract's limits, including at most 128 sessions.
- The store alone classifies requests and orders events. Adapters and views do not repeat these rules.

## Out of scope

- Which sessions the island lists and in what order: [notch/session-island](../notch/session-island.md).
- Delivery health: [integration-health](integration-health.md).
- Transcript parsing and process-liveness guesses.

## Open work

- After 128 sessions in one run, new sessions are refused even if earlier ones have ended. Restarting Bunlet or turning
  monitoring off clears them. The [event contract](../../contracts/agent-events-v1.md) sets the limit.
- Codex reports no interrupt event, so an approval stays listed after the user interrupts until the next prompt.
- [ ] Check on screen that a session interrupted with an open approval returns to working at its next prompt.

## Decisions

- **Close an answered approval at the agent's next tool or request.** A denied tool never finishes, so its request stayed
  open until the turn ended. A second request for the same tool then matched two open requests, and Bunlet could not
  offer its buttons. Closing on the click would claim the agent accepted the reply, which Bunlet cannot see. The store
  remembers an allowed request until its tool finishes, so that finish cannot close another request for the same tool.
  While an allowed command runs, the session still shows approval needed, because no event reports the start.
  OpenCode reports each resolved permission, so it keeps its own rule. (2027-01-01)

- **Pair OpenCode requests by session and typed ID.** No turn ID is supplied. Namespaced form and permission
  IDs prevent an out-of-order response from clearing a different request for the same tool.

- **Use the same identity for a failed stop as a normal stop** for Cursor, Antigravity and OpenCode. Their adapters translate terminal events directly. Claude still requires a prompt ID to avoid attributing a child failure to the parent.

- **Record changes as the store accepts them.** A batch can contain several tool changes before the next snapshot.
  Recording each change in the session preserves that sequence. The eight-entry limit bounds memory and keeps
  prompts, replies and command input out of the timeline. (2026-12-15)

- **0002. Give each shared domain one authoritative store and keep integration work in services.** Separate view-owned
  copies could disagree about a session shown in both the island and the pet. [D3](../notch/session-cards.md#decisions)
  and [0044](../notch/session-island.md#decisions) narrow the original MVVM guidance. (2026-10-22)
- **0003. Keep live state in memory, preferences in UserDefaults and assets in Application Support.** The app did not
  need history queries, so SQLite would add migrations. A future quota cache must keep receipt time and any available
  measurement time. [D2](../../ROADMAP.md#local-skill-history) allows SQLite for skill history only. (2026-10-22)
- **0008. Keep event ordering simple, without persistent sequence numbers or replay.** Helper coordination cannot
  establish the agent's real event order. Use Unknown when order is uncertain (replaced 2026-11-28 by 0035).
  (2026-10-22)
- **0034. Keep each session's last state until a new event arrives.** A quiet session is normal. Initially, Unknown
  still protected requests when events conflicted. ^[inferred] (Unknown replaced 2026-11-28 by 0035) (2026-11-28)
- **0035. Use the latest accepted event and drop Unknown and the unconfirmed flag.** The user found Unknown ambiguous.
  Request targeting already checks that a reply matches the pending request. (2026-11-28)

See the [island decisions](../notch/session-island.md#decisions) for failed turns and waiting requests.
