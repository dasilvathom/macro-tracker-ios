import SwiftUI

/// Les 7 derniers jours, réduits à trois valeurs : calories mangées, protéines et dépenses (pas et sport).
struct AveragesView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var steps: StepsService
    @EnvironmentObject private var hevy: HevyService
    @Environment(\.dismiss) private var dismiss

    private var journal: Journal { store.journal }

    /// Ce qui oblige à relire les pas des jours passés.
    private struct Request: Equatable {
        let days: [String]
        let sessions: [GymSession]
        let enabled: Bool
    }

    private var request: Request {
        Request(days: journal.pastDays, sessions: hevy.past(before: journal.date) ?? [], enabled: journal.settings.stepsEnabled)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if journal.pastDays.isEmpty {
                        Text("Pas encore de jour passé. Les moyennes apparaîtront dès demain, à partir des 7 derniers jours.")
                            .foregroundStyle(.secondary).padding(.top, 40)
                    } else {
                        SectionTitle("Moyenne par jour")
                        average
                        notes
                        SectionTitle("Jour par jour")
                        Text("Désactive un jour mal rempli pour le retirer de la moyenne.").font(.footnote).foregroundStyle(.secondary)
                        ForEach(journal.pastDays, id: \.self, content: dayCard)
                    }
                }
                .padding(16)
            }
            .background(Theme.background)
            .navigationTitle("Moyennes sur 7 jours")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fermer") { dismiss() } } }
        }
        .task(id: request) {
            let r = request
            if r.enabled { await steps.readPast(days: r.days, sessions: r.sessions) }
        }
    }

    // MARK: Moyenne

    @ViewBuilder private var average: some View {
        if let a = journal.average {
            let expenses = journal.pastDays.filter { journal.history[$0]?.excluded == false }.compactMap { expense($0)?.total }
            Card {
                values(kcal: a.eaten.kcal, prot: a.eaten.prot,
                       spent: expenses.isEmpty ? nil : expenses.reduce(0, +) / Double(expenses.count),
                       font: .title2.weight(.semibold))
            }
            Text("Calculée sur \(a.days) jour\(a.days > 1 ? "s" : ""), sans aujourd'hui.").font(.footnote).foregroundStyle(.secondary)
        } else {
            Text("Tous les jours sont exclus. Active au moins un jour ci-dessous pour voir la moyenne.").foregroundStyle(.secondary)
        }
    }

    /// Ce qui manque pour que les dépenses soient complètes.
    @ViewBuilder private var notes: some View {
        let s = journal.settings
        if !s.stepsEnabled {
            Text("Les pas ne sont pas comptés dans les dépenses : active-les sur l'écran d'accueil.").font(.footnote).foregroundStyle(.secondary)
        } else if StepCalories(steps: 0, weightKg: s.weightKg, heightCm: s.heightCm) == nil {
            Text("Indique ton poids et ta taille dans la carte « Pas du jour » pour estimer les dépenses.").font(.footnote).foregroundStyle(.secondary)
        }
        if let error = hevy.error {
            Text(error).font(.footnote).foregroundStyle(.secondary)
            Button("Réessayer") { Task { await store.refresh(steps, hevy) } }
        }
    }

    // MARK: Un jour

    @ViewBuilder private func dayCard(_ key: String) -> some View {
        if let r = journal.history[key] {
            let e = expense(key)
            Card {
                Toggle(isOn: Binding(get: { !r.excluded }, set: { on in store.update { $0.setExcluded(!on, key) } })) {
                    Text(dayName(key)).font(.subheadline.weight(.semibold))
                }
                VStack(alignment: .leading, spacing: 6) {
                    values(kcal: r.totals.kcal, prot: r.totals.prot, spent: e?.total, font: .headline)
                    if let e { Text(detail(e)).font(.caption).foregroundStyle(.secondary) }
                }
                .opacity(r.excluded ? 0.4 : 1)
            }
        }
    }

    private func expense(_ key: String) -> DayExpense? {
        let s = journal.settings
        return DayExpense(
            walkSteps: s.stepsEnabled ? steps.pastWalk[key] : nil,
            sessions: hevy.past(before: journal.date)?.filter { DateKey.from($0.start) == key },
            weightKg: s.weightKg,
            heightCm: s.heightCm
        )
    }

    private func detail(_ e: DayExpense) -> String {
        var parts: [String] = []
        if let w = e.walk { parts.append("pas \(Format.value(w, digits: 0)) kcal") }
        if let s = e.sport { parts.append(s > 0 ? "sport \(Format.value(s, digits: 0)) kcal" : "pas de séance") }
        return "Dépenses : " + parts.joined(separator: " · ")
    }

    private func values(kcal: Double, prot: Double, spent: Double?, font: Font) -> some View {
        HStack(alignment: .top, spacing: 8) {
            column("Calories", "\(Format.value(kcal, digits: 0)) kcal", font)
            column("Protéines", "\(Format.value(prot, digits: 0)) g", font)
            column("Dépenses", spent.map { "≈ \(Format.value($0, digits: 0)) kcal" } ?? "–", font, color: Theme.amber)
        }
    }

    private func column(_ name: String, _ value: String, _ font: Font, color: Color = .primary) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(.caption).foregroundStyle(.secondary)
            Text(value).font(font).foregroundStyle(color)
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func dayName(_ key: String) -> String {
        (DateKey.date(key) ?? Date()).formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "fr_FR"))).capitalizedFirst
    }
}
