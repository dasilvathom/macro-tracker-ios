import SwiftUI

@main
struct MacroTrackerApp: App {
    @StateObject private var store = Store()
    @StateObject private var steps = StepsService()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(store)
                .environmentObject(steps)
                .environment(\.locale, Locale(identifier: "fr_FR"))
                .tint(Theme.blue)
        }
        .onChange(of: phase) { newPhase in
            guard newPhase == .active else { return }
            store.refreshDay()
            if store.journal.settings.stepsEnabled { Task { await store.refresh(steps) } }
        }
    }
}
