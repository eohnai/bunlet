import Foundation
import IOKit.pwr_mgt

@MainActor
protocol IdleSleepRequesting {
    func acquire(display: Bool, seconds: TimeInterval?) -> UInt32?
    func release(_ id: UInt32) -> Bool
}

struct IdleSleepRequest: IdleSleepRequesting {
    func acquire(display: Bool, seconds: TimeInterval?) -> UInt32? {
        let type = display ? kIOPMAssertionTypePreventUserIdleDisplaySleep : kIOPMAssertionTypePreventUserIdleSystemSleep
        var id: IOPMAssertionID = 0
        let result = IOPMAssertionCreateWithDescription(
            type as CFString, "Bunlet Keep Awake" as CFString, nil, nil, nil, seconds ?? 0,
            "TimeoutActionRelease" as CFString, &id)
        return result == kIOReturnSuccess ? id : nil
    }

    func release(_ id: UInt32) -> Bool {
        // A timed assertion may have already been released by macOS.
        guard IOPMAssertionCopyProperties(id) != nil else { return true }
        let result = IOPMAssertionRelease(id)
        return result == kIOReturnSuccess || result == kIOReturnNotFound
    }
}
