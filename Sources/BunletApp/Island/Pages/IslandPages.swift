import SwiftUI

enum IslandPage: Int, CaseIterable {
    case sessions, tokens, system, awake

    var title: String {
        switch self {
        case .sessions: "Sessions"
        case .tokens: "Tokens"
        case .system: "System"
        case .awake: "Keep Awake"
        }
    }

    func neighbor(_ step: Int) -> Self? { Self(rawValue: rawValue + step) }
}

struct IslandPages<Sessions: View>: View {
    let state: NotchWindowState
    let tokens: TokenStatistics?
    var monitor: MacMetricsMonitor? = nil
    var awake: KeepAwakeController? = nil
    var beginInput: () -> Void = {}
    let active: Bool
    let openStatistics: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewBuilder let sessions: () -> Sessions

    var body: some View {
        let width = state.panelWidth
        let height = max(0, state.panelMaxHeight - state.headerHeight - IslandPageBar.height)
        VStack(spacing: 0) {
            IslandPageBar(state: state)
            SelectedPageLayout(index: state.page.rawValue) {
                sessions().modifier(PagePosition(state: state, page: .sessions))
                Group {
                    if let tokens, state.expanded {
                        IslandTokens(tokens: tokens, state: state, height: height,
                                     active: active && state.showing(.tokens), openStatistics: openStatistics)
                    } else {
                        Color.clear.frame(height: height)
                    }
                }
                .modifier(PagePosition(state: state, page: .tokens))
                Group {
                    if let monitor, state.expanded {
                        IslandSystem(monitor: monitor, active: active && state.showing(.system),
                                     height: min(height, 216))
                    } else {
                        Color.clear.frame(height: min(height, 216))
                    }
                }
                .modifier(PagePosition(state: state, page: .system))
                Group {
                    if let awake, state.expanded {
                        KeepAwakePage(controller: awake, visible: active && state.page == .awake,
                                      beginInput: beginInput)
                    } else {
                        Color.clear
                    }
                }
                .frame(height: min(height, 216))
                .modifier(PagePosition(state: state, page: .awake))
            }
            .frame(width: width, height: state.heldHeight, alignment: .top)
            .modifier(PageTrack(state: state))
            .clipped()
        }
        .onChange(of: reduceMotion, initial: true) { state.reducePageMotion = reduceMotion }
        .task(id: state.settling?.start) {
            guard let spring = state.settling else { return }
            do { try await Task.sleep(for: .seconds(PageSpring.duration)) } catch { return }
            state.finish(spring)
        }
    }
}

// Keep the list mounted at its own height so its scroll position survives a shorter page.
private struct SelectedPageLayout: Layout {
    let index: Int

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews[index].sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (index, view) in subviews.enumerated() {
            let origin = CGPoint(x: bounds.minX + CGFloat(index) * bounds.width, y: bounds.minY)
            view.place(at: origin, anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }
}

private struct PagePosition: ViewModifier {
    let state: NotchWindowState
    let page: IslandPage

    func body(content: Content) -> some View {
        let visible = state.page == page
        content
            .frame(width: state.panelWidth)
            .disabled(!visible)
            .allowsHitTesting(visible && !state.moving)
            .accessibilityHidden(!visible)
    }
}

// The list and graphs stay outside the display clock. Only their shared transform changes.
private struct PageTrack: ViewModifier {
    let state: NotchWindowState

    func body(content: Content) -> some View {
        PageProgress(state: state) { position in
            content.offset(x: -position * state.panelWidth)
        }
    }
}

private struct PageProgress<Content: View>: View {
    let state: NotchWindowState
    @ViewBuilder let content: (CGFloat) -> Content

    var body: some View {
        TimelineView(.animation(paused: state.settling == nil)) { _ in
            content(state.position(at: CACurrentMediaTime()))
        }
    }
}

struct IslandPageBar: View {
    static let height: CGFloat = 32
    private static let tabWidth: CGFloat = 90
    let state: NotchWindowState

    var body: some View {
        HStack(spacing: 8) {
            arrow(-1)
            Spacer()
            HStack(spacing: 0) {
                ForEach(IslandPage.allCases, id: \.self) { page in
                    Button { state.navigate(to: page) } label: {
                        Text(page.title).font(BunletFont.emphasis)
                            .foregroundStyle(page == state.page ? IslandPalette.primaryText : IslandPalette.mutedText)
                            .frame(width: Self.tabWidth, height: 26).contentShape(Rectangle())
                    }
                }
            }
            .overlay(alignment: .bottomLeading) {
                PageProgress(state: state) { position in
                    Capsule().frame(width: 62, height: 2)
                        .offset(x: (Self.tabWidth - 62) / 2 + position * Self.tabWidth)
                }
                .allowsHitTesting(false)
            }
            Spacer()
            arrow(1)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 14)
        .frame(height: Self.height)
        .onKeyPress(keys: [.leftArrow, .rightArrow]) { press in
            if let page = state.page.neighbor(press.key == .leftArrow ? -1 : 1) { state.navigate(to: page) }
            return .handled
        }
    }

    private func arrow(_ step: Int) -> some View {
        let target = state.page.neighbor(step)
        return Button {
            if let target { state.navigate(to: target) }
        } label: {
            Image(systemName: step < 0 ? "chevron.left" : "chevron.right")
                .font(BunletFont.emphasis).frame(width: 28, height: 26).contentShape(Rectangle())
        }
        .accessibilityLabel(target?.title ?? (step < 0 ? "Previous page" : "Next page"))
        .disabled(target == nil)
    }
}
