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
                Text("Every other app is blocked. Slab itself stays open, and iPadOS doesn't let apps block Settings.")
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
}
