import SwiftUI

struct QuestionPreview: View {
    let text: String
    let reminding: Bool
    let answer: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Text(reminding ? "Claude is still waiting for your answer." : text)
                .font(BunletFont.body).lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Answer", action: answer)
                .buttonStyle(IslandButtonStyle(kind: .submit)).fixedSize()
        }
        .padding(.leading, 48).padding(.trailing, 8).padding(.bottom, 8)
    }
}
