import SwiftUI

struct QuestionPreview: View {
    let text: String
    var count = 1
    let agentName: String
    let reminding: Bool
    let answer: () -> Void
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let pillShape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        Button(action: answer) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(reminding ? "\(agentName) is still waiting for your answer." : text)
                        .font(BunletFont.title)
                        .foregroundStyle(IslandPalette.primaryText)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    if count > 1 {
                        Text("\(count) questions")
                            .font(BunletFont.caption)
                            .foregroundStyle(IslandPalette.mutedText)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text("Answer")
                    .font(BunletFont.emphasis)
                    .lineLimit(1)
                    .padding(.vertical, 6)
                    .padding(.horizontal, 14)
                    .foregroundStyle(IslandPalette.primaryActionInk)
                    .background(hovering ? .white : IslandPalette.primaryActionFill, in: pillShape)
                    .fixedSize()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: hovering)
    }
}
