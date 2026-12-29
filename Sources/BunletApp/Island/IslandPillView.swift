import SessionState
import Combine
import SwiftUI

/// Warm Hardware Companion palette used across the dark notch-welded island.
enum IslandPalette {
    static let primaryText = Color(red: 0xFA / 255, green: 0xF7 / 255, blue: 0xF2 / 255)
    static let secondaryText = Color(red: 0xDF / 255, green: 0xDA / 255, blue: 0xD2 / 255)
    static let mutedText = Color(red: 0xA6 / 255, green: 0xA0 / 255, blue: 0x97 / 255)
    /// Calibrated above WCAG AA 4.5:1 on #000 while reading clearly subordinate to mutedText.
    static let dimText = Color(red: 0x84 / 255, green: 0x7E / 255, blue: 0x76 / 255)
    static let warmIvory = Color(red: 1, green: 0xF8 / 255, blue: 0xF0 / 255)
    static let chipFill = warmIvory.opacity(0.075)
    static let rowHoverFill = warmIvory.opacity(0.055)
    static let rowSelectedFill = warmIvory.opacity(0.095)
    static let rowSelectedBorder = warmIvory.opacity(0.20)
    static let cardFill = warmIvory.opacity(0.048)
    static let cardHeaderFill = warmIvory.opacity(0.042)
    static let cardBorder = warmIvory.opacity(0.15)
    static let cardDivider = warmIvory.opacity(0.09)
    static let divider = warmIvory.opacity(0.085)
    static let popoverFill = Color(red: 0x1A / 255, green: 0x18 / 255, blue: 0x16 / 255)
    static let primaryActionFill = Color(red: 0xF4 / 255, green: 0xEF / 255, blue: 0xE8 / 255)
    static let primaryActionInk = Color(red: 0x14 / 255, green: 0x12 / 255, blue: 0x10 / 255)
    static let allowAlwaysAccent = Color(red: 0x6A / 255, green: 0xD2 / 255, blue: 1)
    static let attention = Color(red: 1, green: 0xCA / 255, blue: 0x3A / 255)
    static let workingHare = Color(red: 0x72 / 255, green: 0xB6 / 255, blue: 1)
    static let attentionHare = Color(red: 1, green: 0xB3 / 255, blue: 0x47 / 255)
    static let completed = Color(red: 0x4C / 255, green: 0xE3 / 255, blue: 0x84 / 255)
    /// macOS dark-mode warm coral red for a turn that ended in an error (decision 0035).
    static let failed = Color(red: 1, green: 0x57 / 255, blue: 0x4D / 255)
    static let claude = Color(red: 0xE0 / 255, green: 0x7A / 255, blue: 0x57 / 255)
    static let codex = Color(red: 0x93 / 255, green: 0xA6 / 255, blue: 1)
    static let cursor = Color(red: 0xD6 / 255, green: 0xD3 / 255, blue: 0xCE / 255)
    static let antigravity = Color(red: 0x64 / 255, green: 0xC8 / 255, blue: 1)
    static let opencode = Color(red: 0xE8 / 255, green: 0xC5 / 255, blue: 0x47 / 255)
}

/// Bunlet's Holland Lop rabbit phase mark. Running breathes softly when motion is allowed.
struct IslandPhaseIcon: View {
    enum Kind: Equatable { case idle, running, attention, completed, failed, ended }
    let kind: Kind
    let size: CGFloat
    let animates: Bool
    private var alignment: Alignment = .center
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled

