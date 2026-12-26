import Foundation
import Observation

#if os(iOS)
import UIKit
#elseif os(macOS)
import IOKit.pwr_mgt
#endif

/// Native Wake-Lock-Steuerung für iOS, iPadOS und macOS.
/// Verhindert den Bildschirm-Ruhezustand beim Kochen.
@Observable
@MainActor
final class WakeLockService {
    private(set) var isActive: Bool = false

    #if os(macOS)
    private var assertionID: IOPMAssertionID = 0
    private var hasAssertion: Bool = false
    #endif

    func acquire() {
        guard !isActive else { return }
        #if os(iOS)
        UIApplication.shared.isIdleTimerDisabled = true
        isActive = true
        #elseif os(macOS)
        let reason = "Rezepte Kochmodus hält Bildschirm aktiv" as CFString
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason,
            &assertionID
        )
        if result == kIOReturnSuccess {
            hasAssertion = true
            isActive = true
        }
        #endif
    }

    func release() {
        guard isActive else { return }
        #if os(iOS)
        UIApplication.shared.isIdleTimerDisabled = false
        isActive = false
        #elseif os(macOS)
        if hasAssertion {
            IOPMAssertionRelease(assertionID)
            hasAssertion = false
            assertionID = 0
        }
        isActive = false
        #endif
    }

    @discardableResult
    func toggle() -> Bool {
        if isActive {
            release()
        } else {
            acquire()
        }
        return isActive
    }
}
