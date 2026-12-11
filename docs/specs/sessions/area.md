# Sessions

Owns local agent discovery, hook setup and repair, lifecycle event observation over the Unix socket, per-agent monitoring controls, session state, and click-to-return navigation. Code: `Sources/EventBridge`, `Sources/AgentSetup`, `Sources/SessionState`, `Sources/NotchPetHook`.

## Specs
- `observation-bridge`: deliver allowed hook fields from local agents to the app over a private Unix socket.
- `session-state`: turn accepted lifecycle events into per-session state with no unknown state.
- `integration-health`: report version, hook configuration, helper, receiver and last delivery as separate evidence per agent.
- `codex-setup`: install, repair and remove owned Codex hooks in `hooks.json`.
- `claude-setup`: install, repair and remove owned Claude Code hooks in `settings.json`, and remove legacy status-line wrappers.
- `monitoring-controls`: pause or resume monitoring per agent without losing pending requests.
- `pane-navigation`: jump from a session row back to its terminal pane, editor or app.
- `desktop-coding-sessions`: discover and navigate to Codex in ChatGPT and Claude Code in Claude Desktop.
- `antigravity-setup`: observe Antigravity sessions across Desktop App, IDE and CLI via `~/.gemini/config/hooks.json` and return to their surface on click.
- `opencode-setup`: install, repair and remove one owned OpenCode plugin file that sends session, prompt, tool and stop events.

## Shared context
- Event wire format: [agent-events-v1](../../contracts/agent-events-v1.md).
- Setup ownership and journal rules: [codex-hook-setup](../../contracts/codex-hook-setup.md), [provider-setup](../../contracts/provider-setup.md).
