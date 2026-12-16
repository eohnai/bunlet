# Bunlet

Bunlet shows your local Codex, Claude Code, Grok Build (Cursor), OpenCode and Antigravity sessions in the MacBook notch. Open the island to see each
session's project, whether it's still working, and whether it needs an answer. The rabbit reacts to your sessions.
You can keep it in the notch or move it to your desktop.

## Install Bunlet

You'll need an Apple silicon Mac running macOS 14 or later.

1. Download the macOS ZIP under **Assets** on the [latest release](https://github.com/eohnai/bunlet/releases/latest).
2. Unzip it and move `Bunlet.app` to Applications. Keep it there so your agents can find its hooks.
3. Open Bunlet. If macOS blocks the first launch, open **Privacy & Security** in System Settings, click **Open Anyway**
   next to Bunlet, then open it again.

Look for the island at the top of the screen. The rabbit in the menu bar has a menu with **Open Sessions** and
**Settings**. To update Bunlet, choose
**Check for Updates** on the About page.

## Connect your agents

Start a coding session in ChatGPT, Claude's Code tab, the Grok Build Agents window or a terminal. Bunlet connects to
installed agents automatically. For Claude Desktop, open the Code tab once to download its runtime. For Codex, accept
the hook review in ChatGPT or your terminal, then start a new session.

Open the Agents page in Bunlet Settings to check a connection or pause monitoring for an agent.

## Use the island

Hover over the notch or click it to open your sessions. Each row shows the agent and project, the latest prompt and
the time spent on the current turn. Click a row to return to the session. Bunlet can open the Codex thread in ChatGPT,
bring Claude Desktop forward or select a terminal pane when the agent reports one.

When sessions are grouped by project, click a project name to collapse its rows. Use the list button to see all
sessions in one list. A new approval or question expands its project. Permission shortcuts act on visible rows only.

Open **Settings → Agents**, select an agent and look under **Local Responses**. **Approve in Bunlet** is available
for Claude Code, Codex and OpenCode. **Allow once** approves the selected request. Use the arrow to return to the agent.
OpenCode users need to reconnect the plugin and restart OpenCode. Denials stay in OpenCode because rejecting one
request can reject others in the same session. Grok Build and Antigravity handle approvals in their own apps.

For Claude Code or OpenCode, turn on **Approve in Bunlet** and **Answer questions in Bunlet** under **Local Responses**.
Each agent has its own switch. Choose **Answer** to use the island, or **Answer in Claude** or **Answer in OpenCode**
to return to the session. Bunlet can remind you once after five minutes and closes unanswered questions after 30 minutes.
OpenCode keeps its native prompt available, including for forms the island cannot display. Existing Claude installations
need the updated response hook. For Codex, Grok Build and Antigravity, enable **Answer questions in Bunlet** and choose
**Copy MCP configuration**. Merge the bunlet entry into the file shown in Settings, preserving existing servers.
Restart the agent and ask it to use Bunlet’s `ask_user` tool. Only questions sent through the tool reach Bunlet.
Native prompts stay in the agent.

Use the list menu to group sessions by project or agent. Right-click a session to pin, mute or snooze it.
Open **…** for recent tool activity. Configure per-agent rules under **Settings → Alerts & Sound**.

Choose **Settings → Island & Display → Activity bar** to arrange Claude Code, Codex and Antigravity limits,
CPU, GPU, RAM, output speed and estimated cost. A tick shows elapsed time. Click a limit to switch between
percent left and used. Antigravity requires a signed-in `agy` CLI (1.5.22 or later).

Enable **Count tokens from local sessions** in **Statistics** for Claude Code and Codex totals, recent output
speed, a 12-week heatmap and optional cost estimates. **Statistics → Developer** shows builds, tests, CI runs,
pull requests and on-demand service health.

## Customize the rabbit

Drag the closed island down to bring the animated White Holland Lop onto your desktop. Drop it back on the island to return it. In
Settings, you can change its size, switch back to the built-in rabbit or import your own artwork. Choose a
transparent PNG, a sprite sheet with seven rows of square frames, or a pet pack with a `manifest.json` and PNG frames.

In **Settings → Pet**, choose how to create your artwork.

- **Import** a transparent PNG for simple movement and breathing. This works offline.
- Choose **Create with AI** and describe your pet or select the reference image option. Click **Copy Prompt**.
  Paste it into your image generator and attach any reference image there. Download the transparent PNG.
  Return to **Create with AI** and click **Import PNG**. Bunlet checks the frames and selects your new pet.

Bunlet never uploads your artwork. Your image provider's limits and fees apply.
