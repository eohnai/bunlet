import EventBridge
import Foundation
import HookReplies
import Observation
import SessionState

/// The page belongs to this presentation. Drafts and delivery phases belong to the verified request.
@MainActor
@Observable
final class QuestionViewModel {
    let id: UUID
    private let origin: Agent?
    private let controller: LocalActionController
    private(set) var page = 0

    init(id: UUID, controller: LocalActionController) {
        self.id = id
        self.controller = controller
        origin = controller.store.snapshots.first { $0.id == id }?.offer.provider
    }

    var snapshot: ActionSnapshot? {
        controller.store.snapshots.first { $0.id == id && $0.offer.kind == .question }
    }

    private var provider: Agent? { origin ?? snapshot?.offer.provider }
    var agentName: String { provider?.displayName ?? "the agent" }

    var isToolQuestion: Bool { snapshot?.offer.isToolQuestion == true }
    var handoffTitle: String {
        if isToolQuestion { return "Ask in " + agentName }
        return provider == .claude ? "Answer in Claude" : "Answer in " + agentName
    }

    var current: ActionQuestion? {
        snapshot?.phase == .available ? displayedQuestion : nil
    }

    var displayedQuestion: ActionQuestion? {
        guard let request = snapshot, [.available, .sending, .helperAcknowledged].contains(request.phase),
              request.offer.questions.indices.contains(page) else { return nil }
        return request.offer.questions[page]
    }

    var last: Bool { page + 1 == snapshot?.offer.questions.count }

    var canAdvance: Bool {
        guard let request = snapshot, let current else { return false }
        if last {
            return !request.draftWasClipped && ActionProtocol.valid(
                ActionDecision(requestID: id, choice: .answer, answers: request.answers), for: request.offer)
        }
        return request.answers.contains {
            $0.question == current.question && !$0.answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    func select(_ option: ActionOption, for question: ActionQuestion) {
        guard current == question else { return }
        controller.store.toggleOption(option.label, question: question.question, for: id)
    }

    func customAnswer(for question: ActionQuestion) -> String {
        guard let request = snapshot, request.selections[question.question]?.isEmpty != false else { return "" }
        return request.answers.first { $0.question == question.question }?.answer ?? ""
    }

    func edit(_ text: String, for question: ActionQuestion) {
        guard current == question, question.allowsCustom else { return }
        controller.store.setAnswer(text, question: question.question, for: id)
    }

    func advance() {
        guard canAdvance else { return }
        if last { controller.send(id, choice: .answer) }
        else { page += 1 }
    }

    func previous() {
        if page > 0 { page -= 1 }
    }

    func release() -> SessionKey? {
        guard let request = snapshot, request.phase == .available else { return nil }
        controller.cancel(id)
        guard !request.offer.isToolQuestion else { return nil }
        return SessionKey(agent: request.offer.provider, sessionID: request.offer.sessionID)
    }

    var status: String {
        switch snapshot?.phase {
        case .sending: "Sending…"
        case .helperAcknowledged:
            if provider == .opencode { "Sent to OpenCode plugin" }
            else if let count = snapshot?.offer.questions.count, count > 1 { "\(count) answers sent" }
            else { "Answered" }
        case .uncertain: "Delivery uncertain. Check \(agentName) before answering again."
        case .expired: "Time expired. Answer in \(agentName)."
        default: "This question is no longer available. Check \(agentName)."
        }
    }
}
