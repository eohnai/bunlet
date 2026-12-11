import HookReplies
import Foundation
import SwiftUI

/// Approval, question and follow-up cards for a verified local channel.
/// All drafts are keyed by the offer UUID in ActionStore, not by the currently selected card.
struct LocalActionView: View {
    let snapshot: ActionSnapshot
    let controller: LocalActionController
    var settings: BunletSettings? = nil
    let beginInput: () -> Void
    @State private var editing = false
    @State private var showRawInput = false
    private enum Field: Hashable { case reply, question(String) }
    @FocusState private var focused: Field?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch snapshot.offer.kind {
            case .permission: permission
            case .question: question
            case .followUp: followUp
            }
            footer
        }
        .onExitCommand { controller.cancel(snapshot.id) }
    }

    // MARK: Approval

    private var permission: some View {
        let summary = ActionPayloadSummary.parse(toolName: snapshot.offer.toolName, input: snapshot.offer.input)
        return VStack(alignment: .leading, spacing: 10) {
            IslandCard(accentBorder: snapshot.phase == .available ? IslandPalette.attention.opacity(0.35) : nil) {
                HStack(spacing: 8) {
                    Text(snapshot.offer.toolName ?? "Tool request")
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(IslandPalette.primaryText)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if snapshot.phase == .available {
                        Text("Approval needed")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(IslandPalette.attention)
                    }
                }
            } content: {
                VStack(alignment: .leading, spacing: 8) {
                    if let headline = summary.headline {
                        if let label = summary.label {
                            Text(label)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(IslandPalette.mutedText)
                        }
                        Text(headline)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(IslandPalette.primaryText)
                            .textSelection(.enabled)
                            .lineLimit(4)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if let note = summary.note {
                            Text(note)
                                .font(.system(size: 11))
                                .foregroundStyle(IslandPalette.mutedText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Button {
                            showRawInput.toggle()
                        } label: {
                            Label(showRawInput ? "Hide raw input" : "Show raw input",
                                  systemImage: showRawInput ? "chevron.down" : "chevron.right")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(IslandPalette.mutedText)
                        }
                        .buttonStyle(.plain)
                    }
                    if showRawInput || summary.headline == nil {
                        ScrollView {
                            Text(summary.rawJSON)
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundStyle(IslandPalette.secondaryText)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxHeight: 120)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            if snapshot.phase == .available {
                HStack(spacing: 8) {
                    Button { controller.send(snapshot.id, choice: .deny) } label: {
                        actionLabel("Deny", shortcut: .deny)
                    }
                    .buttonStyle(IslandButtonStyle(kind: .deny))
                    if snapshot.offer.canAllowAlways {
                        Button { controller.send(snapshot.id, choice: .allowAlways) } label: {
                            actionLabel("Always allow", shortcut: .allowAlways)
                        }
                        .buttonStyle(IslandButtonStyle(kind: .allowAlways))
                    }
                    Button { controller.send(snapshot.id, choice: .approveOnce) } label: {
                        actionLabel("Allow once", shortcut: .approve, inverted: true)
                    }
                    .buttonStyle(IslandButtonStyle(kind: .allow))
                }
            }
        }
    }

    @ViewBuilder
    private func actionLabel(_ title: String, shortcut: BunletSettings.Shortcut, inverted: Bool = false) -> some View {
        HStack(spacing: 6) {
            Text(title)
            if let keycap = shortcutKeycap(shortcut) {
                IslandKeycap(text: keycap, inverted: inverted)
            }
        }
    }

    private func shortcutKeycap(_ shortcut: BunletSettings.Shortcut) -> String? {
        guard let settings, settings.isShortcutOn(shortcut), !settings.shortcutConflicts.contains(shortcut) else { return nil }
        return settings.label(for: shortcut)
    }

    // MARK: Question

    private var question: some View {
        VStack(alignment: .leading, spacing: 10) {
            IslandCard(accentBorder: snapshot.phase == .available ? IslandPalette.attention.opacity(0.35) : nil) {
                HStack {
                    Text(snapshot.offer.questions.count == 1 ? "Question" : "\(snapshot.offer.questions.count) questions")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(IslandPalette.primaryText)
                    Spacer()
                }
            } content: {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(snapshot.offer.questions.enumerated()), id: \.element.question) { index, item in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(snapshot.offer.questions.count > 1 ? "\(index + 1). \(item.question)" : item.question)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(IslandPalette.primaryText)
                                .fixedSize(horizontal: false, vertical: true)
                            ForEach(item.options, id: \.label) { option in
                                optionRow(option, question: item)
                            }
                            if editing {
                                TextField("Answer or custom text", text: Binding(get: {
                                    snapshot.answers.first { $0.question == item.question }?.answer ?? ""
                                }, set: { controller.store.setAnswer($0, question: item.question, for: snapshot.id) }))
                                .textFieldStyle(.plain)
                                .font(.system(size: 12))
                                .padding(7)
                                .background(IslandPalette.warmIvory.opacity(0.07), in: RoundedRectangle(cornerRadius: 6))
                                .focused($focused, equals: .question(item.question))
                                .accessibilityLabel(item.question)
                            }
                        }
                    }
                }
            }
            if snapshot.phase == .available {
                HStack(spacing: 8) {
                    Button("Submit") {
                        controller.send(snapshot.id, choice: .answer)
                        focused = nil
                    }
                    .buttonStyle(IslandButtonStyle(kind: .submit, cornerRadius: 6))
                    .disabled(snapshot.draftWasClipped || snapshot.answers.count != snapshot.offer.questions.count ||
                              snapshot.answers.contains { $0.answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
                    if !editing {
                        Button("Type answer") {
                            beginInput()
                            editing = true
                            focused = snapshot.offer.questions.first.map { .question($0.question) }
                        }
                        .buttonStyle(IslandButtonStyle(kind: .cancel, cornerRadius: 6))
                    }
                    Button("Cancel") {
                        controller.cancel(snapshot.id)
                        focused = nil
                    }
                    .buttonStyle(IslandButtonStyle(kind: .cancel, cornerRadius: 6))
                }
            }
        }
    }

    private func optionRow(_ option: ActionOption, question: ActionQuestion) -> some View {
        let selected = snapshot.selections[question.question]?.contains(option.label) == true
        return Button {
            controller.store.toggleOption(option.label, question: question.question, for: snapshot.id)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: question.multiSelect
                      ? (selected ? "checkmark.square.fill" : "square")
                      : (selected ? "largecircle.fill.circle" : "circle"))
                    .font(.system(size: 11))
                    .foregroundStyle(selected ? IslandPalette.primaryText : IslandPalette.mutedText)
                Text(option.label).font(.system(size: 12))
            }
            .foregroundStyle(selected ? IslandPalette.primaryText : IslandPalette.secondaryText)
            .frame(minHeight: 20)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(snapshot.phase != .available)
        .help(option.description)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: Follow-up

    private var followUp: some View {
        VStack(alignment: .leading, spacing: 8) {
            if snapshot.phase == .available, !editing {
                Button {
                    beginInput()
                    editing = true
                    focused = .reply
                } label: {
                    Label("Follow up", systemImage: "bubble.left")
                }
                .buttonStyle(IslandButtonStyle(kind: .jump, cornerRadius: 6))
            } else if snapshot.phase == .available {
                VStack(alignment: .leading, spacing: 6) {
                    TextEditor(text: Binding(get: { snapshot.text }, set: { controller.store.setText($0, for: snapshot.id) }))
                        .font(.system(size: 12))
                        .foregroundStyle(IslandPalette.primaryText)
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .background(IslandPalette.warmIvory.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
                        .frame(minHeight: 44, maxHeight: 80)
                        .focused($focused, equals: .reply)
                        .accessibilityLabel("Follow-up for this session")
                    HStack {
                        Text("Sent to this waiting turn before it closes.")
                            .font(.system(size: 11))
                            .foregroundStyle(IslandPalette.mutedText)
                        Spacer()
                        Button("Cancel") {
                            controller.cancel(snapshot.id)
                            focused = nil
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(IslandPalette.mutedText)
                        Button("Send") {
                            controller.send(snapshot.id, choice: .followUp)
                            focused = nil
                        }
                        .buttonStyle(IslandButtonStyle(kind: .submit, cornerRadius: 6))
                        .frame(width: 68)
                        .keyboardShortcut(.return, modifiers: .command)
                        .disabled(snapshot.draftWasClipped
                                  || snapshot.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
        }
    }

    // MARK: Status

    @ViewBuilder private var footer: some View {
        if snapshot.draftWasClipped {
            Text("Draft exceeded the supported length and was trimmed. Edit it before sending.")
                .font(.system(size: 11)).foregroundStyle(IslandPalette.attention)
        }
        if let status {
            Text(status)
                .font(.system(size: 11))
                .foregroundStyle(snapshot.phase == .uncertain ? IslandPalette.attention : IslandPalette.mutedText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var status: String? {
        switch snapshot.phase {
        case .awaitingEvidence: "Matching session…"
        case .available: nil
        case .sending: "Sending reply…"
        case .helperAcknowledged: "Reply sent. Waiting for the agent to continue."
        case .cancelled: "Cancelled. Answer in the terminal if still pending."
        case .expired: "Reply window closed. Continue in the terminal."
        case .uncertain: "Delivery uncertain. Check the terminal before trying again."
        case .unavailable: "Session changed. Answer in the terminal."
        }
    }
}
