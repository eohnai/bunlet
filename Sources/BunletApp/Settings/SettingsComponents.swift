import SwiftUI

/// Dark Settings palette (decision 0037).
enum SettingsStyle {
    static let window = Color(white: 0.012)
    static let tint = Color(red: 0xE0 / 255, green: 0xE6 / 255, blue: 0xF2 / 255)
    static let sidebar = tint.opacity(0.04)
    static let content = tint.opacity(0.06)
    static let card = Color(red: 0x14 / 255, green: 0x15 / 255, blue: 0x17 / 255)
    static let divider = Color(red: 0x24 / 255, green: 0x24 / 255, blue: 0x28 / 255)
    static let text = Color(white: 0xEE / 255)
    static let icon = Color(red: 0xDA / 255, green: 0xDC / 255, blue: 0xE1 / 255)
    static let heading = Color(red: 0x95 / 255, green: 0x99 / 255, blue: 0xA6 / 255)
    static let subtitle = heading
    static let sectionHeader = Color(red: 0x66 / 255, green: 0x6B / 255, blue: 0x75 / 255)
    static let rowInset: CGFloat = 12
}

/// A gray heading over a rounded card of rows.
struct SettingsGroup<Content: View>: View {
    var title: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title).font(.system(size: 15)).foregroundStyle(SettingsStyle.heading)
            }
            VStack(spacing: 0) { content }
                .background(SettingsStyle.card, in: RoundedRectangle(cornerRadius: 10))
        }
    }
}

/// A title, optional gray subtitle and trailing control, with an inset divider below unless it is the last row.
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
            .padding(.vertical, 12)
            .frame(minHeight: 52)
            if !last { Rectangle().fill(SettingsStyle.divider).frame(height: 1).padding(.horizontal, SettingsStyle.rowInset) }
        }
    }

    private var label: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 13)).foregroundStyle(SettingsStyle.text)
            if let subtitle {
                Text(subtitle).font(.system(size: 11)).foregroundStyle(SettingsStyle.subtitle)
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

/// A row with a slider and its value on the right.
struct SettingsSliderRow: View {
    let title: String
    var subtitle: String?
    var last = false
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 1
    let valueText: String

    var body: some View {
        SettingsRow(title: title, subtitle: subtitle, last: last) {
            HStack(spacing: 12) {
                Slider(value: $value, in: range, step: step).frame(width: 180)
                Text(valueText).monospacedDigit().foregroundStyle(SettingsStyle.subtitle)
                    .frame(width: 54, alignment: .trailing)
            }
        }
    }
}

/// Small gray explanation under a group.
struct SettingsFootnote: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(SettingsStyle.subtitle)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
    }
}
