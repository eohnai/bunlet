import Pet
import SwiftUI

struct PetsAndIconsSettingsPage: View {
    let actions: AppSettingsActions
    @State private var petPercent: Double
    @State private var customizing = false

    init(defaults: UserDefaults, actions: AppSettingsActions) {
        self.actions = actions
        let percent = PetPreferences(defaults: defaults).size / BunletSettings.petBaseSize * 100
        _petPercent = State(initialValue: min(max(percent, BunletSettings.petPercentRange.lowerBound),
                                              BunletSettings.petPercentRange.upperBound))
    }

    var body: some View {
        SettingsGroup(title: "Desktop Pet") {
            SettingsSliderRow(title: "Pet size", subtitle: "50–150%", value: $petPercent,
                              range: BunletSettings.petPercentRange, step: 5, valueText: "\(Int(petPercent))%")
                .onChange(of: petPercent) { _, value in actions.resizePet(value / 100 * BunletSettings.petBaseSize) }
            SettingsRow(title: "Pet mode",
                        subtitle: "Drag the island pill down to take the pet out. Drop it on the island to put it back.",
                        last: actions.petLibrary() == nil) {
                HStack {
                    Button("Show Pet", action: actions.showPet)
                    Button("Return Pet", action: actions.returnPet)
                }
            }
            if let library = actions.petLibrary() {
                SettingsBlock(last: true) {
                    DisclosureGroup(isExpanded: $customizing) {
                        PetLibraryView(library: library).padding(.top, 8)
                    } label: {
                        Text("Customize pet").font(.system(size: 13)).foregroundStyle(SettingsStyle.text)
                    }
                }
            }
        }
    }
}
