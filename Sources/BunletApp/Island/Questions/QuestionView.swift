import HookReplies
import SessionState
import SwiftUI

struct QuestionView: View {
    // swiftlint:disable:next private_swiftui_state - keeps the page across parent updates, and .id(id) resets it per question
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
    @State private var hoveredOption: Int?
    @State private var hoveringBack = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: back) {
                    Label(otherWaiting > 0 ? "Sessions (\(otherWaiting))" : "Sessions", systemImage: "chevron.left")
                        .foregroundStyle(hoveringBack ? IslandPalette.primaryText : IslandPalette.secondaryText)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .background(IslandPalette.warmIvory.opacity(hoveringBack ? 0.10 : 0),
                                    in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.leading, -6)
                .onHover { hoveringBack = $0 }
                .keyboardShortcut(windowState.hasKeyboardFocus ? .cancelAction : nil)
                Spacer()
                Text([model.agentName, session?.folderName, session?.shortSessionID ?? (model.isToolQuestion ? String(model.id.uuidString.prefix(6)) : nil)]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(BunletFont.title).lineLimit(1).truncationMode(.middle)
                Spacer()
                if let request = model.snapshot, model.displayedQuestion != nil {
                    Text("\(model.page + 1) of \(request.offer.questions.count)").monospacedDigit()
                }
            }
            .font(BunletFont.emphasis)
            .foregroundStyle(IslandPalette.secondaryText)
            .frame(height: 38)
            Rectangle().fill(IslandPalette.divider).frame(height: 1)
            if let question = model.displayedQuestion {
                ScrollView {
                    form(question)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
                }
                .id(model.page)
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: min(contentHeight, max(0, height - 100)))
                Rectangle().fill(IslandPalette.divider).frame(height: 1)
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
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
        .task(id: model.snapshot?.phase) {
            guard model.snapshot?.phase == .helperAcknowledged else { return }
            do { try await Task.sleep(for: .seconds(1)) } catch { return }
            guard !Task.isCancelled, model.snapshot?.phase == .helperAcknowledged else { return }
            back()
        }
    }

    private func form(_ question: ActionQuestion) -> some View {
        let fieldShape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return VStack(alignment: .leading, spacing: 8) {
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
                Text(question.options.isEmpty ? "Type your answer" : question.multiSelect ? "Select all that apply" : "Choose one")
                    .font(BunletFont.label).foregroundStyle(IslandPalette.secondaryText)
            }
            Text(question.question).font(.system(size: 16, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true).padding(.bottom, 4)
            // swiftlint:disable:next stable_list_identity - a question's options never change, and .id(page) resets the list
            ForEach(question.options.indices, id: \.self) { index in
                option(question, index: index)
            }
            if question.allowsCustom {
                TextField(question.options.isEmpty ? "Your answer" : "Or type your own answer", text: Binding(
                    get: { model.customAnswer(for: question) },
                    set: { model.edit($0, for: question) }
                ), axis: .vertical)
                .lineLimit(1...4).textFieldStyle(.plain).focused($typing)
                .disabled(locked)
                .opacity(locked && model.customAnswer(for: question).isEmpty ? 0.45 : 1)
                .padding(.horizontal, 12).padding(.vertical, 10)
                .background(IslandPalette.warmIvory.opacity(typing ? 0.095 : 0.06), in: fieldShape)
                .overlay(fieldShape.strokeBorder(typing ? IslandPalette.attention.opacity(0.5) : IslandPalette.cardBorder))
            }
            if model.snapshot?.draftWasClipped == true {
                Text("An answer was shortened. Edit it or choose an option before submitting.")
                    .font(BunletFont.label).foregroundStyle(IslandPalette.attention)
            }
        }
        .font(BunletFont.body)
        .padding(.vertical, 12)
    }

    private func option(_ question: ActionQuestion, index: Int) -> some View {
        let item = question.options[index]
        let selected = model.snapshot?.selections[question.question]?.contains(item.label) == true
        let hovering = hoveredOption == index && !locked
        let accent = sent ? IslandPalette.completed : IslandPalette.attention
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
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
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(IslandPalette.warmIvory.opacity(selected ? 0.13 : hovering ? 0.085 : 0.055), in: shape)
            .overlay(shape.strokeBorder(selected ? accent : hovering ? IslandPalette.rowSelectedBorder : IslandPalette.cardBorder))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { isOver in
            if isOver { hoveredOption = index } else if hoveredOption == index { hoveredOption = nil }
        }
        .disabled(locked)
        .opacity(locked && !selected ? 0.48 : 1)
        .keyboardShortcut(shortcutsReady ? KeyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: []) : nil)
    }

    private var deliveryFooter: some View {
        HStack(spacing: 6) {
            Image(systemName: model.snapshot?.offer.provider == .opencode ? "paperplane.fill" : "checkmark.circle.fill")
                .imageScale(.large)
                .opacity(sent ? 1 : 0)
                .symbolEffect(.bounce, value: sent && !reduceMotion)
                .accessibilityHidden(true)
            Text(model.status).font(BunletFont.title)
        }
        .foregroundStyle(sent ? IslandPalette.completed : IslandPalette.secondaryText)
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .frame(height: 48)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: sent)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Button(model.handoffTitle) {
                if let key = model.release() { handoff(key) } else { back() }
            }
            .buttonStyle(IslandButtonStyle(kind: .jump)).fixedSize()
            Spacer()
            if model.page > 0 {
                Button("Back") { model.previous() }.buttonStyle(IslandButtonStyle(kind: .jump)).fixedSize()
            }
            Button { model.advance() } label: {
                HStack(spacing: 6) {
                    Text(model.last ? "Submit" : "Next")
                    if shortcutsReady && model.canAdvance {
                        IslandKeycap(text: "↩", inverted: true)
                    }
                }
            }
            .buttonStyle(IslandButtonStyle(kind: .submit)).frame(minWidth: 88).fixedSize()
            .keyboardShortcut(shortcutsReady ? .defaultAction : nil)
            .disabled(!model.canAdvance)
        }
        .frame(height: 48)
    }
}
