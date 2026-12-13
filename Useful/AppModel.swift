import Combine
import DeviceActivity
import FamilyControls
import Foundation
import Observation

@MainActor
@Observable
final class AppModel {
    private(set) var authorizationStatus: AuthorizationStatus

    /// The apps that stay usable during a lock.
    var allowedSelection: FamilyActivitySelection {
        didSet { Self.save(allowedSelection) }
    }

    /// How long a lock lasts. Clamped to Lock's limits when used.
    var lockMinutes: Int {
        didSet { Shared.defaults.set(lockMinutes, forKey: Shared.Key.lockMinutes) }
    }

    /// Whether a lock also stops apps from being installed.
    var blockAppInstalls: Bool {
        didSet { Shared.defaults.set(blockAppInstalls, forKey: Shared.Key.blockAppInstalls) }
    }

    /// Whether a lock also turns the internet off, for the same time.
    var lockGoesOffline: Bool {
        didSet { Shared.defaults.set(lockGoesOffline, forKey: Shared.Key.lockGoesOffline) }
    }

    /// When the current lock ends, or nil when unlocked.
    private(set) var lockEndsAt: Date?

    /// True while a lock is being set up (turning the internet off can
    /// first show the system's prompt to allow the VPN configuration).
    private(set) var isStartingLock = false

    var errorMessage: String?

    let offline: OfflineMode

    @ObservationIgnored private var authorizationUpdates: Task<Void, Never>?

    var isAuthorized: Bool { authorizationStatus == .approved }
    var isLocked: Bool { lockEndsAt != nil }
    var allowedAppCount: Int { allowedSelection.applicationTokens.count }

    init() {
        let defaults = Shared.defaults
        allowedSelection = Self.loadSelection()
        let savedMinutes = defaults.integer(forKey: Shared.Key.lockMinutes)
        lockMinutes = savedMinutes == 0 ? 60 : Lock.clampMinutes(savedMinutes)
        blockAppInstalls = defaults.bool(forKey: Shared.Key.blockAppInstalls)
        lockGoesOffline = defaults.object(forKey: Shared.Key.lockGoesOffline) as? Bool ?? true
        lockEndsAt = Lock.endsAt
        authorizationStatus = AuthorizationCenter.shared.authorizationStatus
        offline = OfflineMode()

        // The status can also change in Settings, so follow it.
        authorizationUpdates = Task { [weak self] in
            for await status in AuthorizationCenter.shared.$authorizationStatus.values {
                self?.authorizationStatus = status
            }
        }

        // The status reads "not determined" at every launch until the app
        // asks again. Once granted, asking again shows nothing.
        if defaults.bool(forKey: Shared.Key.wasAuthorized) {
            Task { await requestAuthorization(quietly: true) }
        }
    }

