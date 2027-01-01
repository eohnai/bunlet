import SwiftUI

/// A scrolling page area. Its bottom edge fades while more content is below, because the island's height is fixed.
struct IslandScroll<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var hasMore = false

    var body: some View {
        ScrollView {
            content.onGeometryChange(for: Bool.self) { proxy in
                guard let visible = proxy.bounds(of: .scrollView) else { return false }
                // Pages end with up to 16 points of blank space, which must not dim their last row.
                return proxy.size.height - visible.maxY > 16
            } action: { hasMore = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .overlay(alignment: .bottom) {
            LinearGradient(colors: [.black.opacity(0), .black], startPoint: .top, endPoint: .bottom)
                .frame(height: 24)
                .opacity(hasMore ? 1 : 0)
                .animation(.easeOut(duration: 0.15), value: hasMore)
                .allowsHitTesting(false)
        }
    }
}
