import SwiftUI

/// Dépense d'une journée habituelle (TDEE), d'après l'activité des 30 derniers jours. Simple repère.
struct EnergyCard: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var steps: StepsService
    @EnvironmentObject private var hevy: HevyService
    @State private var editing = false
    @State private var stepsRead = false

    private var journal: Journal { store.journal }
    private var settings: AppSettings { journal.settings }

    private var activity: Activity? {
        Activity(before: journal.date, walk: steps.pastWalk, sessions: hevy.past(before: journal.date, days: Activity.days),
                 weightKg: settings.weightKg, heightCm: settings.heightCm)
    }

    private var hasProfile: Bool {
        settings.sex != nil && settings.birthYear != nil
            && StepCalories(steps: 0, weightKg: settings.weightKg, heightCm: settings.heightCm) != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("Dépense de base (TDEE)")
            Card { content }
        }
        .sheet(isPresented: $editing) { BodyForm(enablesSteps: false) }
        .task(id: PastSteps(journal, hevy)) {
            await PastSteps(journal, hevy).read(steps)
            if !Task.isCancelled { stepsRead = true }
        }
    }

    @ViewBuilder private var content: some View {
        if !settings.stepsEnabled {
            note("Active les pas ci-dessus : ils servent à connaître ton niveau d'activité.")
        } else if !hasProfile {
            note("Il manque ton sexe ou ton année de naissance pour la calculer.")
            Button("Compléter mes mesures") { editing = true }
        } else if !stepsRead || (hevy.connected && hevy.loading && hevy.past(before: journal.date) == nil) {
            ProgressView()
        } else if let a = activity,
                  let e = DailyEnergy(weightKg: settings.weightKg, heightCm: settings.heightCm, birthYear: settings.birthYear,
                                      sex: settings.sex, today: journal.date, activity: a) {
            HStack(alignment: .firstTextBaseline) {
                Text("≈ \(whole(e.total)) kcal").font(.title2.weight(.semibold))
                Spacer()
                Text("par jour").font(.footnote).foregroundStyle(.secondary)
            }
            note("Journée habituelle, d'après tes \(Activity.days) derniers jours. Les pas et la séance du jour ne s'y ajoutent pas.")
            note(detail(a, e))
            if a.stepDays < Activity.days { note("Pas connus sur \(a.stepDays) jour\(a.stepDays > 1 ? "s" : "") seulement.") }
            if hevy.past(before: journal.date) == nil { note("Séances non comptées : Hevy n'est pas connecté ou ne répond pas.") }
        } else {
            note("Aucun pas trouvé sur les \(Activity.days) derniers jours : ton niveau d'activité est inconnu.")
        }
    }

    private func detail(_ a: Activity, _ e: DailyEnergy) -> String {
        var parts = ["\(whole(a.steps)) pas par jour"]
        if hevy.past(before: journal.date) != nil { parts.append("\(Format.value(a.sessionsPerWeek)) séances par semaine") }
        return parts.joined(separator: " · ") + "\nAu repos \(whole(e.basal)) kcal × activité \(Format.value(e.level, digits: 2))"
    }

    private func whole(_ v: Double) -> String { Int(v.rounded()).formatted(.number.locale(Locale(identifier: "fr_FR"))) }
    private func note(_ text: String) -> some View { Text(text).font(.caption).foregroundStyle(.secondary) }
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
