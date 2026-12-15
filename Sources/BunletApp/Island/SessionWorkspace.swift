import Darwin
import Foundation

struct SessionWorkspace: Equatable, Sendable {
    let branch: String
    let isWorktree: Bool

    private static let maxDepth = 32
    private static let maxBytes = 1_024

    static func lookup(directory: String) async -> SessionWorkspace? {
        guard directory.hasPrefix("/"), directory.utf8.count < Int(PATH_MAX),
              !directory.utf8.contains(0), !Task.isCancelled, let resolved = realpath(directory, nil) else { return nil }
        defer { free(resolved) }
        var folder = URL(fileURLWithFileSystemRepresentation: resolved, isDirectory: true, relativeTo: nil)
        guard isLocalDirectory(folder) else { return nil }
        for _ in 0..<maxDepth {
            guard !Task.isCancelled else { return nil }
            let marker = folder.appendingPathComponent(".git", isDirectory: false)
            var info = stat()
            if lstat(marker.path, &info) == 0 {
                switch info.st_mode & S_IFMT {
                case S_IFDIR:
                    return readHead(in: marker, isWorktree: false)
                case S_IFREG:
                    guard let pointer = line(at: marker), pointer.hasPrefix("gitdir: ") else { return nil }
                    let path = String(pointer.dropFirst("gitdir: ".count))
                    let metadata = URL(fileURLWithPath: path, isDirectory: true, relativeTo: folder).absoluteURL.standardized
                    guard !path.isEmpty, metadata.pathComponents.contains(".git"),
                          isLocalDirectory(metadata) else { return nil }
                    let linked = metadata.deletingLastPathComponent().lastPathComponent == "worktrees"
                        && line(at: metadata.appendingPathComponent("commondir")) == "../.."
                    return readHead(in: metadata, isWorktree: linked)
                default:
                    return nil
                }
            }
            guard errno == ENOENT, folder.path != "/" else { return nil }
            folder.deleteLastPathComponent()
        }
        return nil
    }

    private static func isLocalDirectory(_ url: URL) -> Bool {
        let values = try? url.resourceValues(forKeys: [.volumeIsLocalKey, .isDirectoryKey])
        return values?.volumeIsLocal == true && values?.isDirectory == true
    }

    private static func readHead(in metadata: URL, isWorktree: Bool) -> SessionWorkspace? {
        guard let head = line(at: metadata.appendingPathComponent("HEAD")) else { return nil }
        let prefix = "ref: refs/heads/"
        if head.hasPrefix(prefix) {
            let name = String(head.dropFirst(prefix.count))
            guard !name.isEmpty, !name.hasPrefix("-"), !name.hasSuffix("."), !name.contains(".."),
                  !name.contains("@{"), !name.contains(where: { " ~^:?*[\\".contains($0) }),
                  name.split(separator: "/", omittingEmptySubsequences: false).allSatisfy({
                      !$0.isEmpty && !$0.hasPrefix(".") && !$0.hasSuffix(".lock")
                  }) else { return nil }
            return Self(branch: name, isWorktree: isWorktree)
        }
        guard [40, 64].contains(head.utf8.count), head.allSatisfy({ $0.isASCII && $0.isHexDigit }) else { return nil }
        return Self(branch: "Detached · \(head.prefix(7))", isWorktree: isWorktree)
    }

    private static func line(at url: URL) -> String? {
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW_ANY | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_uid == getuid(),
              info.st_size > 0, info.st_size <= maxBytes else { return nil }
        var bytes = [UInt8](repeating: 0, count: maxBytes + 1)
        guard read(fd, &bytes, bytes.count) == info.st_size,
              var text = String(bytes: bytes.prefix(Int(info.st_size)), encoding: .utf8) else { return nil }
        if text.last?.isNewline == true { text.removeLast() }
        guard text.rangeOfCharacter(from: .controlCharacters.union(.newlines)) == nil else { return nil }
        return text
    }
}
