import Darwin
import EventBridge
import Foundation

/// One stdio client. Keep servicing ping and cancellation while a question is open.
public final class QuestionToolServer {
    private typealias Object = QuestionTool.Object
    private enum Phase { case initial, initializing, ready }
    private struct Pending {
        let id: NSObject
        let offer: ActionOffer
        let socket: Int32
        let deadline: DispatchTime
    }

    private let provider: Agent
    private let endpoint: BridgeEndpoint
    private let output: (Data) throws -> Void
    private var phase = Phase.initial
    private var pending: Pending?

    init(provider: Agent, endpoint: BridgeEndpoint, output: @escaping (Data) throws -> Void) {
        self.provider = provider
        self.endpoint = endpoint
        self.output = output
    }

    public static func run(provider: String) {
        guard let agent = Agent(rawValue: provider), agent.usesQuestionTool else { return }
        let server = QuestionToolServer(provider: agent, endpoint: .standard, output: ActionSocketIO.writeProviderOutput)
        try? server.serve(input: STDIN_FILENO)
    }

    func serve(input: Int32) throws {
        defer { clear() }
        var line = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while true {
            let current = pending
            var descriptors = [pollfd(fd: input, events: Int16(POLLIN), revents: 0),
                               pollfd(fd: current?.socket ?? -1, events: Int16(POLLIN), revents: 0)]
            let timeout = current.map { call -> Int32 in
                let now = DispatchTime.now().uptimeNanoseconds
                let end = call.deadline.uptimeNanoseconds
                return now < end ? Int32(clamping: (end - now) / 1_000_000 + 1) : 0
            } ?? -1
            let count = poll(&descriptors, 2, timeout)
            if count < 0 && errno == EINTR { continue }
            guard count >= 0 else { return }
            if descriptors[0].revents != 0 {
                let size = Darwin.read(input, &buffer, buffer.count)
                if size < 0 && errno == EINTR { continue }
                guard size > 0 else { return }
                for byte in buffer.prefix(size) {
                    if byte == 10 {
                        try receive(line)
                        line.removeAll(keepingCapacity: true)
                    } else {
                        guard line.count < ActionSocketIO.frameLimit else { return }
                        line.append(byte)
                    }
                }
            }
            guard let current, current.offer.id == pending?.offer.id else { continue }
            if current.deadline <= .now() {
                clear()
                try unavailable(current.id)
            } else if descriptors[1].revents != 0 {
                try finish(current)
            }
        }
    }

    private func clear() {
        if let pending { Darwin.close(pending.socket) }
        pending = nil
    }

    private func receive(_ line: Data) throws {
        guard (try? HookConfigurationJSON(data: line)) != nil,
              let message = (try? JSONSerialization.jsonObject(with: line)) as? Object else {
            return try error(NSNull(), -32700, "Parse error")
        }
        guard message["jsonrpc"] as? String == "2.0", let method = message["method"] as? String else {
            return try error(NSNull(), -32600, "Invalid request")
        }
        let params = message["params"] as? Object
        if message["id"] == nil {
            if method == "notifications/initialized", phase == .initializing { phase = .ready }
            if method == "notifications/cancelled", let id = Self.identifier(params?["requestId"]), pending?.id == id {
                clear()
            }
            return
        }
        guard let id = Self.identifier(message["id"]), pending?.id != id else {
            return try error(NSNull(), -32600, "Invalid or duplicate request ID")
        }
        if method == "ping" { return try result(id, [:]) }
        if method == "initialize", phase == .initial {
            guard let version = params?["protocolVersion"] as? String else { return try error(id, -32602, "Missing version") }
            let versions = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]
            phase = .initializing
            return try result(id, ["protocolVersion": versions.contains(version) ? version : versions[0],
                                   "capabilities": ["tools": Object()], "serverInfo": ["name": "bunlet", "version": "1.0"]])
        }
        guard phase == .ready else { return try error(id, -32002, "Initialize first") }
        switch method {
        case "tools/list": try result(id, ["tools": [QuestionTool.definition]])
        case "tools/call":
            guard params?["name"] as? String == "ask_user", let args = params?["arguments"] as? Object,
                  let offer = try? QuestionTool.offer(args, provider: provider, now: Int64(Date().timeIntervalSince1970 * 1000)) else {
                return try error(id, -32602, "Invalid tool or question fields")
            }
            guard pending == nil, let socket = try? QuestionTool.open(offer, endpoint: endpoint) else {
                return try unavailable(id)
            }
            pending = Pending(id: id, offer: offer, socket: socket,
                              deadline: .now() + .milliseconds(Int(ActionSocketIO.questionWaitMs)))
        default: try error(id, -32601, "Method not found")
        }
    }

    private static func identifier(_ raw: Any?) -> NSObject? {
        if let id = raw as? NSString, id.length <= ActionProtocol.identityLimit { return id }
        if let id = raw as? NSNumber, CFGetTypeID(id) != CFBooleanGetTypeID(), id.stringValue == String(id.int64Value) { return id }
        return nil
    }

    private func finish(_ call: Pending) throws {
        defer { clear() }
        guard let data = try? ActionSocketIO.read(call.socket, timeoutMs: ActionSocketIO.handshakeMs),
              let decision = try? ActionProtocol.decode(data, as: ActionDecision.self),
              decision.choice == .answer, ActionProtocol.valid(decision, for: call.offer),
              let encoded = try? OpenCodeFormAdapter.output(decision, for: call.offer) else {
            return try unavailable(call.id)
        }
        try result(call.id, ["content": [["type": "text", "text": String(decoding: encoded.dropLast(), as: UTF8.self)]]])
        let receipt = ActionWriteReceipt(version: 1, requestID: call.offer.id, decisionID: decision.decisionID, wroteProviderOutput: true)
        // The client already has its result. Losing this receipt must not stop the next call.
        try? ActionSocketIO.write(call.socket, frame: ActionProtocol.frame(receipt))
    }

    private func unavailable(_ id: NSObject) throws {
        try result(id, ["isError": true, "content": [["type": "text",
            "text": "No answer from Bunlet. Ask the user directly in this conversation. Do not retry the tool."]]])
    }

    private func error(_ id: NSObject, _ code: Int, _ message: String) throws {
        try send(["jsonrpc": "2.0", "id": id, "error": ["code": code, "message": message] as Object])
    }

    private func result(_ id: NSObject, _ value: Object) throws {
        try send(["jsonrpc": "2.0", "id": id, "result": value])
    }

    private func send(_ message: Object) throws {
        var data = try JSONSerialization.data(withJSONObject: message, options: .withoutEscapingSlashes)
        data.append(10)
        try output(data)
    }
}
