import EventBridge
import Foundation

/// The plugin retains the provider's keys and values. Replies follow the original field order.
enum OpenCodeFormAdapter {
    private struct Form: Decodable {
        let sessionID: String
        let id: String
        let questions: [ActionQuestion]
    }

    static func offer(raw: Data, nowMs: Int64) throws -> ActionOffer? {
        guard raw.count <= ActionProtocol.inputLimit else { return nil }
        let form = try ActionProtocol.decode(raw, as: Form.self)
        let offer = ActionOffer(version: 1, id: UUID(), provider: .opencode, sessionID: form.sessionID, turnID: nil,
                                toolUseID: "form:" + form.id, toolName: "AskUserQuestion", kind: .question,
                                capturedAtMs: nowMs, input: nil, questions: form.questions)
        return ActionProtocol.valid(offer, nowMs: nowMs) ? offer : nil
    }

    static func valid(_ offer: ActionOffer) -> Bool {
        guard offer.turnID == nil, offer.toolName == "AskUserQuestion", offer.input == nil,
              let id = offer.toolUseID, id.hasPrefix("form:"), id != "form:" else { return false }
        return offer.questions.allSatisfy { question in
            question.allowCustom != nil && (!question.options.isEmpty || (question.allowsCustom && !question.multiSelect))
        }
    }

    static func output(_ decision: ActionDecision, for offer: ActionOffer) throws -> Data {
        struct Reply: Encodable {
            let labels: [String]?
            let text: String?
        }
        let replies = try offer.questions.map { question in
            guard let answer = decision.answers.first(where: { $0.question == question.question }) else {
                throw BridgeError.invalidMessage
            }
            return Reply(labels: answer.selectedLabels, text: answer.selectedLabels == nil ? answer.answer : nil)
        }
        return try ActionProtocol.frame(replies)
    }
}
