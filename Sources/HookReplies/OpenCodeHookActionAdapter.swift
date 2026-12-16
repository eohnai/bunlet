import EventBridge
import Foundation

/// A private exchange with Bunlet's plugin. No request details leave the plugin until consent is confirmed.
public enum OpenCodeHookActionAdapter {
    static let probe = Data("{\"opencode\":1}\n".utf8)
    static let formProbe = Data("{\"opencodeForm\":1}\n".utf8)
    static let ready = Data("ready\n".utf8)

    struct Details: Codable {
        let action: String
        let resources: [String]

        var valid: Bool {
            func meaningful(_ value: String) -> Bool {
                !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !value.contains("\0")
            }
            return meaningful(action) && action.utf8.count <= ActionProtocol.identityLimit &&
                !resources.isEmpty && resources.count <= 32 && resources.allSatisfy(meaningful)
        }
    }

    private struct Request: Decodable {
        let sessionID: String
        let id: String
        let action: String
        let resources: [String]
    }

    public static func offer(raw: Data, nowMs: Int64) throws -> ActionOffer? {
        let request = try ActionProtocol.decode(raw, as: Request.self)
        let details = Details(action: request.action, resources: request.resources)
        guard details.valid else { return nil }
        let value = ActionOffer(version: 1, id: UUID(), provider: .opencode, sessionID: request.sessionID,
                                turnID: nil, toolUseID: "permission:" + request.id, toolName: "Permission",
                                kind: .permission, capturedAtMs: nowMs, input: try JSONEncoder().encode(details), questions: [])
        return ActionProtocol.valid(value, nowMs: nowMs) ? value : nil
    }

    static func valid(_ offer: ActionOffer) -> Bool {
        guard offer.turnID == nil, offer.toolName == "Permission",
              let id = offer.toolUseID, id.hasPrefix("permission:"), id != "permission:",
              let data = offer.input, let details = try? ActionProtocol.decode(data, as: Details.self) else { return false }
        return details.valid
    }

    static func providerOutput(for decision: ActionDecision, offer: ActionOffer) throws -> Data? {
        guard offer.provider == .opencode, ActionProtocol.valid(decision, for: offer) else {
            throw BridgeError.invalidMessage
        }
        if decision.choice == .cancel { return nil }
        if offer.kind == .question { return try OpenCodeFormAdapter.output(decision, for: offer) }
        return decision.choice == .approveOnce ? Data("once\n".utf8) : nil
    }

    public static func run(endpoint: BridgeEndpoint = .standard, form: Bool = false) {
        let makeOffer = form ? OpenCodeFormAdapter.offer(raw:nowMs:) : offer(raw:nowMs:)
        ActionHookRunner.run(endpoint: endpoint, offer: makeOffer, output: providerOutput(for:offer:)) { fd in
            try ActionSocketIO.write(fd, frame: form ? formProbe : probe)
            guard try ActionSocketIO.read(fd, timeoutMs: ActionSocketIO.handshakeMs) == ready else {
                throw BridgeError.unavailable
            }
            try ActionSocketIO.writeProviderOutput(ready)
        }
    }
}
