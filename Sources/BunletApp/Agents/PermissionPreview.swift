import SwiftUI

struct PermissionPreview: View {
    let summary: ActionPayloadSummary
    @State private var expanded = false
    @State private var raw = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let headline = summary.headline {
                if let label = summary.label {
                    Text(label)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(IslandPalette.mutedText)
                }
                Text(verbatim: headline)
                    .lineLimit(expanded ? nil : 4)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                if summary.label == "Command" {
                    Button(expanded ? "Collapse command" : "Show full command") { expanded.toggle() }
                        .buttonStyle(.borderless)
                }
                if let note = summary.note {
                    Text(verbatim: note)
                        .font(.system(size: 11))
                        .foregroundStyle(IslandPalette.mutedText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button {
                    raw.toggle()
                } label: {
                    Label(raw ? "Hide raw input" : "Show raw input", systemImage: raw ? "chevron.down" : "chevron.right")
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(IslandPalette.secondaryText)
            }
            if raw || summary.headline == nil { scrollText(summary.rawJSON) }
        }
        .font(.system(size: 12, design: .monospaced))
        .foregroundStyle(IslandPalette.primaryText)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func scrollText(_ text: String) -> some View {
        ScrollView {
            Text(verbatim: text).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxHeight: 160)
        .fixedSize(horizontal: false, vertical: true)
    }
}