    func requestAuthorization(quietly: Bool = false) async {
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
        } catch {
            if !quietly {
                errorMessage = "Screen Time access wasn't granted. \(error.localizedDescription)"
            }
        }
        authorizationStatus = AuthorizationCenter.shared.authorizationStatus
        Shared.defaults.set(isAuthorized, forKey: Shared.Key.wasAuthorized)
    }

    /// Starts a lock that ends `lockMinutes` from now. With
    /// `lockGoesOffline`, the internet goes off first, until the same end;
    /// if that fails, nothing is locked.
    func lock() async {
        guard isAuthorized else {
            errorMessage = "Allow Screen Time access before locking."
            return
        }
        guard !isLocked, !isStartingLock else { return }
        isStartingLock = true
        defer { isStartingLock = false }

        let goesOffline = lockGoesOffline
        if goesOffline {
            // Before the end is set: the first time, iPadOS asks to allow
            // the VPN configuration, and that can take a while.
            do {
                try await offline.install()
            } catch {
                errorMessage = Self.offlineFailure(error)
                return
            }
        }

        let start = Date()
        let end = start.addingTimeInterval(TimeInterval(Lock.clampMinutes(lockMinutes) * 60))
        let schedule = Self.schedule(from: start, to: end)

        if goesOffline {
            do {
                try await offline.start(until: end)
            } catch {
                errorMessage = Self.offlineFailure(error)
                return
            }
        }

        // Record the end first, so a stale callback from the previous
        // schedule cannot lift the new lock.
        Lock.endsAt = end
        let center = DeviceActivityCenter()
        center.stopMonitoring([.lock])
        do {
            try center.startMonitoring(.lock, during: schedule)
        } catch {
            Lock.endsAt = nil
            if goesOffline { await offline.stop() }
            errorMessage = "iPadOS couldn't schedule the unlock, so nothing was locked. \(error.localizedDescription)"
            return
        }

        Lock.applyRestrictions(allowing: allowedSelection, blockAppInstalls: blockAppInstalls)
        lockEndsAt = end
    }

    private static func offlineFailure(_ error: Error) -> String {
        "useful couldn't turn the internet off, so nothing was locked. \(error.localizedDescription) "
            + "To lock apps without going offline, turn off \"Turn off the internet\" in Settings."
    }

    /// Ends the current lock now, and turns the internet back on. Refused
    /// unless `passage` is exactly the unlock passage, typed out on the
    /// Emergency Unlock sheet.
    @discardableResult
    func endLockEarly(passage: String) -> Bool {
        guard isLocked, passage == UnlockPassage.text else { return false }
        // Lifted first: stopping the schedule makes the monitor extension
        // check, and it finds no lock left to keep.
        Lock.liftRestrictions()
        DeviceActivityCenter().stopMonitoring([.lock])
        lockEndsAt = nil
        Task { await offline.stop() }
        return true
    }

    /// Syncs with the shared state, and lifts a lock whose time is up in case
    /// the monitor extension did not run. The tunnel ends itself at the same
    /// time; `offline.refresh()` stops it if it is still running.
    func refresh() {
        authorizationStatus = AuthorizationCenter.shared.authorizationStatus
        lockEndsAt = Lock.endsAt

        if let end = lockEndsAt, end <= Date() {
            DeviceActivityCenter().stopMonitoring([.lock])
            Lock.liftRestrictions()
            lockEndsAt = nil
        }

        Task { await offline.refresh() }
    }

    /// A one-off schedule from `start` to `end`. Hour, minute and second
    /// components are the form known to fire intervalDidEnd; an end earlier
    /// in the day than the start means the next day. If iPadOS reads them as
    /// a different interval, full dates are used instead.
    private static func schedule(from start: Date, to end: Date) -> DeviceActivitySchedule {
        let calendar = Calendar.current
        let timeOnly: Set<Calendar.Component> = [.hour, .minute, .second]
        let schedule = DeviceActivitySchedule(
            intervalStart: calendar.dateComponents(timeOnly, from: start),
            intervalEnd: calendar.dateComponents(timeOnly, from: end),
            repeats: false
        )
        if let interval = schedule.nextInterval, abs(interval.end.timeIntervalSince(end)) < 60 {
            return schedule
        }
        let fullDate: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        return DeviceActivitySchedule(
            intervalStart: calendar.dateComponents(fullDate, from: start),
            intervalEnd: calendar.dateComponents(fullDate, from: end),
            repeats: false
        )
    }

    private static func loadSelection() -> FamilyActivitySelection {
        guard let data = Shared.defaults.data(forKey: Shared.Key.allowedSelection),
              let selection = try? JSONDecoder().decode(FamilyActivitySelection.self, from: data) else {
            return FamilyActivitySelection()
        }
        return selection
    }

    private static func save(_ selection: FamilyActivitySelection) {
        guard let data = try? JSONEncoder().encode(selection) else { return }
        Shared.defaults.set(data, forKey: Shared.Key.allowedSelection)
    }
}
