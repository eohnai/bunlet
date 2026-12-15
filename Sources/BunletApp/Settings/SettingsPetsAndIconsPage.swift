import Pet
import SwiftUI

struct PetsAndIconsSettingsPage: View {
    let actions: AppSettingsActions
    let isActive: Bool
    let media: CompanionMedia
    @AppStorage(PetReactionStyle.key) private var style = PetReactionStyle.standard
    @State private var petPercent: Double

    init(defaults: UserDefaults, actions: AppSettingsActions, isActive: Bool, media: CompanionMedia) {
        self.media = media
        self.actions = actions
        self.isActive = isActive
        let percent = PetPreferences(defaults: defaults).size / BunletSettings.petBaseSize * 100
        _petPercent = State(initialValue: min(max(percent, BunletSettings.petPercentRange.lowerBound),
                                              BunletSettings.petPercentRange.upperBound))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            SettingsGroup(title: "Desktop Pet") {
                SettingsToggleRow(title: "Show pet on desktop",
                                  subtitle: "Drag the island down to bring the pet out. Drop it on the island to put it back.",
                                  isOn: Binding(get: { actions.desktopPetMode() ?? false }, set: { show in
                    if show { actions.showPet() } else { actions.returnPet() }
                }))
                .disabled(actions.desktopPetMode() == nil)
                SettingsSliderRow(title: "Pet size", value: $petPercent,
                                  range: BunletSettings.petPercentRange, step: 5, valueText: "\(Int(petPercent))%")
                    .onChange(of: petPercent) { _, value in actions.resizePet(value / 100 * BunletSettings.petBaseSize) }
                SettingsMenuRow(title: "Idle reactions",
                                subtitle: "Standard rests after five minutes. Playful greets you and rests after two. Quiet stays idle.",
                                last: true, width: 120, selection: $style,
                                options: PetReactionStyle.allCases.map { ($0.rawValue, $0) })
            }
            if let library = actions.petLibrary() {
                PetLibraryView(library: library)
                if let pet = library.presentation {
                    PetAnimationGallery(pet: pet, isActive: isActive)
                }
            }
            IslandIconsSettings(media: media)
        }
    }
}
