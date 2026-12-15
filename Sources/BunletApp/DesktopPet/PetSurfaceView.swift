import AppKit
import Observation
import Pet
import SwiftUI

@MainActor
@Observable
final class PetSurfaceState {
    var mood: PetMood = .idle
    var cue = false
    var dragging = false
    var detached: Bool
    var size: Double
    /// The built-in rabbit unless the user chose their own pet. Nil only if no artwork could be loaded.
    var presentation: PetPresentation?

    init(size: Double, presentation: PetPresentation?, detached: Bool) {
        self.size = size
        self.presentation = presentation
        self.detached = detached
    }

    var pose: PetPose {
        if mood == .attention { return mood.pose }
        if dragging { return .drag }
        return cue ? .complete : mood.pose
    }
}

@MainActor
struct PetSurfaceView: View {
    let state: PetSurfaceState
    let visible: Bool
    let sleeping: Bool
    let onFrame: (NSImage?) -> Void
    @AppStorage(PetReactionStyle.key) private var style = PetReactionStyle.standard
    @State private var restingPose: PetPose = .idle

    private var canRest: Bool {
        visible && !sleeping && !state.dragging && !state.cue &&
            (state.mood == .idle || state.mood == .ended || state.mood == .responseReady)
    }

    /// The speech bubble sits above the pet; clicking it toggles the session panel.
    var body: some View {
        VStack(spacing: 4) {
            if state.mood != .idle {
                Text(state.mood.label)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(bubbleColor)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, 9).frame(height: 22)
                    .background(IslandPalette.popoverFill.opacity(0.92), in: Capsule())
                    .overlay { Capsule().strokeBorder(IslandPalette.cardBorder, lineWidth: 1) }
                    .shadow(color: .black.opacity(0.32), radius: 6, y: 2)
                    .frame(height: 26)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint("Shows sessions")
            } else { Color.clear.frame(height: 26) }
            if let presentation = state.presentation {
                PetView(presentation: presentation, pose: canRest ? restingPose : state.pose, isVisible: visible,
                        isSleeping: sleeping, onFrameImage: onFrame)
                    .frame(width: state.size, height: state.size)
                    .task(id: canRest ? style : nil) {
                        restingPose = .idle
                        guard canRest, let delay = style.sleepDelay else { return }
                        if style == .playful, state.mood == .idle {
                            restingPose = .play
                            do { try await Task.sleep(for: .seconds(2)) } catch { return }
                            restingPose = .idle
                        }
                        do { try await Task.sleep(for: delay) } catch { return }
                        restingPose = .sleep
                    }
            } else {
                Color.clear.frame(width: state.size, height: state.size)
            }
        }
    }

    private var bubbleColor: Color {
        switch state.mood {
        case .attention: IslandPalette.attention
        case .responseReady: IslandPalette.completed
        case .failed: IslandPalette.failed
        case .ended: IslandPalette.mutedText
        case .working, .editing, .reading, .idle: IslandPalette.primaryText.opacity(0.92)
        }
    }
}

/// Transparent pixels do not own input. A native drag never activates this panel.
@MainActor
final class PetDragView: NSView {
    var onBegin: (() -> Void)?
    var onMove: (() -> Void)?
    var onDrop: (() -> Void)?
    var onImageChange: (() -> Void)?
    var onBadgeClick: (() -> Void)?
    var showsBadge = false
    private var image: NSImage?
    private var bitmap: NSBitmapImageRep?
    private var dragStart: NSPoint?
    private var initialOrigin: NSPoint = .zero
    private var moved = false

    func setImage(_ image: NSImage?) {
        self.image = image
        bitmap = image?.cgImage(forProposedRect: nil, context: nil, hints: nil).map { NSBitmapImageRep(cgImage: $0) }
        onImageChange?()
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        accepts(convert(point, from: superview)) ? self : nil
    }

    func accepts(_ local: NSPoint) -> Bool {
        guard bounds.contains(local) else { return false }
        if showsBadge && isBadge(local) { return true }
        let art = NSRect(x: 0, y: 0, width: bounds.width, height: max(0, bounds.height - 30))
        guard let image, let bitmap, image.size.width > 0, image.size.height > 0 else {
            return art.insetBy(dx: art.width * 0.2, dy: art.height * 0.2).contains(local)
        }
        let scale = min(art.width / image.size.width, art.height / image.size.height)
        let fitted = NSRect(x: art.midX - image.size.width * scale / 2,
                            y: art.midY - image.size.height * scale / 2,
                            width: image.size.width * scale, height: image.size.height * scale)
        guard fitted.contains(local), fitted.width > 0, fitted.height > 0 else { return false }
        let x = min(bitmap.pixelsWide - 1, max(0, Int((local.x - fitted.minX) / fitted.width * Double(bitmap.pixelsWide))))
        let y = min(bitmap.pixelsHigh - 1, max(0, Int((fitted.maxY - local.y) / fitted.height * Double(bitmap.pixelsHigh))))
        return (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.08
    }

    private func isBadge(_ local: NSPoint) -> Bool { local.y >= bounds.height - 26 }

    override func mouseDown(with event: NSEvent) {
        dragStart = NSEvent.mouseLocation
        initialOrigin = window?.frame.origin ?? .zero
        moved = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = dragStart, let window else { return }
        let current = NSEvent.mouseLocation
        if !moved {
            guard hypot(current.x - start.x, current.y - start.y) >= 3 else { return }
            moved = true
            onBegin?()
        }
        window.setFrameOrigin(NSPoint(x: initialOrigin.x + current.x - start.x,
                                      y: initialOrigin.y + current.y - start.y))
        onMove?()
    }

    override func mouseUp(with event: NSEvent) {
        dragStart = nil
        if moved {
            onDrop?()
        } else if showsBadge, isBadge(convert(event.locationInWindow, from: nil)) {
            onBadgeClick?()
        }
        moved = false
    }
}
