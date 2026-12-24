import SwiftUI

/// Les trois écrans, la barre du bas et le bouton + qui ouvre « Ajouter ».
struct RootView: View {
    enum Tab: CaseIterable {
        case today, week, settings
        var label: String {
            switch self {
            case .today: return "Aujourd'hui"
            case .week: return "7 jours"
            case .settings: return "Réglages"
            }
        }
        var symbol: String {
            switch self {
            case .today: return "calendar"
            case .week: return "chart.bar.fill"
            case .settings: return "gearshape"
            }
        }
    }

    @EnvironmentObject private var store: Store
    @EnvironmentObject private var steps: StepsService
    @EnvironmentObject private var hevy: HevyService
    @StateObject private var draft = FoodDraft()
    @State private var tab = Tab.today
    @State private var settingsPath: [SettingsPage] = []
    @State private var adding = false
    @State private var typing = false
    /// Pas des jours passés lus au moins une fois : ils servent à l'accueil et à « 7 jours ».
    @State private var pastRead = false

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch tab {
                case .today: HomeView(pastRead: pastRead)
                case .week: AveragesView(pastRead: pastRead)
                case .settings: SettingsView(path: $settingsPath)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // Cachée pendant la saisie et dans les pages des Réglages, pour leur laisser la place
            if !typing && settingsPath.isEmpty { bar }
        }
        .background(Theme.background.ignoresSafeArea())
        .sheet(isPresented: $adding, onDismiss: { draft.clearLabel() }) { AddFoodView(draft: draft) }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in typing = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in typing = false }
        .task(id: PastSteps(store.journal, hevy)) {
            await PastSteps(store.journal, hevy).read(steps)
            if !Task.isCancelled { pastRead = true }
        }
    }

    private var bar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 2) {
                ForEach(Tab.allCases, id: \.self) { t in
                    let on = t == tab
                    Button { tab = t } label: {
                        VStack(spacing: 3) {
                            Image(systemName: t.symbol).font(.system(size: 19, weight: .semibold)).frame(height: 23)
                            Text(t.label).font(.system(size: 13, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .foregroundStyle(on ? Theme.ink : Theme.secondary)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(on ? Theme.soft : .clear, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(t.label)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(5)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            Button { adding = true } label: {
                Image(systemName: "plus").font(.system(size: 27, weight: .bold)).foregroundStyle(Theme.onAdd)
                    .frame(width: 66, height: 66)
                    .background(Theme.add, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Ajouter un aliment")
        }
        .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 4)
    }
}

/// Ce qui oblige à relire les pas des jours passés. L'accueil et « 7 jours » lisent la même période.
struct PastSteps: Equatable {
    let days: [String]
    let sessions: [GymSession]
    let enabled: Bool

    @MainActor init(_ journal: Journal, _ hevy: HevyService) {
        days = DateKey.before(journal.date, count: Activity.days)
        sessions = hevy.past(before: journal.date, days: Activity.days) ?? []
        enabled = journal.settings.stepsEnabled
    }

    @MainActor func read(_ steps: StepsService) async {
        if enabled { await steps.readPast(days: days, sessions: sessions) }
    }
}
