import FamilyControls
import SwiftUI

/// Chooses the apps that stay usable during a lock.
struct AllowedAppsView: View {
    @Environment(AppModel.self) private var model
    @State private var isPickerPresented = false

    var body: some View {
        @Bindable var model = model
        List {
            LockedNotice()

            Section {
                if model.allowedSelection.applicationTokens.isEmpty {
                    Text("No apps allowed. A lock blocks every app.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(Array(model.allowedSelection.applicationTokens), id: \.self) { token in
                        Label(token)
                    }
                }
            } header: {
                Text("Allowed during a lock")
            } footer: {
                Text(footer)
            }

            if !model.allowedSelection.categoryTokens.isEmpty {
                Section {
                    Label(
                        "Whole categories can't be allowed. Open a category in the picker and choose its apps one by one.",
                        systemImage: "exclamationmark.triangle"
                    )
                }
            }
        }
        .navigationTitle("Allowed Apps")
        .toolbar {
            Button("Choose Apps") { isPickerPresented = true }
                .disabled(model.isLocked || !model.isAuthorized)
        }
        .familyActivityPicker(isPresented: $isPickerPresented, selection: $model.allowedSelection)
    }

    private var footer: String {
        let blocked = "Every other app is blocked. useful itself stays open, and iPadOS doesn't let apps block Settings."
        guard model.lockGoesOffline else { return blocked }
        return blocked + " Locks also turn off the internet (see Settings), so allowed apps work offline only."
    }
}
