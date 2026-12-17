import EventBridge
import Foundation

enum QuestionTool {
    typealias Object = [String: Any]

    static func probe(_ agent: Agent) -> Data {
        Data("{\"bunletQuestion\":\"\(agent.rawValue)\"}\n".utf8)
    }

    static var definition: Object {
        let option: Object = [
            "type": "object", "required": ["label"], "additionalProperties": false,
            "properties": ["label": string(ActionProtocol.labelLimit), "description": string(ActionProtocol.descriptionLimit)]
        ]
        let field: Object = [
            "type": "object", "required": ["question"], "additionalProperties": false,
            "properties": [
                "question": string(ActionProtocol.answerLimit), "header": string(ActionProtocol.labelLimit),
                "options": ["type": "array", "minItems": 2, "maxItems": ActionProtocol.optionLimit, "items": option],
                "multiSelect": ["type": "boolean"]
            ] as Object
        ]
        let schema: Object = [
            "type": "object", "required": ["questions"], "additionalProperties": false,
            "properties": ["questions": ["type": "array", "minItems": 1, "maxItems": ActionProtocol.questionLimit, "items": field] as Object]
        ]
        return [
            "name": "ask_user", "inputSchema": schema,
            "description": """
            Ask the user clarifying questions in Bunlet. Use distinct questions and option labels. Omit options for free text. \
            Never request secrets, permissions or approvals. If unanswered, ask directly in the conversation.
            """
        ]
    }

    private static func string(_ limit: Int) -> Object { ["type": "string", "maxLength": limit] }

    static func offer(_ arguments: Object, provider: Agent, now: Int64) throws -> ActionOffer {
        guard provider.usesQuestionTool, arguments.count == 1, let fields = arguments["questions"] as? [Object],
              try JSONSerialization.data(withJSONObject: arguments).count <= ActionProtocol.inputLimit else {
            throw BridgeError.invalidMessage
        }
        let questions = try fields.map { field in
            guard Set(field.keys).isSubset(of: ["header", "question", "options", "multiSelect"]),
                  let question = meaningful(field["question"]), let header = (field["header"] ?? "") as? String,
                  let multi = (field["multiSelect"] ?? false) as? NSNumber, CFGetTypeID(multi) == CFBooleanGetTypeID(),
                  let choices = (field["options"] ?? [Object]()) as? [Object],
                  field["options"] == nil || !choices.isEmpty else { throw BridgeError.invalidMessage }
            let options = try choices.map { choice in
                guard Set(choice.keys).isSubset(of: ["label", "description"]), let label = meaningful(choice["label"]),
                      let description = (choice["description"] ?? "") as? String else { throw BridgeError.invalidMessage }
                return ActionOption(label: label, description: description)
            }
            return ActionQuestion(question: question, header: header, options: options, multiSelect: multi.boolValue)
        }
        let id = UUID()
        let offer = ActionOffer(version: 1, id: id, provider: provider, sessionID: "mcp:" + id.uuidString,
                                turnID: nil, toolUseID: nil, toolName: "ask_user", kind: .question,
                                capturedAtMs: now, input: nil, questions: questions)
        guard ActionProtocol.valid(offer, nowMs: now) else { throw BridgeError.invalidMessage }
        return offer
    }

    private static func meaningful(_ raw: Any?) -> String? {
        guard let text = raw as? String, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !text.contains("\0") else { return nil }
        return text
    }

    static func open(_ offer: ActionOffer, endpoint: BridgeEndpoint) throws -> Int32 {
        let fd = try ActionSocketIO.connect(endpoint: endpoint)
        do {
            try ActionSocketIO.write(fd, frame: probe(offer.provider))
            guard try ActionSocketIO.read(fd, timeoutMs: ActionSocketIO.handshakeMs) == OpenCodeHookActionAdapter.ready else {
                throw BridgeError.unavailable
            }
            try ActionSocketIO.write(fd, frame: ActionProtocol.frame(offer))
            return fd
        } catch {
            Darwin.close(fd)
            throw error
        }
    }
}
