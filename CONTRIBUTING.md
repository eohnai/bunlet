# Build and test Bunlet

Install the full Xcode app with Swift 6. Run these commands from the repository root. Set `DEVELOPER_DIR` so the
build and tests use the same Xcode toolchain.

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
```

## Run from source

Quit any running copy of Bunlet, then build and launch the app.

```bash
bash scripts/run.sh
```

To build the bundle without launching it, run `bash scripts/run.sh --build-only`. The script prints the bundle path
to stdout and writes build messages to stderr. By default the bundle is under `${TMPDIR:-/private/tmp}/notch-pet-dev`.
Only builds with updates enabled link the Sparkle framework.

## Run the checks

Before you open a pull request, run the same code checks as CI from the repository root.

```bash
python3 scripts/check.py
```

It checks file sizes, lint rules, the event contract, the Swift tests and the app build. Compiler warnings fail it. It uses its own
build folder, so your running copy stays in place. `bash scripts/run.sh` still allows warnings while you work.

You can also run each check on its own. Check Swift file and folder sizes with Python 3 and Git.

```bash
python3 scripts/check-swift-size.py
```

The check reads your local copy of each tracked Swift file under `Sources/` and `Tests/`. Stage a new file to include
it in the scan. If you shorten or move an oversized file, update its [temporary ceiling](scripts/swift-size-exceptions.json).

Run the Swift tests with the same build directory as the app.

```bash
swift test --scratch-path "${TMPDIR:-/private/tmp}/notch-pet-dev/build"
```

Run the event contract check on its own. For the bridge check, quit Bunlet and build the bundle first.
The bridge check sends fictional events over a temporary local socket and runs independently of installed agent hooks.

```bash
python3 scripts/check-event-contract.py
bash scripts/run.sh --build-only
python3 scripts/check-event-bridge.py
```

After an island change, check a running copy. This uses fictional sessions and leaves your own Bunlet and agents alone.

```bash
python3 scripts/verify-app.py
```

[App verification](docs/specs/automation/app-verification.md) lists what it covers and what still needs a check by hand.

## Project documentation

Start with the [project status](docs/STATUS.md) for current work and the [spec index](docs/specs/README.md) for the
feature you're changing. Each spec lists its known problems under **Open work** and its design choices under
**Decisions**. The [architecture guide](docs/ARCHITECTURE.md) describes which modules own session state, agent
connections and pet playback. Read the
[Swift practices](docs/SWIFT-PRACTICES.md) before writing or reviewing Swift.
