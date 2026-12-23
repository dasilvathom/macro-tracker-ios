import SwiftUI

/// Dépense d'aujourd'hui, qui monte avec les pas et la séance, et dépense d'une journée habituelle (TDEE),
/// d'après l'activité des 30 derniers jours. Simples repères.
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
            SectionTitle("Dépense totale (TDEE)")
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
            if let t = today {
                line("Aujourd'hui", e.today(t), color: Theme.amber)
                note(todayDetail(t, e))
                Divider()
                balance(e, t)
            } else {
                note("Aujourd'hui : pas du jour pas encore connus.")
            }
            Divider()
            line("Journée habituelle", e.total)
            note("Moyenne d'après tes \(Activity.days) derniers jours, sans aujourd'hui.")
            note(detail(a, e))
            if a.stepDays < Activity.days { note("Pas connus sur \(a.stepDays) jour\(a.stepDays > 1 ? "s" : "") seulement.") }
            if hevy.past(before: journal.date) == nil { note("Séances non comptées : Hevy n'est pas connecté ou ne répond pas.") }
        } else {
            note("Aucun pas trouvé sur les \(Activity.days) derniers jours : ton niveau d'activité est inconnu.")
        }
    }

    /// Activité déjà faite aujourd'hui. nil tant que les pas du jour ne sont pas connus.
    private var today: DayExpense? {
        guard case .ready(let n, _) = steps.state else { return nil }
        return DayExpense(walkSteps: n - steps.sessionSteps, sessions: hevy.past(before: journal.date) == nil ? nil : hevy.today,
                          weightKg: settings.weightKg, heightCm: settings.heightCm)
    }

    /// Déficit ou surplus à cette heure : les aliments notés face à la dépense du jour.
    @ViewBuilder private func balance(_ e: DailyEnergy, _ t: DayExpense) -> some View {
        if journal.foods.isEmpty {
            note("Déficit ou surplus : ajoute un aliment pour le voir.")
        } else {
            let eaten = journal.totals.kcal, gap = e.balance(eaten: eaten, t)
            line(gap > 0 ? "Surplus du jour" : "Déficit du jour", Double(abs(gap)), color: Theme.blue)
            note("\(whole(eaten)) mangées - \(whole(e.today(t))) dépensées, avec les aliments notés jusqu'ici.")
        }
    }

    private func todayDetail(_ t: DayExpense, _ e: DailyEnergy) -> String {
        var parts = ["Base jusqu'à minuit \(whole(e.base))", "pas \(whole(t.walk ?? 0))"]
        if let sport = t.sport { parts.append("séance \(whole(sport))") }
        return parts.joined(separator: " + ")
    }

    private func line(_ name: String, _ kcal: Double, color: Color = .primary) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(name).font(.subheadline)
            Spacer()
            Text("≈ \(whole(kcal)) kcal").font(.title2.weight(.semibold)).foregroundStyle(color)
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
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
