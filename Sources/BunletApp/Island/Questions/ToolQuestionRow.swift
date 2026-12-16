import HookReplies
import SwiftUI

struct ToolQuestionRow: View {
    let request: ActionSnapshot
    let reminding: Bool
    let answer: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(request.offer.provider.displayName) · Bunlet · \(request.id.uuidString.prefix(6))")
                .font(BunletFont.caption).foregroundStyle(IslandPalette.secondaryText)
            QuestionPreview(text: request.offer.questions.first?.question ?? "Question",
                            count: request.offer.questions.count, agentName: request.offer.provider.displayName,
                            reminding: reminding, answer: answer)
        }
        .padding(10)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(IslandPalette.attention))
    }
}
