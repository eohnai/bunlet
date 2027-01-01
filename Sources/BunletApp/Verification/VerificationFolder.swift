#if DEBUG
import Darwin
import EventBridge
import Foundation

/// The private temporary folder that `scripts/verify-app.py` creates for one test copy of Bunlet.
struct VerificationFolder {
    enum Refusal: String, Error {
        case path = "BUNLET_VERIFY_DIR must be a folder directly inside a temporary directory."
        case access = "BUNLET_VERIFY_DIR must be a real folder that only you can open."
        case length = "BUNLET_VERIFY_DIR is too long for a socket path."
        case preferences = "NOTCH_PET_PREFERENCES_SUITE must start with local.notchpet.verify."
    }

    static let suitePrefix = "local.notchpet.verify."
    /// A Unix socket path holds 103 bytes. This leaves room for the file names.
    static let pathLimit = 70

    let url: URL
    let suite: String

    init(path: String, suite: String?) throws {
        let given = URL(fileURLWithPath: path)
        let parent = Self.resolved(given.deletingLastPathComponent().path)
        let parents = ["/private/tmp", NSTemporaryDirectory()].map(Self.resolved)
        guard path.hasPrefix("/"), parents.contains(parent) else { throw Refusal.path }
        let folder = URL(fileURLWithPath: parent).appendingPathComponent(given.lastPathComponent, isDirectory: true)
        var info = stat()
        guard lstat(folder.path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR, info.st_uid == getuid(),
              info.st_mode & 0o7777 == 0o700 else { throw Refusal.access }
        guard folder.path.utf8.count <= Self.pathLimit else { throw Refusal.length }
        guard let suite, suite.hasPrefix(Self.suitePrefix), suite.count > Self.suitePrefix.count else {
            throw Refusal.preferences
        }
        url = folder
        self.suite = suite
    }

    /// Exits on a bad folder. Continuing would start a normal copy that uses the person's own setup.
    static let current: VerificationFolder? = {
        guard let path = getenv("BUNLET_VERIFY_DIR") else { return nil }
        do {
            return try VerificationFolder(path: String(cString: path),
                                          suite: getenv("NOTCH_PET_PREFERENCES_SUITE").map { String(cString: $0) })
        } catch {
            fputs(((error as? Refusal)?.rawValue ?? "Verification folder refused.") + "\n", stderr)
            exit(EX_CONFIG)
        }
    }()

    @MainActor var environment: AppEnvironment {
        let defaults = UserDefaults(suiteName: suite) ?? UserDefaults()
        // The fictional question comes from the Codex question tool, which needs consent.
        // Save it in this suite. Registered defaults are shared by every suite in the process.
        defaults.set(true, forKey: "agents.codex.answerQuestions")
        let support = url.appendingPathComponent("support", isDirectory: true)
        return AppEnvironment(defaults: defaults, support: support,
                              endpoint: BridgeEndpoint(directory: url.appendingPathComponent("socket").path),
                              tokenStore: support.appendingPathComponent("tokens-v1.json"), tokenFolders: [:],
                              usesPersonalSetup: false)
    }

    private static func resolved(_ path: String) -> String {
        guard let real = realpath(path, nil) else { return path }
        defer { free(real) }
        return String(cString: real)
    }
}
#endif
