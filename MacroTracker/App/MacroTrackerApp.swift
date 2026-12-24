import SwiftUI

@main
struct MacroTrackerApp: App {
    @StateObject private var store = Store()
    @StateObject private var steps = StepsService()
    @StateObject private var hevy = HevyService()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(steps)
                .environmentObject(hevy)
                .environment(\.locale, Locale(identifier: "fr_FR"))
                .tint(Theme.ink)
                .foregroundStyle(Theme.ink)
                .task(id: phase) {
                    while phase == .active {
                        try? await Task.sleep(nanoseconds: 60_000_000_000)
                        if Task.isCancelled { return }
                        await store.refreshLive(steps, hevy)
                    }
                }
        }
        .onChange(of: phase) { newPhase in
            guard newPhase == .active else { return }
            store.refreshDay()
            Task { await store.refresh(steps, hevy) }
        }
    }
}
