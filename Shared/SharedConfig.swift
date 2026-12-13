import DeviceActivity
import Foundation
import ManagedSettings

/// State shared between the app and its DeviceActivity monitor extension.
/// Both read and write the same App Group, so the extension can end a lock
/// while the app is not running.
enum Shared {
    /// The App Group identifier. It comes from the `USEFUL_APP_GROUP` build setting
    /// (see Config/Signing.xcconfig) through each target's Info.plist.
    static let appGroup: String = {
        guard let id = Bundle.main.object(forInfoDictionaryKey: "UsefulAppGroup") as? String,
              !id.isEmpty else {
            fatalError("UsefulAppGroup is missing from Info.plist")
        }
        return id
    }()

    static let defaults: UserDefaults = {
        guard let defaults = UserDefaults(suiteName: appGroup) else {
            fatalError("Cannot open App Group \(appGroup). Check the target's entitlements.")
        }
        return defaults
    }()

    enum Key {
        static let lockEndsAt = "lockEndsAt"
        static let lockMinutes = "lockMinutes"
        static let allowedSelection = "allowedSelection"
        static let blockAppInstalls = "blockAppInstalls"
        static let lockGoesOffline = "lockGoesOffline"
        static let offlineEndsAt = "offlineEndsAt"
        static let wasAuthorized = "wasAuthorized"
    }
}

extension ManagedSettingsStore.Name {
    /// The store that holds the restrictions for a lock.
    static let lock = Self("useful.lock")
}

extension DeviceActivityName {
    /// The monitored activity whose end lifts a lock.
    static let lock = Self("useful.lock")
}
