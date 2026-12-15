import EventBridge
import Foundation

/// Read-only CLI command for Google sign-ins. The IDE and the desktop application cannot answer it.
public enum AntigravityUsageProvider {
    public static let sourceID = "agy-usage"

    public static func groupLabel(for window: UsageWindow) -> String? {
        if window.id.hasPrefix("gemini-") { return "Gemini" }
        if window.id.hasPrefix("3p-") { return "Claude/GPT" }
        return nil
    }

    public static func read(executableURL: URL) async -> UsageObservation {
        let environment = ProcessInfo.processInfo.environment.filter {
            ["HOME", "PATH", "USER", "TMPDIR", "LANG", "HTTPS_PROXY", "HTTP_PROXY", "NO_PROXY"].contains($0.key)
        }
        func run(_ arguments: [String], timeout: UInt64) async throws -> Data {
            let process = UsageProcess(executableURL: executableURL, arguments: arguments, environment: environment,
                                       directoryURL: FileManager.default.temporaryDirectory)
            return try await process.output(timeoutMs: timeout).get()
        }
        do {
            // Older releases can interpret an unknown command as a prompt.
            guard supportsUsage(try await run(["--version"], timeout: 3_000)) else { throw UsageFailure.outdated }
            let windows = try windows(in: await run(["usage", "--json"], timeout: 15_000))
            return UsageObservation(provider: Agent.antigravity.rawValue, sourceID: sourceID, accountID: nil,
                                    receivedAtMs: Int64(Date().timeIntervalSince1970 * 1000), measuredAtMs: nil,
                                    windows: windows, failure: nil)
        } catch {
            return .failed(.antigravity, sourceID: sourceID, error as? UsageFailure ?? .malformed)
        }
    }

    static func supportsUsage(_ data: Data) -> Bool {
        let words = String(decoding: data, as: UTF8.self).split(whereSeparator: \.isWhitespace)
        guard words.count == 1 || (words.count == 2 && ["agy", "antigravity"].contains(words[0].lowercased())),
              let word = words.last else { return false }
        let version = String(word.hasPrefix("v") ? word.dropFirst() : word)
        guard Agent.antigravity.isVersion(version), !version.contains("-") else { return false }
        return version.compare("1.5.22", options: .numeric) != .orderedAscending
    }

    private struct Response: Decodable {
        let status: String
        let command: Command
        struct Command: Decodable {
            let name: String
            let data: Payload
        }
        struct Payload: Decodable { let groups: [Group] }
        struct Group: Decodable { let buckets: [Bucket]? }
        struct Bucket: Decodable {
            let id: String
            let window: String?
            let remaining_fraction: Double?
            let reset_time: String?
        }
    }

    static func windows(in data: Data) throws -> [UsageWindow] {
        let result = try JSONDecoder().decode(Response.self, from: data)
        guard result.status == "SUCCESS", result.command.name == "usage" else { throw UsageFailure.malformed }
        var windows = [UsageWindow]()
        for group in result.command.data.groups {
            for bucket in group.buckets ?? [] {
                // Skip count-based quotas and unknown pools. Their denominator or meaning is unavailable.
                guard let fraction = bucket.remaining_fraction,
                      let period = bucket.window, let minutes = ["5h": 300, "weekly": 10_080][period],
                      bucket.id == "gemini-\(period)" || bucket.id == "3p-\(period)" else { continue }
                guard (0...1).contains(fraction), !windows.contains(where: { $0.id == bucket.id }) else {
                    throw UsageFailure.malformed
                }
                var reset: Int64?
                if let raw = bucket.reset_time, !raw.isEmpty {
                    let date = try? Date(raw, strategy: .iso8601.time(includingFractionalSeconds: true))
                    guard let value = date ?? (try? Date(raw, strategy: .iso8601)), value.timeIntervalSince1970 >= 0
                    else { throw UsageFailure.malformed }
                    if value.timeIntervalSince1970 > 0 { reset = Int64(value.timeIntervalSince1970 * 1_000) }
                }
                windows.append(UsageWindow(id: bucket.id, usedPercent: 100 - fraction * 100,
                                           durationMinutes: minutes, resetsAtMs: reset))
            }
        }
        guard !windows.isEmpty else { throw UsageFailure.awaitingSource }
        return windows
    }
}