    var body: some View {
        ZStack {
            switch kind {
            case .idle:
                rabbit(IslandPalette.primaryText.opacity(0.92), posture: .calm)
            case .running:
                rabbit(IslandPalette.workingHare, posture: .calm)
                    .modifier(WorkingRabbitBreath(enabled: animates && !reduceMotion && !lowPowerMode))
            case .attention:
                rabbit(IslandPalette.attentionHare, posture: .perked)
                    .overlay(alignment: .topTrailing) {
                        statusPip(IslandPalette.attention)
                    }
            case .completed:
                rabbit(IslandPalette.completed, posture: .calm)
            case .failed:
                rabbit(IslandPalette.failed, posture: .drooped)
                    .overlay(alignment: .topTrailing) {
                        statusPip(IslandPalette.failed)
                    }
            case .ended:
                Image(systemName: "stop.circle").resizable().scaledToFit()
                    .padding(size * 0.16).foregroundStyle(IslandPalette.mutedText)
            }
        }
        .frame(width: size, height: size, alignment: alignment)
        // macOS can post the power-state change on any thread; view state changes on the main thread.
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)
            .receive(on: DispatchQueue.main)) { _ in
            lowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .accessibilityHidden(true)
    }

    private func rabbit(_ color: Color, posture: BunletMarkShape.Posture) -> some View {
        BunletMarkView(color: color, posture: posture, size: size * 0.72)
    }

    private func statusPip(_ color: Color) -> some View {
        let pip = max(5, size * 0.21)
        return Circle()
            .fill(color)
            .overlay { Circle().strokeBorder(.black, lineWidth: 1.5) }
            .frame(width: pip, height: pip)
            .offset(x: -size * 0.06, y: size * 0.06)
    }

    init(kind: Kind, size: CGFloat, animates: Bool = true) {
        self.animates = animates
        self.kind = kind
        self.size = size
    }

    init(phase: IslandPhase, size: CGFloat, animates: Bool = true, alignment: Alignment = .center) {
        self.animates = animates
        self.alignment = alignment
        switch phase {
        case .idle: kind = .idle
        case .running: kind = .running
        case .attention: kind = .attention
        case .completed: kind = .completed
        }
        self.size = size
    }

    init(status: SessionStatus, failed: Bool, size: CGFloat, animates: Bool = true) {
        self.animates = animates
        switch status {
        case .working: kind = .running
        case .approvalNeeded, .questionNeeded: kind = .attention
        case .responseReady: kind = failed ? .failed : .completed
        case .idle: kind = .idle
        case .ended: kind = .ended
        }
        self.size = size
    }
}

/// Keeps the working rabbit gently alive while honoring Reduce Motion and visibility.
private struct WorkingRabbitBreath: ViewModifier {
    let enabled: Bool

    func body(content: Content) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !enabled)) { context in
            let cycle = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.2)
            let wave = cos(cycle / 2.2 * 2 * .pi)
            content
                .opacity(enabled ? 0.90 + 0.10 * wave : 1)
                .scaleEffect(enabled ? 1.0 + 0.03 * wave : 1)
        }
    }
}

/// The closed island: Holland Lop phase mark, optional label (no-notch screens only), visible session count.
/// During a downward drag, `pullProgress` (0...1) subtly shifts the rabbit downward as a peek hint.
struct IslandPillView: View {
    let sessions: [SessionSnapshot]
    let hasNotch: Bool
    let latestPrompt: String?
    var animates = true
    var pullProgress: CGFloat = 0
    var media: CompanionMedia? = nil

    var body: some View {
        let phase = IslandPhase.dominant(sessions)
        HStack(spacing: 6) {
            Group {
                if let image = media?.icon(phase) {
                    Image(nsImage: image).resizable().scaledToFit().frame(width: 22, height: 22)
                        .frame(width: 28, height: 28, alignment: .leading).accessibilityHidden(true)
                } else {
                    IslandPhaseIcon(phase: phase, size: 28, animates: animates, alignment: .leading)
                }
            }
            .offset(y: pullProgress * 5)
            .scaleEffect(1 + pullProgress * 0.08)
            if let label = label(phase: phase) {
                label
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: sessions.isEmpty ? .trailing : .leading)
            } else {
                Spacer(minLength: 0)
            }
            if !sessions.isEmpty {
                Text("\(sessions.count)")
                    .font(.system(size: 12, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(IslandPalette.primaryText.opacity(0.92))
            }
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
    }

    private func label(phase: IslandPhase) -> Text? {
        // A notched screen has no room beside the cutout for words.
        guard !hasNotch else { return nil }
        if sessions.isEmpty { return Text("Bunlet").foregroundColor(IslandPalette.primaryText.opacity(0.92)) }
        switch phase {
        case .attention:
            return Text("Action needed").foregroundColor(IslandPalette.attention)
        case .completed:
            let count = sessions.filter { $0.status == .responseReady }.count
            return Text("\(count) Ready").foregroundColor(IslandPalette.completed)
        case .running:
            if let latestPrompt, !latestPrompt.isEmpty {
                return Text("You: \(latestPrompt)").foregroundColor(IslandPalette.primaryText.opacity(0.92))
            }
            return Text("Working").foregroundColor(IslandPalette.primaryText.opacity(0.92))
        case .idle:
            return nil
        }
    }
}
