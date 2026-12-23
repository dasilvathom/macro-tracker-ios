import SwiftUI

@main
struct MacroTrackerApp: App {
    @StateObject private var store = Store()
    @StateObject private var steps = StepsService()
    @StateObject private var hevy = HevyService()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(store)
                .environmentObject(steps)
                .environmentObject(hevy)
                .environment(\.locale, Locale(identifier: "fr_FR"))
                .tint(Theme.blue)
        }
        .onChange(of: phase) { newPhase in
            guard newPhase == .active else { return }
            store.refreshDay()
            Task { await store.refresh(steps, hevy) }
        }
    }
}
