import Darwin
import Foundation

/// Runs an agent's own program for one usage read. It exchanges JSON lines with bounded size and time, and the program
/// never outlives the read.
struct UsageProcess {
    enum Step<Value> {
        case send(Data)
        case finish(Result<Value, UsageFailure>)
    }

    static let outputLimit = 1_048_576
    static let lineLimit = 262_144

    let executableURL: URL
    let arguments: [String]
    let environment: [String: String]
    var directoryURL: URL?
    /// How long the program may take to exit by itself once its input closes. Claude Code saves its own files then.
    var exitGraceMs: UInt64 = 0

    func exchange<Value>(timeoutMs: UInt64, input first: Data,
                         receive: (Data) throws -> Step<Value>) -> Result<Value, UsageFailure> {
        let process = Process()
        let input = Pipe()
        let output = Pipe()
        let readFD = output.fileHandleForReading.fileDescriptor
        let writeFD = input.fileHandleForWriting.fileDescriptor
        defer {
            try? input.fileHandleForWriting.close()
            try? input.fileHandleForReading.close()
            end(process)
            try? output.fileHandleForWriting.close()
            try? output.fileHandleForReading.close()
        }
        guard !Task.isCancelled, executableURL.isFileURL,
              fcntl(readFD, F_SETFL, O_NONBLOCK) == 0,
              fcntl(writeFD, F_SETFL, O_NONBLOCK) == 0,
              fcntl(writeFD, F_SETNOSIGPIPE, 1) == 0 else { return .failure(.sourceUnavailable) }
        process.executableURL = executableURL
        process.arguments = arguments
        process.environment = environment
        if let directoryURL { process.currentDirectoryURL = directoryURL }
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let deadline = DispatchTime.now().uptimeNanoseconds + timeoutMs * 1_000_000
        do { try process.run() } catch { return .failure(.sourceUnavailable) }
        try? input.fileHandleForReading.close()
        try? output.fileHandleForWriting.close()
        var pending = first
        var offset = 0
        var buffer = Data()
        var total = 0
        var bytes = [UInt8](repeating: 0, count: 8192)
        while !Task.isCancelled {
            guard DispatchTime.now().uptimeNanoseconds < deadline else { return .failure(.timedOut) }
            if offset < pending.count {
                let count = pending.withUnsafeBytes {
                    guard let base = $0.baseAddress else { return -1 }
                    return Darwin.write(writeFD, base.advanced(by: offset), pending.count - offset)
                }
                if count > 0 { offset += count }
                else if errno != EAGAIN && errno != EINTR { return .failure(.sourceUnavailable) }
            }
            let count = bytes.withUnsafeMutableBytes { Darwin.read(readFD, $0.baseAddress, $0.count) }
            if count > 0 {
                total += count
                guard total <= Self.outputLimit else { return .failure(.malformed) }
                buffer.append(contentsOf: bytes.prefix(count))
                while let newline = buffer.firstIndex(of: 10) {
                    let line = Data(buffer.prefix(upTo: newline))
                    buffer.removeSubrange(...newline)
                    do {
                        switch try receive(line) {
                        case .send(let data): pending.append(data)
                        case .finish(let result): return result
                        }
                    } catch { return .failure(.malformed) }
                }
                guard buffer.count <= Self.lineLimit else { return .failure(.malformed) }
            } else if count == 0 { return .failure(.sourceUnavailable) }
            else if errno != EAGAIN && errno != EINTR { return .failure(.sourceUnavailable) }
            var descriptors = [pollfd(fd: readFD, events: Int16(POLLIN), revents: 0),
                               pollfd(fd: writeFD, events: offset < pending.count ? Int16(POLLOUT) : 0, revents: 0)]
            _ = poll(&descriptors, 2, 20)
        }
        return .failure(.sourceUnavailable)
    }

    private func end(_ process: Process) {
        guard process.isRunning else { return }
        let deadline = DispatchTime.now().uptimeNanoseconds + exitGraceMs * 1_000_000
        while process.isRunning, DispatchTime.now().uptimeNanoseconds < deadline { usleep(20_000) }
        if process.isRunning { _ = kill(process.processIdentifier, SIGKILL) }
    }
}
