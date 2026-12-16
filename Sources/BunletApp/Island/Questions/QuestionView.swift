import HookReplies
import SessionState
import SwiftUI

struct QuestionView: View {
    @State var model: QuestionViewModel
    var session: NotchCardPresentation? = nil
    var otherWaiting = 0
    let windowState: NotchWindowState
    var requestFocus: () -> Void = {}
    let height: CGFloat
    let back: () -> Void
    let handoff: (SessionKey) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var typing: Bool
    private var shortcutsReady: Bool { windowState.hasKeyboardFocus && !typing && !locked }
    private var locked: Bool { model.current == nil }
    private var sent: Bool { model.snapshot?.phase == .helperAcknowledged }
    @State private var contentHeight: CGFloat = 320

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: back) {
                    Label(otherWaiting > 0 ? "Sessions (\(otherWaiting))" : "Sessions", systemImage: "chevron.left")
                }
                .buttonStyle(.plain)
                .keyboardShortcut(windowState.hasKeyboardFocus ? .cancelAction : nil)
                Spacer()
                Text(["Claude Code", session?.folderName, session?.shortSessionID]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(BunletFont.title).lineLimit(1).truncationMode(.middle)
                Spacer()
                if let request = model.snapshot, model.displayedQuestion != nil {
                    Text("\(model.page + 1) of \(request.offer.questions.count)").monospacedDigit()
                }
            }
            .font(BunletFont.emphasis)
            .foregroundStyle(IslandPalette.secondaryText)
            .frame(height: 36)
            Divider()
            if let question = model.displayedQuestion {
                ScrollView {
                    form(question)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
                }
                .id(model.page)
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: min(contentHeight, max(0, height - 100)))
                Divider()
                if locked {
                    deliveryFooter
                } else {
                    footer
                }
            } else {
                Text(model.status).font(BunletFont.body)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 26)
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 10)
        .task(id: model.snapshot?.phase) {
            guard model.snapshot?.phase == .helperAcknowledged else { return }
            do { try await Task.sleep(for: .seconds(1)) } catch { return }
            guard !Task.isCancelled, model.snapshot?.phase == .helperAcknowledged else { return }
            back()
        }
    }

    private func form(_ question: ActionQuestion) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(question.header).font(BunletFont.emphasis).foregroundStyle(IslandPalette.attention)
                Spacer()
                if !windowState.hasKeyboardFocus && !locked {
                    Button(action: requestFocus) {
                        Label("Enable keyboard", systemImage: "keyboard")
                    }
                    .buttonStyle(.plain)
                    .font(BunletFont.emphasis)
                    .foregroundStyle(IslandPalette.primaryText)
                    .help("Give the island keyboard focus")
                }
                Text(question.multiSelect ? "Select all that apply" : "Choose one")
                    .font(BunletFont.label).foregroundStyle(IslandPalette.secondaryText)
            }
            Text(question.question).font(.system(size: 16, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true).padding(.bottom, 4)
            ForEach(question.options.indices, id: \.self) { index in
                option(question, index: index)
            }
            TextField("Or type your own answer", text: Binding(
                get: { model.customAnswer(for: question) },
                set: { model.edit($0, for: question) }
            ), axis: .vertical)
            .lineLimit(1...4).textFieldStyle(.plain).focused($typing)
            .disabled(locked)
            .opacity(locked && model.customAnswer(for: question).isEmpty ? 0.45 : 1)
            .padding(10)
            .background(IslandPalette.warmIvory.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            if model.snapshot?.draftWasClipped == true {
                Text("An answer was shortened. Edit it or choose an option before submitting.")
                    .font(BunletFont.label).foregroundStyle(IslandPalette.attention)
            }
        }
        .font(BunletFont.body)
        .padding(.vertical, 14).padding(.horizontal, 2)
    }

    private func option(_ question: ActionQuestion, index: Int) -> some View {
        let item = question.options[index]
        let selected = model.snapshot?.selections[question.question]?.contains(item.label) == true
        let accent = sent ? IslandPalette.completed : IslandPalette.attention
        let shape = RoundedRectangle(cornerRadius: 9)
        return Button {
            typing = false
            model.select(item, for: question)
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: question.multiSelect
                      ? (selected ? "checkmark.square.fill" : "square")
                      : (selected ? "checkmark.circle.fill" : "circle"))
                    .foregroundStyle(selected ? accent : IslandPalette.secondaryText)
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.label).font(BunletFont.title)
                    if !item.description.isEmpty {
                        Text(item.description).font(BunletFont.label).foregroundStyle(IslandPalette.secondaryText)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                IslandKeycap(text: String(index + 1))
                    .opacity(shortcutsReady ? 1 : 0)
                    .accessibilityHidden(!shortcutsReady)
            }
            .multilineTextAlignment(.leading)
            .padding(11)
            .background(IslandPalette.warmIvory.opacity(selected ? 0.13 : 0.055), in: shape)
            .overlay(shape.strokeBorder(selected ? accent : IslandPalette.cardBorder))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .disabled(locked)
        .opacity(locked && !selected ? 0.48 : 1)
        .keyboardShortcut(shortcutsReady ? KeyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: []) : nil)
    }

    private var deliveryFooter: some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark.circle.fill")
                .imageScale(.large)
                .opacity(sent ? 1 : 0)
                .symbolEffect(.bounce, value: sent && !reduceMotion)
                .accessibilityHidden(true)
            Text(model.status).font(BunletFont.title)
        }
        .foregroundStyle(sent ? IslandPalette.completed : IslandPalette.secondaryText)
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .frame(height: 50)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: sent)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Button("Answer in Claude") {
                if let key = model.release() { handoff(key) }
            }
            .buttonStyle(IslandButtonStyle(kind: .jump)).fixedSize()
            Spacer()
            if model.page > 0 {
                Button("Back") { model.previous() }.buttonStyle(IslandButtonStyle(kind: .jump)).fixedSize()
            }
            Button(model.last ? "Submit" : "Next") { model.advance() }
                .buttonStyle(IslandButtonStyle(kind: .submit)).frame(width: 86)
                .keyboardShortcut(shortcutsReady ? .defaultAction : nil)
                .disabled(!model.canAdvance)
        }
        .frame(height: 50)
    }
}
