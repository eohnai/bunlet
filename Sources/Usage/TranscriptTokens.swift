import CryptoKit
import EventBridge
import Foundation

/// Tokens in one response or one day, split so cached context is never mistaken for new work (decision 0040).
public struct TokenUsage: Codable, Equatable, Sendable {
    /// Input that was neither read from nor written to the cache.
    public var input: Int64 = 0
    public var cacheWrite: Int64 = 0
    public var cacheRead: Int64 = 0
    public var output: Int64 = 0

    public var total: Int64 { fresh + cacheRead }
    /// Everything except context the agent read again from its cache.
    public var fresh: Int64 { input + cacheWrite + output }

    static let limit: Int64 = 1_000_000_000_000

    public init(input: Int64 = 0, cacheWrite: Int64 = 0, cacheRead: Int64 = 0, output: Int64 = 0) {
        self.input = input
        self.cacheWrite = cacheWrite
        self.cacheRead = cacheRead
        self.output = output
    }

    var isValid: Bool {
        [input, cacheWrite, cacheRead, output].allSatisfy { (0...Self.limit).contains($0) }
    }

    func merging(_ other: TokenUsage, _ combine: (Int64, Int64) -> Int64) -> TokenUsage {
        TokenUsage(input: combine(input, other.input), cacheWrite: combine(cacheWrite, other.cacheWrite),
                   cacheRead: combine(cacheRead, other.cacheRead), output: combine(output, other.output))
    }
}

/// One agent's tokens on one local calendar day, `yyyy-MM-dd`.
public struct TokenDay: Codable, Equatable, Sendable {
    public let day: String
    public let agent: Agent
    public internal(set) var usage: TokenUsage
    /// Tokens counted from the status line before decision 0040. They cannot be split into new and cached.
    public internal(set) var unsplit: Int64

    public internal(set) var models: [String: Int64]?

    public var total: Int64 { usage.total + unsplit }

    public init(day: String, agent: Agent, usage: TokenUsage, unsplit: Int64 = 0) {
        self.day = day
        self.agent = agent
        self.usage = usage
        self.unsplit = unsplit
    }
}

public struct TokenSnapshot: Equatable, Sendable {
    /// Ascending by day, then agent.
    public let days: [TokenDay]
    /// Agents whose newest counts could not be read, so a missing total must not look like zero.
    public let unreadable: Set<Agent>
    var recentOutput: [Int64: Int64] = [:]

    public func outputRate(at date: Date) -> Double? {
        let end = Int64(date.timeIntervalSince1970)
        let samples = recentOutput.filter { $0.key > end - 180 && $0.key <= end }
        guard !samples.isEmpty else { return nil }
        return Double(samples.values.reduce(0, +)) / 180
    }

    public init(days: [TokenDay] = [], unreadable: Set<Agent> = []) {
        self.days = days
        self.unreadable = unreadable
    }
}

/// One counted response. Holds no text, path, project or session name.
struct TokenResponse: Equatable, Sendable {
    /// One-way hash of the agent's own response identity.
    let id: String
    let timestampMs: Int64
    let usage: TokenUsage
    var model: String?
}

enum TranscriptLine: Equatable, Sendable {
    case ignored
    case response(TokenResponse)
    /// The line should hold counts, but not in a form Bunlet understands. The agent's format may have changed.
    case unreadable
}

