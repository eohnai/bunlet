import Foundation

public enum UsageProviderError: Error, Equatable {
    case malformed, resourceLimit, invalidSource
}

/// Claude Code's `get_usage` control request, which returns the same account limits as its `/usage` screen
/// (decision 0041).
enum ClaudeUsageProvider {
    static let requestID = "bunlet-usage"
    static let request = Data((#"{"type":"control_request","request_id":"\#(requestID)","#
        + #""request":{"subtype":"get_usage","skip_behaviors":true}}"# + "\n").utf8)

    private struct Window: Decodable {
        let utilization: Double?
        let resets_at: String?
    }

    private struct Limits: Decodable {
        let five_hour: Window?
        let seven_day: Window?
    }

    private struct Usage: Decodable {
        let rate_limits_available: Bool
        let rate_limits: Limits?
    }

    private struct Response: Decodable {
        let subtype: String
        let request_id: String
        let error: String?
        let response: Usage?
    }

    private struct Message: Decodable {
        let response: Response
    }

    private struct Kind: Decodable {
        let type: String
    }

    /// Nil for any line that is not the answer to Bunlet's request. Only the fields above leave the line.
    static func windows(in line: Data) throws -> Result<[UsageWindow], UsageFailure>? {
        guard let kind = try? JSONDecoder().decode(Kind.self, from: line), kind.type == "control_response" else { return nil }
        let response = try JSONDecoder().decode(Message.self, from: line).response
        guard response.request_id == requestID else { return nil }
        guard response.subtype == "success" else {
            // A version from before the request answers "Unsupported control request subtype".
            let error = response.error?.lowercased() ?? ""
            return .failure(error.contains("support") || error.contains("unknown") ? .outdated : .sourceUnavailable)
        }
        guard let usage = response.response else { throw UsageProviderError.malformed }
        guard usage.rate_limits_available else { return .failure(.signedOut) }
        let windows = try [window("five_hour", minutes: 300, usage.rate_limits?.five_hour),
                           window("seven_day", minutes: 10_080, usage.rate_limits?.seven_day)].compactMap { $0 }
        return windows.isEmpty ? .failure(.awaitingSource) : .success(windows)
    }

    private static func window(_ id: String, minutes: Int, _ value: Window?) throws -> UsageWindow? {
        guard let used = value?.utilization else { return nil }
        guard used.isFinite, used >= 0 else { throw UsageProviderError.malformed }
        let resetsAtMs = try value?.resets_at.map { text in
            guard let date = date(text), date.timeIntervalSince1970 >= 0 else { throw UsageProviderError.malformed }
            return Int64(date.timeIntervalSince1970 * 1000)
        }
        // Use beyond the plan can report more than 100.
        return UsageWindow(id: id, usedPercent: min(used, 100), durationMinutes: minutes, resetsAtMs: resetsAtMs)
    }

    private static func date(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions.insert(.withFractionalSeconds)
        return formatter.date(from: text)
    }
}
