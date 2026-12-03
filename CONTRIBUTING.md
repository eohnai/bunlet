# Build and test Bunlet

Bunlet uses SwiftUI and AppKit. Install full Xcode with Swift 6 and run the following commands from the repository
root. Select Xcode for this shell so the build and tests use the same compiler.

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

Run the Swift tests with the same build directory as the app.

```bash
swift test --scratch-path "${TMPDIR:-/private/tmp}/notch-pet-dev/build"
```

The event contract check runs on its own. For the bridge check, quit Bunlet and build the bundle first. The check
sends fictional events over a temporary local socket and leaves your agent hooks alone.

```bash
python3 scripts/check-event-contract.py
bash scripts/run.sh --build-only
python3 scripts/check-event-bridge.py
```

## Project documentation

Start with the [project status](docs/STATUS.md) for known issues and the [spec index](docs/specs/README.md) for the
feature you're changing. Each spec explains its design choices or links to an existing decision. The [architecture guide](docs/ARCHITECTURE.md)
describes which modules own session state, agent connections and pet playback. Read the
[Swift practices](docs/SWIFT-PRACTICES.md) before writing or reviewing Swift.
