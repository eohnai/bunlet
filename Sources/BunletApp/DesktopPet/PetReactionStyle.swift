enum PetReactionStyle: String, CaseIterable {
    case quiet = "Quiet"
    case standard = "Standard"
    case playful = "Playful"

    static let key = "pet.reactionStyle"

    var sleepDelay: Duration? {
        switch self {
        case .quiet: nil
        case .standard: .seconds(300)
        case .playful: .seconds(120)
        }
    }
}
