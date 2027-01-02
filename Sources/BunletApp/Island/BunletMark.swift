import AppKit
import SwiftUI

/// The Holland Lop uses the same 100-unit grid as the small app icon.
struct BunletMarkShape: Shape {
    enum Posture: Equatable {
        case calm
        case perked
        case drooped
    }

    /// The eyes tell states apart without color.
    enum Eyes: Equatable {
        case open
        case closed
        case smiling
    }

    var posture: Posture = .calm
    var eyes: Eyes = .open

    func path(in rect: CGRect) -> Path {
        let unit = min(rect.width, rect.height) / 100
        // Lifted ears make the rabbit shorter, so move it down to stay level with the other states.
        let drop: CGFloat = posture == .perked ? 4 : 0
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.midX + (x - 50) * unit, y: rect.midY + (y + drop - 50) * unit)
        }

        // Lift both ears for attention. Lower the right ear after a failed turn.
        let lift: CGFloat = posture == .perked ? 26 : 0
        let rightLift: CGFloat = posture == .drooped ? -13 : lift
        var path = Path()
        path.move(to: point(50, 15))
        path.addQuadCurve(to: point(40, 20), control: point(36, 4))
        path.addCurve(to: point(14, 82 - lift), control1: point(12, 26), control2: point(-1, 80 - lift))
        path.addCurve(to: point(28, 42), control1: point(30, 84 - lift), control2: point(10, 60 - lift / 2))
        path.addCurve(to: point(50, 74), control1: point(23, 58), control2: point(29, 74))
        path.addCurve(to: point(72, 42), control1: point(71, 74), control2: point(77, 58))
        path.addCurve(to: point(86, 82 - rightLift), control1: point(90, 60 - rightLift / 2),
                      control2: point(70, 84 - rightLift))
        path.addCurve(to: point(60, 20), control1: point(101, 80 - rightLift), control2: point(88, 26))
        path.addQuadCurve(to: point(50, 15), control: point(64, 4))
        path.closeSubpath()

        // Even-odd fill leaves the eyes clear on any background.
        for x: CGFloat in [37, 63] {
            switch eyes {
            case .open:
                path.addEllipse(in: CGRect(origin: point(x - 5, 45), size: CGSize(width: 10 * unit, height: 12 * unit)))
            case .closed:
                path.addPath(curvedEye(from: point(x - 5, 50), to: point(x + 5, 50), control: point(x, 58), width: 5 * unit))
            case .smiling:
                path.addPath(curvedEye(from: point(x - 5, 54), to: point(x + 5, 54), control: point(x, 44), width: 5 * unit))
            }
        }
        return path
    }

    private func curvedEye(from start: CGPoint, to end: CGPoint, control: CGPoint, width: CGFloat) -> Path {
        var line = Path()
        line.move(to: start)
        line.addQuadCurve(to: end, control: control)
        return line.strokedPath(StrokeStyle(lineWidth: width, lineCap: .round))
    }
}

struct BunletMarkView: View {
    let color: Color
    var posture: BunletMarkShape.Posture = .calm
    var eyes: BunletMarkShape.Eyes = .open
    var size: CGFloat = 18

    var body: some View {
        BunletMarkShape(posture: posture, eyes: eyes)
            .fill(color, style: FillStyle(eoFill: true))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }

    @MainActor
    static func menuBarTemplateImage(pointSize: CGFloat = 19) -> NSImage {
        let image = NSImage(size: NSSize(width: pointSize, height: pointSize), flipped: true) { bounds in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            let mark = BunletMarkShape().path(in: bounds).cgPath
            // The artwork leaves more room below the rabbit than above it, so center what is visible.
            context.translateBy(x: 0, y: bounds.midY - mark.boundingBoxOfPath.midY)
            context.setFillColor(NSColor.black.cgColor)
            context.addPath(mark)
            context.fillPath(using: .evenOdd)
            return true
        }
        image.isTemplate = true
        return image
    }
}
