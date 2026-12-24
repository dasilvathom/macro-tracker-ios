import SwiftUI

/// Bilan du jour : ce qui est mangé face à ce qui est dépensé (de base, pas, séance).
struct BalanceCard: View {
    let pastRead: Bool
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var steps: StepsService
    @EnvironmentObject private var hevy: HevyService
    @State private var form: Form?

    private enum Form: Identifiable {
        case activating, completing
        var id: Self { self }
    }

    private var journal: Journal { store.journal }
    private var settings: AppSettings { journal.settings }
    private var eaten: Double { journal.totals.kcal }

    private var hasBody: Bool { StepCalories(steps: 0, weightKg: settings.weightKg, heightCm: settings.heightCm) != nil }

    private var basal: Double? {
        DailyEnergy.basal(weightKg: settings.weightKg, heightCm: settings.heightCm, birthYear: settings.birthYear, sex: settings.sex, today: journal.date)
    }

    /// Activité déjà faite aujourd'hui. nil tant que les pas du jour ne sont pas connus.
    private var today: DayExpense? {
        guard settings.stepsEnabled, case .ready(let n, _) = steps.state else { return nil }
        return DayExpense(walkSteps: n - steps.sessionSteps, sessions: hevy.past(before: journal.date) == nil ? nil : hevy.today,
                          weightKg: settings.weightKg, heightCm: settings.heightCm)
    }

    /// Les séances Hevy arrivent : afficher une dépense sans elles la ferait sauter juste après.
    private var waitingForHevy: Bool { hevy.connected && hevy.loading && hevy.past(before: journal.date) == nil }

    private var spent: Double? {
        guard !waitingForHevy, let basal, let today else { return nil }
        return DailyEnergy.day(basal: basal, today)
    }

    /// Dépense d'une journée habituelle, d'après l'activité des 30 derniers jours.
    private var usual: DailyEnergy? {
        guard let a = Activity(before: journal.date, walk: steps.pastWalk, sessions: hevy.past(before: journal.date, days: Activity.days),
                               weightKg: settings.weightKg, heightCm: settings.heightCm) else { return nil }
        return DailyEnergy(weightKg: settings.weightKg, heightCm: settings.heightCm, birthYear: settings.birthYear,
                           sex: settings.sex, today: journal.date, activity: a)
    }

    var body: some View {
        Card {
            HStack {
                CardTitle("Bilan du jour")
                Spacer(minLength: 8)
                if let spent, !journal.foods.isEmpty {
                    let gap = DailyEnergy.balance(eaten: eaten, spent: spent)
                    StatePill(text: "\(gap > 0 ? "Surplus" : "Déficit") \(abs(gap).shown)", good: settings.phase.isGood(Double(gap)))
                }
            }
            if let spent {
                bars(spent)
                if journal.foods.isEmpty { Note("Ajoute un aliment pour voir ton déficit ou ton surplus.") }
            }
            // Sans aucune ligne à montrer, le bloc vide laisserait un trou
            if settings.stepsEnabled || hevy.connected {
                VStack(spacing: 7) {
                    if let spent, let today {
                        // Le reste après les pas et la séance, pour que les trois lignes fassent bien le total affiché
                        row(Theme.base, "De base", "", spent.rounded() - (today.walk ?? 0).rounded() - (today.sport ?? 0).rounded())
                    }
                    walkRow
                    sessionRow
                }
            }
            missing
            if let usual, !waitingForHevy, pastRead {
                Note("Journée habituelle : \(usual.total.whole) kcal")
            }
        }
        .sheet(item: $form) { BodyForm(enablesSteps: $0 == .activating) }
    }

    // MARK: Barres

