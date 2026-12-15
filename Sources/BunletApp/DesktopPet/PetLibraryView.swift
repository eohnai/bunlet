import Pet
import SwiftUI

struct PetAnimationGallery: View {
    let pet: PetPresentation
    let isActive: Bool

    var body: some View {
        HStack(spacing: 4) {
            ForEach(PetPose.allCases, id: \.rawValue) { pose in
                VStack(spacing: 6) {
                    PetView(presentation: pet, pose: pose, isVisible: isActive)
                        .aspectRatio(1, contentMode: .fit)
                        .frame(maxWidth: 64)
                        .accessibilityHidden(true)
                    Text(pose.rawValue.capitalized)
                        .font(.caption)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .frame(minWidth: 0, maxWidth: .infinity)
            }
        }
    }
}

/// The built-in rabbit is the default; choosing an image, sprite sheet or pack replaces it (decision 0020).
struct PetLibraryView: View {
    let library: PetLibraryModel
    @State private var choosingPet = false
    @State private var choosingImport = false
    @State private var makingPrompt = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsGroup(title: "Custom Pet") {
                SettingsRow(title: "Current pet", subtitle: library.presentation?.name ?? "Artwork unavailable") {
                    HStack(spacing: 12) {
                        if let presentation = library.presentation {
                            PetView(presentation: presentation, isVisible: false)
                                .frame(width: 38, height: 38)
                                .accessibilityHidden(true)
                        }
                        if !library.choices.isEmpty {
                            Button("Change…") { choosingPet = true }
                                .accessibilityLabel("Change pet")
                                .popover(isPresented: $choosingPet, arrowEdge: .trailing) { petChoices }
                                .disabled(library.busy)
                        }
                    }
                }
                SettingsRow(title: "Import artwork", subtitle: "Animate a PNG offline or import a sprite sheet or pet pack.") {
                    Button("Import…") { choosingImport = true }
                        .accessibilityLabel("Import pet artwork")
                        .popover(isPresented: $choosingImport, arrowEdge: .trailing) { importChoices }
                        .disabled(library.busy)
                }
                SettingsRow(title: "Animated pet", subtitle: "Copy a prompt and import the PNG from your image generator.", last: true) {
                    Button("Create with AI…") { makingPrompt = true }
                        .disabled(library.busy)
                        .sheet(isPresented: $makingPrompt) { PetPromptView(library: library) }
                }
            }
            if library.busy {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    SettingsFootnote(library.message ?? "Working with pet artwork…")
                    Spacer()
                    Button("Cancel", action: library.cancel)
                }
                .padding(.horizontal, SettingsStyle.rowInset)
            } else if let message = library.message {
                HStack {
                    SettingsFootnote(message).textSelection(.enabled)
                    if library.savedSelectionNeedsReset {
                        Spacer()
                        Button("Use Built-in Pet") { library.select("builtin") }
                    }
                }
            }
        }
    }

    private var petChoices: some View {
        ScrollView {
            Picker("Choose a pet", selection: Binding(get: { library.selectedID }, set: { id in
                choosingPet = false
                library.select(id)
            })) {
                Text("\(PetArtwork.presentation()?.name ?? "Rabbit") (built-in)").tag("builtin")
                ForEach(library.choices) { choice in Text(choice.name).help(choice.name).tag(choice.id) }
            }
            .pickerStyle(.radioGroup)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
        }
        .frame(width: 300, height: min(290, 65 + CGFloat(library.choices.count) * 28))
    }

    private var importChoices: some View {
        SettingsGroup(title: "Import Artwork") {
            importRow("PNG image", subtitle: "Animate one transparent PNG.", action: library.choosePNG)
            importRow("Sprite sheet", subtitle: "PNG with seven rows of square frames.", action: library.chooseSpriteSheet)
            importRow("Pet pack", subtitle: "Folder with manifest.json and PNG frames.", last: true, action: library.chooseImport)
        }
        .frame(width: 330)
        .padding(16)
    }

    private func importRow(_ title: String, subtitle: String, last: Bool = false, action: @escaping () -> Void) -> some View {
        SettingsRow(title: title, subtitle: subtitle, last: last) {
            Button("Choose…") {
                choosingImport = false
                action()
            }
            .accessibilityLabel("Choose \(title.lowercased())")
        }
    }
}
