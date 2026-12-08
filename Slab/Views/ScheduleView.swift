import SwiftUI

/// Chooses how long a lock lasts.
struct ScheduleView: View {
    @Environment(AppModel.self) private var model

    private let presets = [30, 60, 120, 240, 480]

    var body: some View {
        @Bindable var model = model
        Form {
            LockedNotice()

            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.lockMinutes.minutesText)
                        .font(.system(size: 56, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    TimelineView(.everyMinute) { context in
                        Text("Locking now would end at \(endTime(from: context.date)).")
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 8)

                MinutesSlider(minutes: $model.lockMinutes)
                    .disabled(model.isLocked)
            } header: {
                Text("Lock length")
            } footer: {
                Text("From 15 minutes up to 8 hours. iPadOS needs at least 15 minutes to schedule the automatic unlock.")
            }

            Section("Presets") {
                HStack(spacing: 12) {
                    ForEach(presets, id: \.self) { minutes in
                        Button(minutes.minutesText) { model.lockMinutes = minutes }
                            .buttonStyle(.bordered)
                            .tint(minutes == model.lockMinutes ? Color.accentColor : Color.secondary)
                    }
                }
                .disabled(model.isLocked)
            }
        }
        .navigationTitle("Schedule")
    }

    private func endTime(from now: Date) -> String {
        let minutes = Lock.clampMinutes(model.lockMinutes)
        return now.addingTimeInterval(TimeInterval(minutes * 60))
            .formatted(date: .omitted, time: .shortened)
    }
}
