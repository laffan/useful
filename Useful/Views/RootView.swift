import SwiftUI

enum Pane: Hashable, CaseIterable, Identifiable {
    case lock, schedule, apps, settings

    var id: Self { self }

    var title: String {
        switch self {
        case .lock: "Lock"
        case .schedule: "Schedule"
        case .apps: "Allowed Apps"
        case .settings: "Settings"
        }
    }

    var systemImage: String {
        switch self {
        case .lock: "lock"
        case .schedule: "clock"
        case .apps: "checkmark.app"
        case .settings: "gearshape"
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var pane: Pane? = .lock

    var body: some View {
        NavigationSplitView {
            List(selection: $pane) {
                ForEach(Pane.allCases) { pane in
                    NavigationLink(value: pane) {
                        HStack {
                            Label(pane.title, systemImage: pane.systemImage)
                            Spacer()
                            Text(detail(for: pane))
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                }
            }
            .navigationTitle("useful")
        } detail: {
            NavigationStack {
                switch pane ?? .lock {
                case .lock: LockView()
                case .schedule: ScheduleView()
                case .apps: AllowedAppsView()
                case .settings: SettingsView()
                }
            }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { model.refresh() }
        }
        // Update the screen when a lock, and the internet cut-off that goes
        // with it, run out while the app is open.
        .task(id: model.lockEndsAt) {
            guard await waitUntil(model.lockEndsAt) else { return }
            model.refresh()
        }
        .task(id: model.offline.endsAt) {
            guard await waitUntil(model.offline.endsAt) else { return }
            await model.offline.refresh()
        }
        .alert("Something went wrong", isPresented: errorIsPresented) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }

    private func detail(for pane: Pane) -> String {
        switch pane {
        case .lock: model.isLocked ? "On" : ""
        case .schedule: model.lockMinutes.minutesText
        case .apps: "\(model.allowedAppCount)"
        case .settings: ""
        }
    }

    private var errorIsPresented: Binding<Bool> {
        Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )
    }

    /// Waits until just after `date`. Returns false if there is no date or
    /// the wait was cancelled.
    private func waitUntil(_ date: Date?) async -> Bool {
        guard let date else { return false }
        let seconds = date.timeIntervalSinceNow + 1
        if seconds > 0 {
            try? await Task.sleep(for: .seconds(seconds))
        }
        return !Task.isCancelled
    }
}
