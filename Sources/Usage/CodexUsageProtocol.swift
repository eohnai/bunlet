import Foundation

/// Notifications invalidate a read. Only a matching response can supply quota.
public struct CodexUsageProtocol {
    private enum Invalidation { case none, limits, account }
    private enum Phase {
        case ready, initializing, reading(id: Int, invalidation: Invalidation), listening(lastID: Int), finished
    }

    public private(set) var observation: UsageObservation?
    public private(set) var failure: UsageFailure?
    private let sourceID: String
    private let live: Bool
    private var phase = Phase.ready
    private var bytesReceived = 0

    public init(sourceID: String, live: Bool = false) {
        self.sourceID = sourceID
        self.live = live
    }

    public mutating func start() -> Data {
        guard case .ready = phase else { return Data() }
        phase = .initializing
        return Data((#"{"id":1,"method":"initialize","params":{"clientInfo":{"name":"notch-pet-usage","version":"0.1.0"},"capabilities":{"experimentalApi":false}}}"# + "\n").utf8)
    }

    private mutating func read(_ id: Int) -> Data {
        phase = .reading(id: id, invalidation: .none)
        return Data("{\"id\":\(id),\"method\":\"account/rateLimits/read\",\"params\":{\"excludeResetCreditDetails\":true}}\n".utf8)
    }

    public mutating func receive(_ line: Data, receivedAtMs: Int64) throws -> [Data] {
        if case .finished = phase { return [] }
        observation = nil
        guard line.count <= UsageProcess.lineLimit, bytesReceived <= UsageProcess.outputLimit - line.count else {
            throw UsageProviderError.resourceLimit
        }
        bytesReceived += line.count
        struct Header: Decodable {
            struct ServerError: Decodable { let code: Int }
            let id: Int?
            let method: String?
            let error: ServerError?
        }
        let header: Header
        do { header = try JSONDecoder().decode(Header.self, from: line) }
        catch { throw UsageProviderError.malformed }
        if let method = header.method {
            guard live, header.id == nil else { return [] }
            return try notification(method, line: line, receivedAtMs: receivedAtMs)
        }
        guard let id = header.id else { return [] }
        switch phase {
        case .initializing where id == 1: break
        case .reading(let expected, let invalidation) where id == expected:
            if invalidation == .account { return [read(id + 1)] }
        default: return []
        }
        if header.error != nil {
            phase = .finished
            failure = .sourceUnavailable
            return []
        }
        guard let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              let result = object["result"] as? [String: Any] else { throw UsageProviderError.malformed }
        if case .initializing = phase {
            return [Data("{\"method\":\"initialized\"}\n".utf8), read(2)]
        }
        let raw = try JSONSerialization.data(withJSONObject: result)
        observation = try CodexUsageProvider.parse(raw, sourceID: sourceID, receivedAtMs: receivedAtMs)
        if case .reading(_, .limits) = phase { return [read(id + 1)] }
        phase = live ? .listening(lastID: id) : .finished
        return []
    }

    private mutating func notification(_ method: String, line: Data, receivedAtMs: Int64) throws -> [Data] {
        var invalidation = Invalidation.limits
        switch method {
        case "account/rateLimits/updated": break
        case "account/updated":
            guard let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                  let params = object["params"] as? [String: Any] else { throw UsageProviderError.malformed }
            let signedOut = params["authMode"] is NSNull
            // Routing discovery completes for the same owner. A missing authMode is not a sign-out.
            let mayHaveSwitched = params["authMode"] is String && params["reason"] as? String != "workspaceRoutingReady"
            if signedOut || mayHaveSwitched {
                observation = UsageObservation(provider: "codex", sourceID: sourceID, accountID: nil,
                                               receivedAtMs: receivedAtMs, measuredAtMs: nil, windows: [],
                                               failure: signedOut ? .signedOut : .accountChanged)
                if signedOut {
                    phase = .finished
                    return []
                }
                invalidation = .account
            }
        default: return []
        }
        switch phase {
        case .listening(let last): return [read(last + 1)]
        case .reading(let id, let current) where current != .account:
            phase = .reading(id: id, invalidation: invalidation)
        default: break
        }
        return []
    }
}