    private func bars(_ spent: Double) -> some View {
        let top = max(eaten, spent, 1)
        return VStack(alignment: .leading, spacing: 10) {
            total("Mangé", eaten.whole)
            GeometryReader { g in
                HStack(spacing: 3) {
                    RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.fill(.kcal))
                        .frame(width: g.size.width * eaten / top)
                    // Ce qui manque pour égaler la dépense
                    if eaten > 0, spent > eaten {
                        let good = settings.phase.isGood(-1)
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(good ? Theme.goodBackground : Theme.badBackground)
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(good ? Theme.good : Theme.bad, style: StrokeStyle(lineWidth: 2, dash: [5, 4])))
                    }
                }
            }
            .frame(height: 30).padding(.top, -5)
            total("Dépensé", spent.whole)
            GeometryReader { g in
                let walk = today?.walk ?? 0, sport = today?.sport ?? 0
                PartsBar(parts: [(spent - walk - sport, Theme.base), (walk, Theme.walk), (sport, Theme.gym)], height: 30, radius: 9)
                    .frame(width: g.size.width * spent / top)
            }
            .frame(height: 30).padding(.top, -5)
        }
        .animation(.easeOut(duration: 0.4), value: eaten)
    }

    private func total(_ name: String, _ kcal: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(name).font(.callout.weight(.semibold))
            Spacer()
            Text(kcal).font(.figure(.title2))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) : \(kcal) kcal")
    }

    // MARK: Lignes

    private func row(_ color: Color, _ name: String, _ detail: String, _ kcal: Double?) -> some View {
        HStack(spacing: 9) {
            RoundedRectangle(cornerRadius: 4).fill(color).frame(width: 12, height: 12).accessibilityHidden(true)
            Text(name).font(.callout.weight(.semibold))
            Text(detail).font(.subheadline).foregroundStyle(Theme.secondary)
            Spacer(minLength: 4)
            if let kcal { Text(kcal.whole).font(.figure(.title3)).accessibilityLabel("\(kcal.whole) kcal") }
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var walkRow: some View {
        if settings.stepsEnabled {
            switch steps.state {
            case .idle, .loading:
                ProgressView().frame(maxWidth: .infinity)
            case .unavailable(let message):
                VStack(alignment: .leading, spacing: 4) {
                    Note(message)
                    retry
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .ready(let n, _):
                row(Theme.walk, "Pas", n.shown, StepCalories(steps: n - steps.sessionSteps, weightKg: settings.weightKg, heightCm: settings.heightCm)?.kcal)
            }
        }
    }

    @ViewBuilder private var sessionRow: some View {
        if hevy.connected {
            if !hevy.today.isEmpty {
                let minutes = hevy.today.reduce(0) { $0 + $1.minutes }
                let kcal = hevy.today.compactMap { $0.kcal(weightKg: settings.weightKg) }
                row(Theme.gym, hevy.today.count > 1 ? "\(hevy.today.count) séances Hevy" : "Séance Hevy", "\(minutes) min",
                    kcal.isEmpty ? nil : kcal.reduce(0, +))
            }
            if let error = hevy.error {
                VStack(alignment: .leading, spacing: 4) {
                    Note(error)
                    retry
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else if hevy.today.isEmpty {
                if hevy.loading {
                    ProgressView().frame(maxWidth: .infinity)
                } else {
                    row(Theme.gym, "Séance Hevy", "pas de séance", nil)
                }
            }
        }
    }

    private var retry: some View {
        Button("Réessayer") { Task { await store.refresh(steps, hevy) } }.font(.callout.weight(.bold)).frame(minHeight: 44)
    }

    /// Ce qu'il manque pour connaître la dépense du jour.
    @ViewBuilder private var missing: some View {
        if !settings.stepsEnabled {
            Note("Compte tes pas pour connaître ta dépense du jour et ton déficit.")
            Button("Activer les pas") { Task { if await !store.activate(steps, hevy) { form = .activating } } }.buttonStyle(.wide)
        } else if basal == nil {
            Note(hasBody ? "Il manque ton sexe ou ton année de naissance pour calculer ta dépense." : "Il manque ton poids ou ta taille pour calculer ta dépense.")
            Button("Compléter mes mesures") { form = .completing }.buttonStyle(.wide)
        } else if pastRead, !waitingForHevy {
            if usual == nil {
                Note("Aucun pas trouvé sur les \(Activity.days) derniers jours : la dépense d'une journée habituelle est inconnue.")
            } else if hevy.past(before: journal.date) == nil {
                Note("Séances non comptées : Hevy n'est pas connecté ou ne répond pas.")
            }
        }
    }
}
