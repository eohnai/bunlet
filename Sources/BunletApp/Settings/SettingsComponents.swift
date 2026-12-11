import AppKit
import SwiftUI

/// Adaptive macOS semantic tokens for the Settings window (Default system theme, Light and Dark mode).
/// Centralized here so selectable Island + Settings themes can swap these tokens cleanly later.
enum SettingsStyle {
    static let window = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.105, green: 0.105, blue: 0.112, alpha: 1)
            : NSColor(srgbRed: 0.961, green: 0.961, blue: 0.969, alpha: 1)
    })
    static let sidebar = window
    static let content = window
    static let card = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.148, green: 0.148, blue: 0.158, alpha: 1)
            : NSColor.white
    })
    static let cardBorder = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor.white.withAlphaComponent(0.085)
            : NSColor.black.withAlphaComponent(0.08)
    })
    static let divider = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor.white.withAlphaComponent(0.075)
            : NSColor.black.withAlphaComponent(0.07)
    })
    static let selectionFill = Color.accentColor.opacity(0.14)
    static let hoverFill = Color.primary.opacity(0.045)
    static let badgeFill = Color.primary.opacity(0.075)
    static let text = Color.primary
    static let icon = Color.secondary
    static let heading = Color.secondary
    static let subtitle = Color.secondary
    static let sectionHeader = Color.secondary.opacity(0.85)
    static let rowInset: CGFloat = 14
}

/// Native AppKit sidebar translucency, falling back to solid window fill when Reduce Transparency is enabled.
struct SettingsSidebarMaterial: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        if reduceTransparency {
            SettingsStyle.sidebar
        } else {
            VisualEffectBackdrop(material: .sidebar, blendingMode: .behindWindow)
        }
    }
}

private struct VisualEffectBackdrop: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}

/// A subtle macOS section heading (with optional trailing header action) over a lifted rounded card of rows.
struct SettingsGroup<HeaderAccessory: View, Content: View>: View {
    var title: String?
    @ViewBuilder let headerAccessory: HeaderAccessory
    @ViewBuilder let content: Content

    init(title: String? = nil, @ViewBuilder content: () -> Content) where HeaderAccessory == EmptyView {
        self.title = title
        self.headerAccessory = EmptyView()
        self.content = content()
    }

    init(title: String?, @ViewBuilder headerAccessory: () -> HeaderAccessory, @ViewBuilder content: () -> Content) {
        self.title = title
        self.headerAccessory = headerAccessory()
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if let title {
                HStack(alignment: .firstTextBaseline) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(SettingsStyle.heading)
                    Spacer()
                    headerAccessory
                }
                .padding(.horizontal, 4)
            }
            VStack(spacing: 0) { content }
                .background(SettingsStyle.card, in: RoundedRectangle(cornerRadius: 10))
                .overlay {
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(SettingsStyle.cardBorder, lineWidth: 1)
                }
        }
    }
}

/// A title, optional secondary subtitle and trailing control, with an inset divider below unless it is the last row.
struct SettingsRow<Trailing: View>: View {
    let title: String
    var subtitle: String?
    var last = false
    @ViewBuilder let trailing: Trailing

    var body: some View {
        VStack(spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) {
                    label
                        .frame(minWidth: 150, idealWidth: 150, maxWidth: .infinity, alignment: .leading)
                    trailing.fixedSize(horizontal: true, vertical: false)
                }
                VStack(alignment: .leading, spacing: 8) {
                    label
                    trailing.frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, SettingsStyle.rowInset)
            .padding(.vertical, 10)
            .frame(minHeight: subtitle == nil ? 44 : 50)
            if !last { Rectangle().fill(SettingsStyle.divider).frame(height: 1).padding(.horizontal, SettingsStyle.rowInset) }
        }
    }

    private var label: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 13)).foregroundStyle(SettingsStyle.text)
            if let subtitle {
                Text(subtitle).font(.system(size: 11.5)).foregroundStyle(SettingsStyle.subtitle)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// A switch row bound to a setting.
struct SettingsToggleRow: View {
    let title: String
    var subtitle: String?
    var last = false
    let isOn: Binding<Bool>

    var body: some View {
        SettingsRow(title: title, subtitle: subtitle, last: last) {
            Toggle(title, isOn: isOn).toggleStyle(.switch).labelsHidden()
        }
    }
}

/// Free-form content inside a card, padded like a row.
struct SettingsBlock<Content: View>: View {
    var last = false
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            content
                .padding(.horizontal, SettingsStyle.rowInset)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !last { Rectangle().fill(SettingsStyle.divider).frame(height: 1).padding(.horizontal, SettingsStyle.rowInset) }
        }
    }
}

/// A row with a segmented picker for two options or a pop-up menu for longer lists.
struct SettingsMenuRow<Value: Hashable>: View {
    let title: String
    var subtitle: String?
    var last = false
    var width: CGFloat = 200
    @Binding var selection: Value
    let options: [(label: String, value: Value)]

    var body: some View {
        SettingsRow(title: title, subtitle: subtitle, last: last) {
            let picker = Picker(title, selection: $selection) {
                ForEach(options, id: \.value) { Text($0.label).tag($0.value) }
            }
            .labelsHidden()
            if options.count == 2 {
                picker.pickerStyle(.segmented)
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(minWidth: width, alignment: .trailing)
            } else {
                picker.pickerStyle(.menu)
                    .frame(width: width)
            }
        }
    }
}

/// A clean, tickless macOS slider row that snaps values in its binding without AppKit's crowded tick marks.
struct SettingsSliderRow: View {
    let title: String
    var subtitle: String?
    var last = false
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double? = nil
    let valueText: String

    private var snappedValue: Binding<Double> {
        Binding(get: { value }, set: { incoming in
            let next: Double
            if let step, step > 0 {
                next = ((incoming - range.lowerBound) / step).rounded() * step + range.lowerBound
            } else {
                next = incoming
            }
            value = min(max(next, range.lowerBound), range.upperBound)
        })
    }

    var body: some View {
        SettingsRow(title: title, subtitle: subtitle, last: last) {
            HStack(spacing: 12) {
                Slider(value: snappedValue, in: range).frame(width: 180)
                Text(valueText).font(.system(size: 12)).monospacedDigit().foregroundStyle(SettingsStyle.subtitle)
                    .frame(width: 54, alignment: .trailing)
            }
        }
    }
}

/// Small secondary explanation under a group.
struct SettingsFootnote: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 11.5))
            .foregroundStyle(SettingsStyle.subtitle)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
    }
}
