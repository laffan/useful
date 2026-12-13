import DeviceActivity
import Foundation

/// Runs in the background when a lock's scheduled interval ends, even if the
/// app is not running, and lifts the restrictions.
final class LockMonitor: DeviceActivityMonitor {
    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        guard activity == .lock else { return }

        // Stopping or replacing a schedule can also deliver intervalDidEnd.
        // If a lock is still meant to run for a while, this callback is stale.
        if let endsAt = Lock.endsAt, endsAt.timeIntervalSinceNow > Lock.endTolerance {
            return
        }
        Lock.liftRestrictions()
    }
}
