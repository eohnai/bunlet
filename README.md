# Bunlet

Bunlet shows your local Codex, Claude Code, Grok Build (Cursor), OpenCode and Antigravity sessions in the MacBook notch.
Open the island to see each session's project, whether it's still working, and whether it needs an answer.
The rabbit reacts to your sessions. You can keep it in the notch or move it to your desktop.

## Install Bunlet

You'll need an Apple silicon Mac running macOS 14 or later.

1. Download the macOS ZIP under **Assets** on the [latest release](https://github.com/eohnai/bunlet/releases/latest).
2. Unzip it and move `Bunlet.app` to Applications. Keep it there so your agents can find its hooks.
3. Open Bunlet. If macOS blocks the first launch, open **Privacy & Security** in System Settings, click **Open Anyway**
   next to Bunlet, then open it again.

Look for the island at the top of the screen. The rabbit in the menu bar has a menu with **Open Sessions** and
**Settings**. To update Bunlet, open **Settings → About** and choose **Check for Updates**.

## Connect your agents

Start a coding session in ChatGPT, Claude's Code tab, the Grok Build Agents window or a terminal. Bunlet connects to
installed agents automatically. Two agents need an extra step:

- **Claude Desktop.** Open the Code tab once to download its runtime.
- **Codex.** Accept the hook review in ChatGPT or your terminal, then start a new session.

Open **Settings → Agents** to check a connection or pause monitoring for an agent.

## Use the island

Hover over the notch or click it to open the island. Swipe with two fingers or click a name to change page.

| Page | What it shows |
| --- | --- |
| Sessions | Your agents' current sessions and any requests that need an answer |
| Tokens | Claude Code and Codex token counts for today, 7 days or 30 days |
| System | CPU, GPU and memory use over the last minute |
| Keep Awake | Controls that stop your Mac from sleeping when idle, for a set time or until you stop them |

The Tokens page needs **Count tokens from local sessions**, which is off by default. Turn it on in
**Settings → Statistics**. Keep Awake does not keep the Mac awake with the lid closed.

### Find a session

Each row shows the agent and project, the latest prompt and the time spent on the current turn. Click a row to return
to the session. Bunlet can open the Codex thread in ChatGPT, bring Claude Desktop forward or select a terminal pane
when the agent reports one.

- **Group.** Use the list button to group sessions by project or agent, or to see one flat list. Click a project name to
  collapse its rows. A new approval or question expands them.
- **Pin.** Right-click a session and choose **Pin project**. The project stays above unpinned ones, even after you quit
  Bunlet. Its later sessions are pinned too.
- **Silence.** Right-click a session to mute it or snooze its alerts. Set rules for each agent in
  **Settings → Alerts & Sound**.
- **Inspect.** Click **…** on a row to see its recent tool activity.

### Approve requests

Open **Settings → Agents**, select an agent and turn on **Approve in Bunlet** under **Local Responses**.
The buttons then appear in the session's row.

| Agent | Choices in the island |
| --- | --- |
| Claude Code | **Allow once**, **Deny**, and **Always allow** when Claude suggests a rule to save |
| Codex | **Allow once** and **Deny** |
| OpenCode | **Allow once** |
| Grok Build and Antigravity | None. Approve in the agent's own app |

The buttons disappear after about a minute. After that, answer in the agent. You can also click the arrow beside the
buttons to answer there.

For OpenCode, reconnect the plugin and restart OpenCode first. Denials stay in OpenCode because rejecting one request
can reject others in the same session.

### Answer questions

Turn on **Answer questions in Bunlet** under **Local Responses**. Each agent has its own switch. Bunlet can remind you
once after five minutes, and it closes unanswered questions after 30 minutes.

**Claude Code and OpenCode** also need **Approve in Bunlet**. Choose **Answer** to reply in the island, or
**Answer in Claude** or **Answer in OpenCode** to return to the session. OpenCode also keeps its own prompt open, and
you need it for forms that the island cannot display. If you connected Claude Code with an older version of Bunlet,
choose **Connect actions…** to update its response hook.

**Codex, Grok Build and Antigravity** send questions through a Bunlet tool that you add to the agent:

1. Choose **Copy MCP configuration**.
2. Merge the `bunlet` entry into the file shown in Settings. Keep the servers already in that file.
3. Restart the agent and ask it to use Bunlet's `ask_user` tool.

Only questions sent through this tool reach Bunlet. The agent's own prompts stay in the agent.

### Check limits and usage

The island's header can show your Claude Code, Codex and Antigravity limits. Click a limit to switch between percent
left and percent used. A tick marks an even pace. Choose which limits to show, and their order, in
**Settings → Island & Display → Session quotas**. Antigravity needs a signed-in `agy` CLI, version 1.5.22 or later.

**Settings → Statistics** adds recent output speed, a 12-week heatmap and optional cost estimates to the token counts.
Its **Developer** section shows builds, tests, CI runs, pull requests and on-demand service health.

## Customise the rabbit

Drag the closed island down to bring the animated White Holland Lop onto your desktop. Drop it back on the island to
return it. In **Settings → Pet**, you can change its size, switch back to the built-in rabbit or use your own artwork.

To import artwork you already have, choose one of these formats:

- A transparent PNG. Bunlet adds simple movement and breathing.
- A sprite sheet with seven rows of square frames.
- A pet pack, which is a folder with a `manifest.json` and PNG frames.

To make a new pet with an image generator:

1. Choose **Create with AI** and describe your pet. Select the reference image option if you have a picture to follow.
2. Click **Copy Prompt** and paste it into your image generator. Attach any reference image there.
3. Download the transparent PNG.
4. Return to **Create with AI** and click **Import PNG**. Bunlet checks the frames and selects your new pet.

Importing works offline, and Bunlet never uploads your artwork. Your image generator's limits and fees apply.
