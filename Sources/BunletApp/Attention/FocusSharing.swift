import Foundation
import Intents
import Observation
import Security

@MainActor
@Observable
final class FocusSharing {
    private static let preference = "attention.followFocus"
    private let defaults: UserDefaults
    private(set) var enabled: Bool {
        didSet { defaults.set(enabled, forKey: Self.preference) }
    }
    private(set) var requesting = false
    private(set) var message: String?

    init(defaults: UserDefaults) {
        self.defaults = defaults
        enabled = defaults.bool(forKey: Self.preference)
    }

    var isQuiet: Bool {
        guard enabled, Self.supported else { return false }
        let center = INFocusStatusCenter.default
        return center.authorizationStatus == .authorized && center.focusStatus.isFocused == true
    }

    static let supported: Bool = {
        guard Bundle.main.object(forInfoDictionaryKey: "NSFocusStatusUsageDescription") != nil,
              let task = SecTaskCreateFromSelf(nil) else { return false }
        let key = "com.apple.developer.usernotifications.communication" as CFString
        return SecTaskCopyValueForEntitlement(task, key, nil) as? Bool == true
    }()

    func refresh() {
        guard Self.supported else {
            message = "This build lacks the Communication Notifications capability required for Focus."
            return
        }
        let center = INFocusStatusCenter.default
        switch center.authorizationStatus {
        case .authorized:
            message = enabled && center.focusStatus.isFocused == nil ? "macOS isn’t sharing Focus status." : nil
        case .denied, .restricted:
            message = "Allow Focus access in System Settings to silence alerts during Focus."
        case .notDetermined: message = nil
        @unknown default: message = "Focus status is unavailable."
        }
    }

    func setEnabled(_ value: Bool) {
        guard value, Self.supported else {
            enabled = false
            return
        }
        let center = INFocusStatusCenter.default
        if center.authorizationStatus == .notDetermined {
            requesting = true
            center.requestAuthorization { [weak self] status in
                Task { @MainActor in
                    guard let self else { return }
                    self.requesting = false
                    self.enabled = status == .authorized
                    self.refresh()
                }
            }
        } else {
            enabled = center.authorizationStatus == .authorized
            refresh()
        }
    }
}
