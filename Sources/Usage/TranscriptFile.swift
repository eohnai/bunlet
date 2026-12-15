import Darwin
import EventBridge
import Foundation

/// How far Bunlet has read in one transcript. The file is named only by a hash of its path.
struct TranscriptPosition: Codable, Equatable, Sendable {
    var inode: UInt64
    var offset: Int64
    var modifiedMs: Int64
    var codexModel: String?
    var codexTotal: TranscriptParser.CodexTotal?
}

/// Reads the complete lines added to a transcript since the last position. Opens files read-only.
enum TranscriptFile {
    static let lineLimit = 16 * 1024 * 1024
    private static let chunkSize = 256 * 1024

    /// Transcripts under `root` changed since `modifiedMs`. `root` may be a link, but links inside it are never followed.
    static func find(in root: URL, modifiedSinceMs: Int64) -> [URL] {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .contentModificationDateKey]
        guard let path = realPath(root.path),
              let files = FileManager.default.enumerator(at: URL(fileURLWithPath: path, isDirectory: true),
                                                         includingPropertiesForKeys: Array(keys)) else { return [] }
        return files.compactMap { item in
            guard let url = item as? URL, url.pathExtension == "jsonl",
                  let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true,
                  let modified = values.contentModificationDate,
                  Int64(modified.timeIntervalSince1970 * 1000) >= modifiedSinceMs else { return nil }
            return url
        }
    }

    /// Returns the new position, or nil if the file is not a readable transcript inside `root`.
    static func read(_ url: URL, root: URL, agent: Agent, from saved: TranscriptPosition?, lineLimit: Int = lineLimit,
                     onLine: (TranscriptLine) -> Void) -> TranscriptPosition? {
        guard let marker = TranscriptParser.marker(for: agent), url.pathExtension == "jsonl",
              let folder = realPath(root.path), let path = realPath(url.path), path.hasPrefix(folder + "/") else { return nil }
        let fd = open(path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_uid == getuid() else { return nil }

        var position = TranscriptPosition(inode: UInt64(info.st_ino), offset: 0, modifiedMs: 0, codexTotal: nil)
        // A replaced or shortened file is read again from the start. Response IDs keep it from counting twice.
        if let saved, saved.inode == position.inode, saved.offset <= info.st_size { position = saved }
        position.modifiedMs = Int64(info.st_mtimespec.tv_sec) * 1000 + Int64(info.st_mtimespec.tv_nsec) / 1_000_000

        var line = Data(), chunk = [UInt8](repeating: 0, count: chunkSize)
        var next = position.offset, tooLong = false
        while true {
            let count = pread(fd, &chunk, chunkSize, next)
            if count < 0, errno == EINTR { continue }
            guard count > 0 else { return position }
            next += Int64(count)
            var start = 0
            while start < count {
                let newline = newline(in: chunk, from: start, to: count)
                let end = newline ?? count
                if line.count + end - start > lineLimit {
                    tooLong = true
                    line = Data()
                } else if !tooLong {
                    line.append(contentsOf: chunk[start..<end])
                }
                guard newline != nil else { break }
                if !tooLong {
                    if agent == .codex, contains(line, contextMarker) {
                        TranscriptParser.updateModel(line, current: &position.codexModel)
                    }
                    if contains(line, marker) {
                        let parsed = TranscriptParser.parse(line, agent: agent, codexTotal: &position.codexTotal)
                        if agent == .codex, case .response(var response) = parsed {
                            response.model = position.codexModel
                            onLine(.response(response))
                        } else {
                            onLine(parsed)
                        }
                    }
                }
                line.removeAll(keepingCapacity: line.count <= chunkSize)
                tooLong = false
                start = end + 1
                // A line still being written has no newline yet, so it is read again next time.
                position.offset = next - Int64(count) + Int64(start)
            }
        }
    }

    private static func newline(in bytes: [UInt8], from start: Int, to end: Int) -> Int? {
        bytes.withUnsafeBytes { bytes in
            guard let first = bytes.baseAddress, let found = memchr(first + start, 10, end - start) else { return nil }
            return UnsafeRawPointer(found) - first
        }
    }

    private static let contextMarker = Data(#""turn_context""#.utf8)

    private static func contains(_ line: Data, _ marker: Data) -> Bool {
        line.withUnsafeBytes { bytes in
            marker.withUnsafeBytes { text in
                guard let start = bytes.baseAddress, let wanted = text.baseAddress else { return false }
                return memmem(start, bytes.count, wanted, text.count) != nil
            }
        }
    }

    static func realPath(_ path: String) -> String? {
        guard let resolved = realpath(path, nil) else { return nil }
        defer { free(resolved) }
        return String(cString: resolved)
    }
}