/// Decodes only the fields named in decision 0040. A matching line also holds conversation text, which is never kept.
enum TranscriptParser {
    static func marker(for agent: Agent) -> Data? {
        switch agent {
        case .claude: Data(#""usage""#.utf8)
        case .codex: Data(#""token_count""#.utf8)
        case .cursor, .antigravity, .opencode: nil
        }
    }

    /// `codexTotal` is the running total of the previous record in the same file.
    static func parse(_ line: Data, agent: Agent, codexTotal: inout CodexTotal?) -> TranscriptLine {
        switch agent {
        case .claude: claude(line)
        case .codex: codex(line, previous: &codexTotal)
        case .cursor, .antigravity, .opencode: .ignored
        }
    }

    // MARK: Claude Code

    private struct Kind: Decodable {
        let type: String?
    }

    private struct ClaudeRow: Decodable {
        struct Message: Decodable {
            struct Usage: Decodable {
                let input_tokens: Int64?
                let cache_creation_input_tokens: Int64?
                let cache_read_input_tokens: Int64?
                let output_tokens: Int64?
            }
            let id: String?
            let model: String?
            let usage: Usage?
        }
        let timestamp: String?
        let requestId: String?
        let message: Message?
    }

    private static func claude(_ line: Data) -> TranscriptLine {
        let decoder = JSONDecoder()
        // The marker can also appear inside a prompt or a tool result, which says nothing about the format.
        guard (try? decoder.decode(Kind.self, from: line))?.type == "assistant" else { return .ignored }
        guard let row = try? decoder.decode(ClaudeRow.self, from: line), let message = row.message else { return .unreadable }
        // Claude Code writes its own notices, such as API errors, as assistant lines with no real response.
        if message.model == "<synthetic>" { return .ignored }
        guard let usage = message.usage else { return .ignored }
        guard usage.input_tokens != nil, usage.output_tokens != nil,
              let id = message.id ?? row.requestId, !id.isEmpty, let time = row.timestamp.flatMap(milliseconds) else {
            return .unreadable
        }
        return response(id: "claude:" + id, model: modelName(message.model), timestampMs: time, usage: TokenUsage(
            input: usage.input_tokens ?? 0, cacheWrite: usage.cache_creation_input_tokens ?? 0,
            cacheRead: usage.cache_read_input_tokens ?? 0, output: usage.output_tokens ?? 0))
    }

    static func modelName(_ name: String?) -> String? {
        guard let name, (1...80).contains(name.utf8.count),
              name.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "._-:".contains($0)) }),
              name.first?.isLetter == true, !name.contains("..") else { return nil }
        return name
    }

    static func updateModel(_ line: Data, current: inout String?) {
        struct Context: Decodable {
            struct Payload: Decodable { let model: String? }
            let payload: Payload?
        }
        let decoder = JSONDecoder()
        guard (try? decoder.decode(Kind.self, from: line))?.type == "turn_context" else { return }
        current = modelName((try? decoder.decode(Context.self, from: line))?.payload?.model)
    }

    // MARK: Codex

    struct CodexTotal: Codable, Equatable, Sendable {
        let input: Int64
        let output: Int64
    }

    private struct CodexKind: Decodable {
        struct Payload: Decodable {
            struct Info: Decodable {}
            let type: String?
            let info: Info?
        }
        let type: String?
        let payload: Payload?
    }

    private struct CodexRow: Decodable {
        struct Payload: Decodable {
            struct Info: Decodable {
                struct Usage: Decodable {
                    let input_tokens: Int64
                    let cached_input_tokens: Int64?
                    let cache_write_input_tokens: Int64?
                    let output_tokens: Int64
                }
                let total_token_usage: Usage
                let last_token_usage: Usage
            }
            let info: Info
        }
        let timestamp: String
        let payload: Payload
    }

    /// A record counts its last response when the running total changed. The growth of the total is not used, because a
    /// forked session starts from its parent's total.
    private static func codex(_ line: Data, previous: inout CodexTotal?) -> TranscriptLine {
        let decoder = JSONDecoder()
        guard let kind = try? decoder.decode(CodexKind.self, from: line), kind.type == "event_msg",
              kind.payload?.type == "token_count" else { return .ignored }
        // A record without `info` reports rate limits only.
        if kind.payload?.info == nil { return .ignored }
        guard let row = try? decoder.decode(CodexRow.self, from: line), let time = milliseconds(row.timestamp) else {
            return .unreadable
        }
        let total = CodexTotal(input: row.payload.info.total_token_usage.input_tokens,
                               output: row.payload.info.total_token_usage.output_tokens)
        guard total != previous else { return .ignored }
        previous = total
        let last = row.payload.info.last_token_usage
        let cached = last.cached_input_tokens ?? 0, written = last.cache_write_input_tokens ?? 0
        // Codex counts cached tokens inside its input, so they are taken out before the parts are added up.
        guard cached >= 0, written >= 0, last.input_tokens >= cached, last.input_tokens - cached >= written else {
            return .unreadable
        }
        return response(id: "codex:\(row.timestamp):\(total.input):\(total.output)", timestampMs: time, usage: TokenUsage(
            input: last.input_tokens - cached - written, cacheWrite: written, cacheRead: cached, output: last.output_tokens))
    }

    // MARK: Shared

    private static func response(id: String, model: String? = nil, timestampMs: Int64, usage: TokenUsage) -> TranscriptLine {
        guard usage.isValid else { return .unreadable }
        guard usage.total > 0 else { return .ignored }
        return .response(TokenResponse(id: hash(id), timestampMs: timestampMs, usage: usage, model: model))
    }

    static func hash(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    private static func milliseconds(_ text: String) -> Int64? {
        guard text.utf8.count <= 40 else { return nil }
        let date = (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
            ?? (try? Date(text, strategy: Date.ISO8601FormatStyle()))
        return date.map { Int64(($0.timeIntervalSince1970 * 1000).rounded()) }
    }
}
