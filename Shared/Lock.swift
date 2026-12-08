import FamilyControls
import Foundation
import ManagedSettings

/// Applies and lifts the restrictions of a lock.
enum Lock {
    /// Shortest and longest lock, in minutes. iPadOS will not schedule a
    /// DeviceActivity interval shorter than 15 minutes.
    static let minimumMinutes = 15
    static let maximumMinutes = 8 * 60

    /// A lock ending within this many seconds counts as ended. The monitor
    /// extension uses it to tell the real end of a lock from a stale callback.
    static let endTolerance: TimeInterval = 120

    private static let store = ManagedSettingsStore(named: .lock)

    static func clampMinutes(_ minutes: Int) -> Int {
        min(max(minutes, minimumMinutes), maximumMinutes)
    }

    /// When the current lock ends, or nil when there is no lock.
    static var endsAt: Date? {
        get {
            let seconds = Shared.defaults.double(forKey: Shared.Key.lockEndsAt)
            return seconds > 0 ? Date(timeIntervalSince1970: seconds) : nil
        }
        set {
            if let newValue {
                Shared.defaults.set(newValue.timeIntervalSince1970, forKey: Shared.Key.lockEndsAt)
            } else {
                Shared.defaults.removeObject(forKey: Shared.Key.lockEndsAt)
            }
        }
    }

    /// Shields every app except the allowed ones.
    static func applyRestrictions(allowing selection: FamilyActivitySelection, blockAppInstalls: Bool) {
        store.shield.applicationCategories = .all(except: selection.applicationTokens)
        store.application.denyAppInstallation = blockAppInstalls ? true : nil
    }

    /// Lifts every restriction and forgets the lock.
    static func liftRestrictions() {
        store.clearAllSettings()
        endsAt = nil
    }
}
