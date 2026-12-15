import AppKit
import SwiftUI

/// Minimalist lionhead rabbit silhouette inspired by Bunlet's original white lionhead pet.
/// Subtle ear posture shifts communicate state alongside color so meaning survives color vision differences.
struct BunletMarkShape: Shape {
    enum Posture: Equatable {
        case calm
        case perked
        case drooped
    }

    var posture: Posture = .calm

    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let origin = CGPoint(x: rect.midX - side / 2, y: rect.midY - side / 2)
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: origin.x + x * side, y: origin.y + y * side)
        }

        var path = Path()
        // Left ear (tall, gently angled outward; perks taller on attention).
        let leftTipY: CGFloat = posture == .perked ? 0.04 : 0.08
        let leftTipX: CGFloat = posture == .perked ? 0.28 : 0.25
        path.move(to: pt(0.31, 0.44))
        path.addCurve(to: pt(leftTipX, leftTipY),
                      control1: pt(0.20, 0.30),
                      control2: pt(0.18, 0.14))
        path.addCurve(to: pt(0.45, 0.39),
                      control1: pt(0.34, leftTipY + 0.01),
                      control2: pt(0.42, 0.22))
        path.closeSubpath()

        // Right ear (droops softly on failed turn; perks tall on attention).
        switch posture {
        case .drooped:
            path.move(to: pt(0.57, 0.40))
            path.addCurve(to: pt(0.87, 0.29),
                          control1: pt(0.67, 0.24),
                          control2: pt(0.82, 0.20))
            path.addCurve(to: pt(0.69, 0.47),
                          control1: pt(0.89, 0.38),
                          control2: pt(0.79, 0.45))
            path.closeSubpath()
        case .calm, .perked:
            let rightTipY: CGFloat = posture == .perked ? 0.04 : 0.08
            let rightTipX: CGFloat = posture == .perked ? 0.72 : 0.75
            path.move(to: pt(0.55, 0.39))
            path.addCurve(to: pt(rightTipX, rightTipY),
                          control1: pt(0.58, 0.22),
                          control2: pt(0.66, rightTipY + 0.01))
            path.addCurve(to: pt(0.69, 0.44),
                          control1: pt(0.82, 0.14),
                          control2: pt(0.80, 0.30))
            path.closeSubpath()
        }

        // Plush lionhead face with subtle cheek tufts and soft chin.
        path.move(to: pt(0.50, 0.36))
        path.addCurve(to: pt(0.80, 0.56),
                      control1: pt(0.67, 0.36),
                      control2: pt(0.78, 0.44))
        // Right lionhead cheek fluff
        path.addCurve(to: pt(0.85, 0.67),
                      control1: pt(0.85, 0.59),
                      control2: pt(0.87, 0.63))
        path.addCurve(to: pt(0.77, 0.78),
                      control1: pt(0.84, 0.72),
                      control2: pt(0.82, 0.75))
        // Rounded lower cheek and chin
        path.addCurve(to: pt(0.50, 0.90),
                      control1: pt(0.71, 0.87),
                      control2: pt(0.61, 0.90))
        path.addCurve(to: pt(0.23, 0.78),
                      control1: pt(0.39, 0.90),
                      control2: pt(0.29, 0.87))
        // Left lionhead cheek fluff
        path.addCurve(to: pt(0.15, 0.67),
                      control1: pt(0.18, 0.75),
                      control2: pt(0.16, 0.72))
        path.addCurve(to: pt(0.20, 0.56),
                      control1: pt(0.13, 0.63),
                      control2: pt(0.15, 0.59))
        path.addCurve(to: pt(0.50, 0.36),
                      control1: pt(0.22, 0.44),
                      control2: pt(0.33, 0.36))
        path.closeSubpath()

        return path
    }
}

/// Renders Bunlet's lionhead mark for SwiftUI surfaces and the macOS menu bar template icon.
struct BunletMarkView: View {
    let color: Color
    var posture: BunletMarkShape.Posture = .calm
    var size: CGFloat = 18
    var eyeColor: Color = .black.opacity(0.78)

    var body: some View {
        ZStack {
            BunletMarkShape(posture: posture)
                .fill(color)
            // Subtle round eyes give the lionhead warmth without visual clutter at small sizes.
            if size >= 16 {
                HStack(spacing: size * 0.22) {
                    Circle().fill(eyeColor).frame(width: max(1.8, size * 0.095), height: max(1.8, size * 0.095))
                    Circle().fill(eyeColor).frame(width: max(1.8, size * 0.095), height: max(1.8, size * 0.095))
                }
                .offset(y: size * 0.14)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// Template image for the macOS menu bar so the system tints it for Light/Dark menu bars.
    @MainActor
    static func menuBarTemplateImage(pointSize: CGFloat = 17) -> NSImage {
        let image = NSImage(size: NSSize(width: pointSize, height: pointSize), flipped: true) { bounds in
            let inset = bounds.insetBy(dx: 0.5, dy: 0.5)
            let cgPath = BunletMarkShape(posture: .calm).path(in: inset).cgPath
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.setFillColor(NSColor.black.cgColor)
            context.addPath(cgPath)
            context.fillPath()
            // Punch tiny eye cutouts for crisp template legibility.
            let eyeDiameter = max(1.6, inset.width * 0.11)
            let eyeY = inset.midY + inset.height * 0.13 - eyeDiameter / 2
            let eyeOffset = inset.width * 0.13
            context.setBlendMode(.clear)
            context.fillEllipse(in: CGRect(x: inset.midX - eyeOffset - eyeDiameter / 2, y: eyeY,
                                           width: eyeDiameter, height: eyeDiameter))
            context.fillEllipse(in: CGRect(x: inset.midX + eyeOffset - eyeDiameter / 2, y: eyeY,
                                           width: eyeDiameter, height: eyeDiameter))
            return true
        }
        image.isTemplate = true
        return image
    }
}
