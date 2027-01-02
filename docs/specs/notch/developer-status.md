---
summary: Statistics shows local build, test, CI, and pull request results from a user-supplied file.
---

# Builds and reviews

Enable **Settings → Statistics → Developer → Show builds and reviews**. The newest result for each project, kind,
and name appears with its timestamp. Projects that match a listed session’s working directory appear first.
The first four results are visible. Use **Show all** for the rest. A link opens the reported GitHub Actions
run or pull request in your browser. Bunlet never signs in to a provider or polls a remote service.

## Publish results

From the project you want to track, run the helper with the command you already use.
These examples assume your shell is in the Bunlet checkout. Use an absolute path to the helper from another project.

```sh
python3 scripts/bunlet-status.py build --name Debug -- swift build
python3 scripts/bunlet-status.py tests --name Unit -- swift test
```

Add `--notify-failure` before `--` for a macOS notification on failure. This uses the system AppleScript
notification service, subject to its notification permissions and Focus. The notification carries no project,
command or output text. Bunlet’s agent alert rules do not govern these separate helper notifications.

The helper passes the arguments after `--` directly to the executable and preserves its exit code.
It publishes **Running**, then **Passed**, **Failed**, or **Cancelled**. Neither the arguments nor output go
into the file. A reporting error leaves the command's exit code intact. If you stop the helper abruptly, the last
entry can still say **Running**. Check the timestamp and publish the corrected status.

An existing integration can publish a known result without running a command. Supply `--project /absolute/path`
to associate it with another directory. Links are optional. Use your actual repository and run or review number.

```sh
python3 scripts/bunlet-status.py ci --name macOS --status passed --url https://github.com/example/app/actions/runs/42
python3 scripts/bunlet-status.py pullRequest --name '#8' --status approved --url https://github.com/example/app/pull/8
```

## Refresh a GitHub pull request

From the project directory, run `python3 /path/to/bunlet/scripts/bunlet-github.py OWNER/REPO 42` with the
repository name and pull request number. It uses the existing GitHub CLI login to read that PR and up to
30 GitHub Actions runs for its current head commit. The helper publishes the latest supported result per
workflow, chosen by run number and attempt. Unknown conclusions are skipped. The timestamp records when you fetched the snapshot.
Older snapshots stay in the file until replaced or evicted. Run it again to refresh. The app never starts
the CLI or reads its credentials.

## Local file

The helper atomically replaces `~/Library/Application Support/NotchPet/developer-status.json`.
Other integrations can write the same JSON array. Each result needs an absolute project path, a short name
(up to 120 UTF-8 bytes), a kind, a matching status, and a UTC timestamp.

```json
[{"project":"/Users/example/app","name":"Debug","kind":"build","status":"passed","updatedAt":"2026-12-15T09:00:00Z"}]
```

| Kind | Status |
| --- | --- |
| `build`, `tests`, `ci` | `queued`, `running`, `passed`, `failed`, `cancelled` |
| `pullRequest` | `open`, `approved`, `changesRequested`, `merged`, `closed` |

The reader accepts regular files owned by the current user, with no symlinks, at most 100 records, and at most
64 KiB. Invalid input shows an error. The helper drops the oldest results to fit those limits. If the folder
does not exist when you open Statistics, click **Refresh** after publishing your first result.

## Open work

- [ ] Publish two overlapping builds for the same project. Check that finishing the older build leaves the newer result visible.

## Decisions

- Use the highest run number per workflow and then the highest attempt. An older run can finish later.

- Watch the local directory only while the control is visible. Atomic replacements update the view without
  a background poll. **Refresh** also reads manual in-place changes.
- Keep command execution in a separate, user-invoked helper. The app only reads explicit results. Session
  activity does not establish that a build or test passed. CI and pull request records come from an explicit CLI refresh or an external
  publisher. Build failures appear in Statistics and do not open the island automatically.
