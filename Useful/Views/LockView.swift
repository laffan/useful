import SwiftUI

/// The main page: hold the button for five seconds to lock, then a countdown.
struct LockView: View {
    @Environment(AppModel.self) private var model
    @State private var isEmergencyUnlockPresented = false

    var body: some View {
        Group {
            if let endsAt = model.lockEndsAt {
                LockedCountdown(
                    endsAt: endsAt,
                    allowedAppCount: model.allowedAppCount,
                    internetOff: model.offline.isActive
                ) {
                    isEmergencyUnlockPresented = true
                }
            } else if !model.isAuthorized {
                authorizationPrompt
            } else {
                ready
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
        .navigationTitle("Lock")
        .sheet(isPresented: $isEmergencyUnlockPresented) {
            EmergencyUnlockView()
        }
    }

    private var ready: some View {
        VStack(spacing: 40) {
            if model.isStartingLock {
                ProgressView("Locking…")
                    .controlSize(.large)
                    .frame(width: 280, height: 280)
            } else {
                HoldToConfirmButton(title: "Hold to lock", systemImage: "lock.fill", size: 280) {
                    Task { await model.lock() }
                }
            }
            TimelineView(.everyMinute) { context in
                Text(summary(now: context.date))
                    .font(.title3)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var authorizationPrompt: some View {
        ContentUnavailableView {
            Label("Screen Time access needed", systemImage: "hourglass")
        } description: {
            Text("useful uses Screen Time to block apps on this iPad. iPadOS asks you to confirm with your passcode.")
        } actions: {
            Button("Allow Screen Time Access") {
                Task { await model.requestAuthorization() }
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private func summary(now: Date) -> String {
        let minutes = Lock.clampMinutes(model.lockMinutes)
        let end = now.addingTimeInterval(TimeInterval(minutes * 60))
        let apps: String
        switch model.allowedAppCount {
        case 0: apps = "Blocks all apps"
        case 1: apps = "Blocks all apps except 1 allowed app"
        case let count: apps = "Blocks all apps except \(count) allowed apps"
        }
        let internet = model.lockGoesOffline ? " and turns off the internet" : ""
        return "\(apps)\(internet) for \(minutes.minutesText), until \(end.formatted(date: .omitted, time: .shortened))."
    }
}

private struct LockedCountdown: View {
    let endsAt: Date
    let allowedAppCount: Int
    let internetOff: Bool
    let onEmergencyUnlock: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "lock.fill")
                .font(.system(size: 64, weight: .semibold))
                .foregroundStyle(Color.accentColor)
            Text("Locked")
                .font(.largeTitle.bold())
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(remaining(at: context.date))
                    .font(.system(size: 80, weight: .light, design: .rounded))
                    .monospacedDigit()
            }
            Text("Unlocks at \(endsAt.formatted(date: .omitted, time: .shortened))")
                .font(.title3)
                .foregroundStyle(.secondary)
            Text(details)
                .foregroundStyle(.secondary)

            Button("Emergency Unlock…", action: onEmergencyUnlock)
                .buttonStyle(.bordered)
                .tint(Color.secondary)
                .padding(.top, 32)
        }
    }

    private var details: String {
        let apps = allowedAppCount == 1 ? "1 app allowed" : "\(allowedAppCount) apps allowed"
        return internetOff ? "\(apps) · Internet off" : apps
    }

    private func remaining(at now: Date) -> String {
        let seconds = max(0, Int(endsAt.timeIntervalSince(now).rounded(.up)))
        return Duration.seconds(seconds).formatted(.time(pattern: .hourMinuteSecond))
    }
}
