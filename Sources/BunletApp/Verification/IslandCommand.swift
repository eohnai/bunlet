#if DEBUG
import Foundation
import HookReplies

/// One request from `scripts/verify-app.py`. Each action uses the same model calls as the matching control.
struct IslandCommand: Decodable {
    enum Action: String, Decodable { case open, close, page, question, answer, capture, quit }

    enum Failure: String, Error {
        case closed = "The island is closed."
        case page = "Unknown page."
        case question = "No question is ready."
        case option = "The question has no such option."
        case rejected = "The answer cannot be sent."
        case capture = "The island could not be drawn."
    }

    static let sizeLimit = 4_096

    let id: Int
    let action: Action
    var page: String?
    var option: Int?

    @MainActor
    func perform(state: NotchWindowState, actions: LocalActionController?, setExpanded: (Bool) -> Void,
                 capture: () throws -> Void, quit: () -> Void) throws {
        switch action {
        case .open: setExpanded(true)
        case .close: setExpanded(false)
        case .page:
            guard state.expanded, !state.answering else { throw Failure.closed }
            guard let target = IslandPage.allCases.first(where: { String(describing: $0) == page }) else {
                throw Failure.page
            }
            state.navigate(to: target)
        case .question:
            guard state.expanded else { throw Failure.closed }
            guard let request = actions?.toolQuestions.first else { throw Failure.question }
            state.destination = .question(request.id)
        case .answer:
            guard let actions, case .question(let id) = state.destination else { throw Failure.question }
            let model = QuestionViewModel(id: id, controller: actions)
            guard model.last, let question = model.current else { throw Failure.question }
            guard let option, question.options.indices.contains(option) else { throw Failure.option }
            model.select(question.options[option], for: question)
            guard model.canAdvance else { throw Failure.rejected }
            model.advance()
        case .capture: try capture()
        case .quit: quit()
        }
    }
}
#endif
