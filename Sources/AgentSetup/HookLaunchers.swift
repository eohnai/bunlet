import Darwin
import Foundation

/// Small scripts that agent hooks run instead of a helper inside the app (decision 0043). Each start of Bunlet points
/// them at its own helpers, so hook entries stay the same when Bunlet moves or another copy of it starts.
public enum HookLaunchers {
    /// Under Application Support. The path must not contain a helper's name, because setup treats any other command
    /// that contains one as a lookalike.
    public static let folder = "NotchPet/Launchers"
    /// The status-line helper is only ever removed (decision 0041), so it gets no launcher.
    public static let helperNames = ["NotchPetHook", "NotchPetActionHook"]
    static let mode: mode_t = 0o700

    static func script(helper: String) -> Data? {
        guard helper != "/", HookFileDirectory.validAbsolutePath(helper) else { return nil }
        let quoted = "'" + helper.replacingOccurrences(of: "'", with: "'\"'\"'") + "'"
        return Data("""
        #!/bin/sh
        # Bunlet rewrites this file each time it starts. Agent hooks run it, so they keep working when Bunlet moves.
        helper=\(quoted)
        # Without that copy of Bunlet, print nothing: the agent carries on as if no hook had answered.
        [ -x "$helper" ] || exit 0
        exec "$helper" "$@"

        """.utf8)
    }

    /// Points each launcher in `directory` at the helper of the same name in `helpers`. An identical launcher is left
    /// alone, so starting the same copy again writes nothing.
    public static func install(in directory: URL, helpers: URL) throws {
        let folder = try HookFileDirectory(directory, create: true, privateDirectory: true)
        for name in helperNames {
            guard let script = script(helper: helpers.appendingPathComponent(name).path) else {
                throw ProviderSetupFailure.unsafePath
            }
            // An unreadable or unsafe file is replaced, never run or followed.
            if let current = try? folder.read(name), current.data == script, current.mode == mode { continue }
            try folder.replace(script, name: name, mode: mode)
        }
    }
}
