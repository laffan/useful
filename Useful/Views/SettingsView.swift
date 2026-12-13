import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Form {
            LockedNotice()

            Section {
                Toggle("Block installing apps", isOn: $model.blockAppInstalls)
                Toggle("Turn off the internet", isOn: $model.lockGoesOffline)
            } header: {
                Text("While locked")
            } footer: {
                Text("""
                Both start and end with the lock, and changes apply from the next lock. \
                Turning off the internet blocks it on Wi-Fi and cellular, so allowed apps work offline only. \
                iPadOS doesn't let apps turn Wi-Fi off, so useful sends all traffic into an on-device VPN \
                that discards it. The first lock asks you to allow the VPN configuration. Turning that VPN \
                off in Settings brings the internet back early.
                """)
            }
            .disabled(model.isLocked)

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
    }
}
