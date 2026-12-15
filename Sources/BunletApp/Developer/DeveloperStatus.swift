import Darwin
import Foundation

struct DeveloperStatus: Decodable, Equatable, Sendable, Identifiable {
    enum Kind: String, Decodable {
        case build, tests, ci, pullRequest

        var label: String {
            switch self {
            case .build: "Build"
            case .tests: "Tests"
            case .ci: "CI"
            case .pullRequest: "PR"
            }
        }
    }

    enum Status: String, Decodable {
        case queued, running, passed, failed, cancelled
        case open, approved, changesRequested, merged, closed

        var label: String { self == .changesRequested ? "Changes requested" : rawValue.capitalized }
    }

    struct ID: Hashable {
        let project: String
        let kind: Kind
        let name: String
    }

    let project: String
    let kind: Kind
    let name: String
    let status: Status
    let updatedAt: Date
    let url: URL?
    var id: ID { ID(project: project, kind: kind, name: name) }

    var valid: Bool {
        guard project.hasPrefix("/"), project.utf8.count < Int(PATH_MAX),
              !name.trimmingCharacters(in: .whitespaces).isEmpty, name.utf8.count <= 120,
              (project + name).rangeOfCharacter(from: .controlCharacters.union(.newlines)) == nil else { return false }
        let review = [.open, .approved, .changesRequested, .merged, .closed].contains(status)
        guard review == (kind == .pullRequest) else { return false }
        guard let url else { return true }
        guard url.scheme == "https", url.host == "github.com", url.user == nil, url.password == nil,
              url.port == nil, url.query == nil, url.fragment == nil, url.absoluteString.utf8.count <= 512 else { return false }
        let path = url.pathComponents
        guard path.count >= 5, let number = path.last, Int(number).map({ $0 > 0 }) == true,
              path[1] != "..", path[2] != ".." else { return false }
        if kind == .pullRequest { return path.count == 5 && path[3] == "pull" }
        return path.count == 6 && path[3] == "actions" && path[4] == "runs"
    }
}

enum DeveloperStatusFile {
    static let location = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/NotchPet/developer-status.json")
    static let byteLimit = 65_536
    static let recordLimit = 100

    enum Result: Equatable, Sendable {
        case missing, invalid, loaded([DeveloperStatus])
    }

    /// Watch the directory because the helper replaces its file atomically.
    static func observe(_ directory: URL, notify: @escaping @Sendable () -> Void) -> DispatchSourceFileSystemObject? {
        let fd = open(directory.path, O_EVTONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW_ANY)
        guard fd >= 0 else { return nil }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete])
        source.setEventHandler(handler: notify)
        source.setCancelHandler { close(fd) }
        source.resume()
        return source
    }

    static func load(_ url: URL = location) async -> Result {
        let fd = open(url.path, O_RDONLY | O_CLOEXEC | O_NONBLOCK | O_NOFOLLOW_ANY)
        guard fd >= 0 else { return errno == ENOENT ? .missing : .invalid }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_uid == getuid(),
              info.st_size > 0, info.st_size <= byteLimit else { return .invalid }
        var bytes = [UInt8](repeating: 0, count: Int(info.st_size) + 1)
        guard read(fd, &bytes, bytes.count) == info.st_size else { return .invalid }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let records = try? decoder.decode([DeveloperStatus].self, from: Data(bytes.dropLast())),
              records.count <= recordLimit, records.allSatisfy(\.valid) else { return .invalid }
        let latest = Dictionary(records.map { ($0.id, $0) }, uniquingKeysWith: { $0.updatedAt > $1.updatedAt ? $0 : $1 })
        return .loaded(latest.values.sorted { $0.updatedAt > $1.updatedAt })
    }
}
