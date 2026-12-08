import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        @Bindable var offline = model.offline
        Form {
            Section {
                Toggle("Block installing apps", isOn: $model.blockAppInstalls)
                    .disabled(model.isLocked)
            } header: {
                Text("While locked")
            } footer: {
                Text("Stops new apps from being installed until the lock ends. A change here applies from the next lock.")
            }

            Section {
                if let endsAt = offline.endsAt {
                    OfflineCountdown(endsAt: endsAt)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(offline.minutes.minutesText)
                            .font(.title.weight(.semibold))
                            .monospacedDigit()
                        MinutesSlider(minutes: $offline.minutes)
                    }
                    .padding(.vertical, 4)

                    HoldToConfirmButton(title: "Hold to go offline", systemImage: "wifi.slash", size: 180) {
                        Task { await offline.start() }
                    }
                    .disabled(offline.isStarting)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                }
            } header: {
                Text("Offline mode")
            } footer: {
                Text("""
                Cuts off the internet on Wi-Fi and cellular for the time you choose. \
                iPadOS doesn't let apps turn Wi-Fi off, so Slab sends all traffic into an \
                on-device VPN that discards it. The first time, iPadOS asks you to allow \
                the VPN configuration. Turning that VPN off in Settings ends offline mode early.
                """)
            }

            Section("Screen Time") {
                LabeledContent("Access", value: model.isAuthorized ? "Allowed" : "Not allowed")
                if !model.isAuthorized {
                    Button("Allow Screen Time Access") {
                        Task { await model.requestAuthorization() }
                    }
                }
            }
        }
        .navigationTitle("Settings")
        .alert("Offline mode", isPresented: offlineErrorIsPresented) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.offline.errorMessage ?? "")
        }
    }

    private var offlineErrorIsPresented: Binding<Bool> {
        Binding(
            get: { model.offline.errorMessage != nil },
            set: { if !$0 { model.offline.errorMessage = nil } }
        )
    }
}

private struct OfflineCountdown: View {
    let endsAt: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Offline", systemImage: "wifi.slash")
                .font(.headline)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let seconds = max(0, Int(endsAt.timeIntervalSince(context.date).rounded(.up)))
                Text(Duration.seconds(seconds).formatted(.time(pattern: .hourMinuteSecond)))
                    .font(.system(size: 44, weight: .light, design: .rounded))
                    .monospacedDigit()
            }
            Text("Back online at \(endsAt.formatted(date: .omitted, time: .shortened))")
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 8)
    }
}
