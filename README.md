# Bunlet

Bunlet shows your local Codex, Claude Code and Cursor sessions in the MacBook notch. Open the island to see each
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

Start a coding session in ChatGPT, Claude's Code tab, the Cursor Agents window or a terminal. Bunlet connects to
installed agents automatically. For Claude Desktop, open the Code tab once to download its runtime. For Codex, accept
the hook review in ChatGPT or your terminal, then start a new session.

Open the Agents page in Bunlet Settings to check a connection or pause monitoring for an agent.

## Use the island

Hover over the notch or click it to open your sessions. Each row shows the agent and project, the latest prompt and
the time spent on the current turn. Click a row to return to the session. Bunlet can open the Codex thread in ChatGPT,
bring Claude Desktop forward or select a terminal pane when the agent reports one.

When sessions are grouped by project, click a project name to collapse its rows. Use the list button to see all
sessions in one list. A new approval or question expands its project. Permission shortcuts act on visible rows only.

With local responses enabled, you can approve Claude Code requests and answer its questions in the island.
Choose Bunlet under **Codex approval location** to respond to Codex requests in the island too. If a request
needs a terminal reply, its card lets you jump there.

The badges show the remaining allowance that Claude Code and Codex report. Hover over a badge to see when the limit
resets.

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
