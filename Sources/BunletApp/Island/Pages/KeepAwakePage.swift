import SwiftUI

struct KeepAwakePage: View {
    let controller: KeepAwakeController
    let visible: Bool
    let beginInput: () -> Void
    private enum Edit { case minutes, until }
    @State private var editing: Edit?
    @State private var minutes = ""
    @State private var until = Date.now
    @State private var invalid = false
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Toggle("Keep Awake", isOn: Binding(get: { controller.active }, set: { on in
                        editing = nil
                        if on { controller.start(.preset(60)) } else { controller.stop() }
                    }))
                    .toggleStyle(.switch).font(BunletFont.title)
                    if let deadline = controller.deadline {
                        if visible, deadline.choice != .indefinite {
                            TimelineView(.periodic(from: .now, by: 1)) { context in
                                Text(status(deadline, now: context.date)).monospacedDigit()
                            }
                        } else {
                            Text(status(deadline, now: .now))
                        }
                    } else {
                        Text(controller.pending.isEmpty ? "Normal sleep settings" : "Cleanup needed")
                    }
                    Spacer(minLength: 0)
                    if controller.active {
                        Button("Stop") {
                            editing = nil
                            controller.stop()
                        }
                    }
                    Button(activeCustom ? "✓ For…" : "For…") { edit(.minutes) }
                        .disabled(!controller.pending.isEmpty)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 29)
                if !controller.pending.isEmpty {
                    HStack {
                        Text("Couldn’t release a sleep request.").foregroundStyle(IslandPalette.attention)
                        Button("Retry", action: controller.retry)
                    }
                } else if let message = controller.message {
                    Text(message).foregroundStyle(IslandPalette.attention)
                }
                if let editing {
                    editor(editing)
                } else {
                    choices.disabled(!controller.pending.isEmpty)
                }
                Divider()
                Toggle("Keep display on", isOn: Binding(get: { controller.keepDisplay }, set: { controller.setDisplay($0) }))
                    .toggleStyle(.checkbox).disabled(!controller.pending.isEmpty)
                Text("Keeping the display on uses more battery. Closing the lid can still put the Mac to sleep.")
                    .font(BunletFont.caption).foregroundStyle(IslandPalette.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(BunletFont.label)
            .controlSize(.small)
            .padding(.horizontal, 20).padding(.vertical, 10)
        }
        .scrollBounceBehavior(.basedOnSize)
        .overlay(alignment: .top) { Divider().padding(.horizontal, 16) }
        .onChange(of: visible) { if !visible { editing = nil } }
    }

    private var activeCustom: Bool {
        if case .custom = controller.deadline?.choice { return true }
        return false
    }

    private func status(_ deadline: AwakeDeadline, now: Date) -> String {
        guard let seconds = deadline.remaining(now: now, instant: .now) else {
            return "Ends when you stop it or quit Bunlet."
        }
        let date = now.addingTimeInterval(seconds)
        let time = date.formatted(date: Calendar.current.isDateInToday(date) ? .omitted : .abbreviated, time: .shortened)
        let left = seconds < 60 ? "Less than a minute" : "\(Int(ceil(seconds / 60))) min left"
        return "Until \(time) · \(left)"
    }

    private var choices: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
            ForEach(AwakeChoice.presets, id: \.self) { value in
                choice(value < 60 ? "\(value) min" : "\(value / 60) h", .preset(value))
            }
            choice("Until…", .until(until))
            choice("Until stopped", .indefinite)
        }
    }

    private func choice(_ label: String, _ choice: AwakeChoice) -> some View {
        let dateChoice = if case .until = choice { true } else { false }
        let selected = if case .until = controller.deadline?.choice { dateChoice } else { controller.deadline?.choice == choice }
        return Button {
            if dateChoice { edit(.until) }
            else if selected { controller.stop() }
            else { controller.start(choice) }
        } label: {
            HStack(spacing: 3) {
                if selected { Image(systemName: "checkmark") }
                Text(label).lineLimit(1).minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, minHeight: 27)
            .foregroundStyle(selected ? IslandPalette.primaryActionInk : IslandPalette.primaryText)
            .background(selected ? IslandPalette.primaryActionFill : IslandPalette.rowSelectedFill,
                        in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func edit(_ mode: Edit) {
        minutes = ""
        until = Calendar.current.date(byAdding: .hour, value: 1, to: .now) ?? .now
        invalid = false
        editing = mode
        beginInput()
    }

    private func editor(_ mode: Edit) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                if mode == .minutes {
                    TextField("Minutes", text: $minutes).frame(width: 88)
                        .focused($focused).onAppear { focused = true }
                        .onSubmit { confirm(mode) }
                    Text("minutes")
                } else {
                    DatePicker("Until", selection: $until, displayedComponents: [.date, .hourAndMinute])
                        .datePickerStyle(.field)
                }
                Spacer()
                Button("Cancel") { editing = nil }
                Button("Start") { confirm(mode) }.buttonStyle(.borderedProminent)
            }
            if invalid {
                Text(mode == .minutes ? "Enter a whole number from 1 to \(AwakeChoice.maximumMinutes.formatted()) minutes."
                     : "Choose a future time within 365 days.")
                    .foregroundStyle(IslandPalette.attention)
            }
        }
        .frame(minHeight: 60)
        .onExitCommand { editing = nil }
    }

    private func confirm(_ mode: Edit) {
        let choice: AwakeChoice
        if mode == .minutes {
            guard let value = AwakeChoice.minutes(minutes) else {
                invalid = true
                return
            }
            choice = .custom(value)
        } else {
            choice = .until(Calendar.current.dateInterval(of: .minute, for: until)?.start ?? until)
        }
        invalid = AwakeDeadline(choice, now: .now, instant: .now) == nil
        if !invalid, controller.start(choice) { editing = nil }
    }
}
