import SwiftUI

/// A slider for a length of time, in 15-minute steps within Lock's limits.
struct MinutesSlider: View {
    @Binding var minutes: Int

    var body: some View {
        Slider(
            value: Binding(
                get: { Double(Lock.clampMinutes(minutes)) },
                set: { minutes = Lock.clampMinutes(Int(($0 / 15).rounded()) * 15) }
            ),
            in: Double(Lock.minimumMinutes)...Double(Lock.maximumMinutes),
            step: 15
        ) {
            Text("Length")
        } minimumValueLabel: {
            Text(Lock.minimumMinutes.minutesText)
        } maximumValueLabel: {
            Text(Lock.maximumMinutes.minutesText)
        }
    }
}

/// Shown at the top of a list while a lock runs; editing waits until it ends.
struct LockedNotice: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let endsAt = model.lockEndsAt {
            Section {
                Label(
                    "Locked until \(endsAt.formatted(date: .omitted, time: .shortened)). You can change this once the lock ends.",
                    systemImage: "lock.fill"
                )
            }
        }
    }
}

extension Int {
    /// A number of minutes as short text, such as "2h 30m".
    var minutesText: String {
        Duration.seconds(self * 60).formatted(.units(allowed: [.hours, .minutes], width: .narrow))
    }
}
