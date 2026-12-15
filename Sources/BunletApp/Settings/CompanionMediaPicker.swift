import SwiftUI

struct CompanionMediaPicker: View {
    let media: CompanionMedia
    let asset: CompanionAsset
    let title: String
    @State private var choosing = false
    @State private var issue: String?

    private var custom: Bool {
        switch asset {
        case .icon(let phase): media.icon(phase) != nil
        case .sound(let event): media.hasCustomSound(event)
        }
    }

    var body: some View {
        Menu {
            Button("Choose File…") { choosing = true }
            if custom {
                Button("Restore Default") {
                    do { try media.reset(asset) }
                    catch { issue = "Bunlet couldn’t remove its copy. Check the Application Support folder." }
                }
            }
        } label: {
            Text(custom ? "Custom" : "Default")
        }
        .fixedSize()
        .accessibilityLabel("Customize \(title)")
        .help(asset.requirements)
        .fileImporter(isPresented: $choosing, allowedContentTypes: asset.types) { result in
            do {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                try media.apply(CompanionMedia.read(url, limit: asset.limit), to: asset)
            } catch CompanionMedia.Failure.storage {
                issue = "Bunlet couldn’t save its copy. Check the Application Support folder."
            } catch {
                issue = asset.requirements
            }
        }
        .alert("Couldn’t update \(title)", isPresented: Binding(
            get: { issue != nil }, set: { if !$0 { issue = nil } }
        )) { Button("OK") { issue = nil } } message: { Text(issue ?? "") }
    }
}

struct IslandIconsSettings: View {
    let media: CompanionMedia

    var body: some View {
        SettingsGroup(title: "Closed Island Icons") {
            ForEach(CompanionAsset.icons, id: \.phase) { phase, title in
                SettingsRow(title: title, last: phase == CompanionAsset.icons.last?.phase) {
                    HStack(spacing: 10) {
                        Group {
                            if let image = media.icon(phase) {
                                Image(nsImage: image).resizable().scaledToFit().frame(width: 20, height: 20)
                            } else {
                                IslandPhaseIcon(phase: phase, size: 28, animates: false)
                            }
                        }
                        .frame(width: 34, height: 34)
                        .background(.black, in: RoundedRectangle(cornerRadius: 9))
                        CompanionMediaPicker(media: media, asset: .icon(phase), title: title)
                    }
                }
            }
        }
    }
}
