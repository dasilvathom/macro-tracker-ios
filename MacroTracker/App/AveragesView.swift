import SwiftUI

/// Les 7 derniers jours, réduits à quatre valeurs : calories mangées, protéines, dépense totale et déficit ou surplus.
struct AveragesView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var steps: StepsService
    @EnvironmentObject private var hevy: HevyService
    @Environment(\.dismiss) private var dismiss

    @State private var stepsRead = false
    @State private var readingWeight = false

    private var journal: Journal { store.journal }

    /// Jours avec des aliments notés ou une dépense connue.
    private var shownDays: [String] {
        journal.lastDays.filter { journal.pastDays.contains($0) || (expense($0)?.total ?? 0) > 0 }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    weight
                    if shownDays.isEmpty {
                        if !stepsRead || hevy.loading {
                            ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
                        } else {
                            Text("Rien à afficher sur les 7 derniers jours : aucun aliment noté, aucun pas et aucune séance.")
                                .foregroundStyle(.secondary).padding(.top, 40)
                            notes
                        }
                    } else {
                        SectionTitle("Moyenne par jour")
                        average
                        notes
                        SectionTitle("Jour par jour")
                        if !journal.pastDays.isEmpty {
                            Text("Désactive un jour mal rempli pour le retirer de la moyenne.").font(.footnote).foregroundStyle(.secondary)
                        }
                        ForEach(shownDays, id: \.self, content: dayCard)
                    }
                }
                .padding(16)
            }
            .background(Theme.background)
            .navigationTitle("Moyennes sur 7 jours")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fermer") { dismiss() } } }
        }
        .task { await steps.readWeighIns() }
        .task(id: PastSteps(journal, hevy)) {
            await PastSteps(journal, hevy).read(steps)
            if !Task.isCancelled { stepsRead = true }
        }
    }

    // MARK: Moyenne

    @ViewBuilder private var average: some View {
        let days = shownDays.filter { journal.history[$0]?.excluded != true }
        if days.isEmpty {
            Text("Tous les jours sont exclus. Active au moins un jour ci-dessous pour voir la moyenne.").foregroundStyle(.secondary)
        } else {
            let a = journal.average
            let expenses = days.compactMap(spent)
            let gaps = days.compactMap(balance)
            Card {
                values(kcal: a?.eaten.kcal, prot: a?.eaten.prot,
                       spent: mean(expenses), gap: mean(gaps.map(Double.init)),
                       font: .title2.weight(.semibold))
            }
        }
    }

    /// Ce qui manque pour que les dépenses soient complètes.
    @ViewBuilder private var notes: some View {
        let s = journal.settings
        if !s.stepsEnabled {
            Text("Les pas ne sont pas comptés dans les dépenses : active-les sur l'écran d'accueil.").font(.footnote).foregroundStyle(.secondary)
        } else if StepCalories(steps: 0, weightKg: s.weightKg, heightCm: s.heightCm) == nil {
            Text("Indique ton poids et ta taille dans la carte « Pas du jour » pour estimer les dépenses.").font(.footnote).foregroundStyle(.secondary)
        } else if s.sex == nil || s.birthYear == nil {
            Text("Complète tes mesures dans la carte « Dépense calorique » pour voir la dépense et le déficit.").font(.footnote).foregroundStyle(.secondary)
        }
        if let error = hevy.error {
            Text(error).font(.footnote).foregroundStyle(.secondary)
            Button("Réessayer") { Task { await store.refresh(steps, hevy) } }
        }
    }

    // MARK: Poids

    /// Pesées de Santé, aujourd'hui compris : moyenne, tendance et kilos pris ou perdus.
    @ViewBuilder private var weight: some View {
        HStack {
            SectionTitle("Poids")
            Spacer()
            Button(action: refreshWeight) {
                Group {
                    if readingWeight { ProgressView() } else { Image(systemName: "arrow.clockwise") }
                }
                .frame(width: 44, height: 32)
            }
            .disabled(readingWeight)
            .accessibilityLabel("Rafraîchir le poids")
        }
        Card {
            if let all = steps.weighIns {
                let week = WeightTrend(all, days: 7, until: journal.date), month = WeightTrend(all, days: 30, until: journal.date)
                HStack(alignment: .top, spacing: 8) {
                    weightColumn("Moyenne 7 jours", week)
                    weightColumn("Moyenne 30 jours", month)
                }
                if month == nil {
                    Text("Aucune pesée trouvée dans Santé sur les 30 derniers jours.").font(.caption).foregroundStyle(.secondary)
                } else if week?.change == nil || month?.change == nil {
                    Text("Tiret : pas assez de pesées pour cette période.").font(.caption).foregroundStyle(.secondary)
                }
                Text(freshness(all)).font(.caption).foregroundStyle(.secondary)
            } else {
                ProgressView()
            }
        }
    }

    private func refreshWeight() {
        readingWeight = true
        Task {
            await store.refreshWeight(steps)
            // La lecture est presque instantanée : sans cette pause, on ne verrait pas que le bouton a répondu
            try? await Task.sleep(nanoseconds: 400_000_000)
            readingWeight = false
        }
    }

    /// Dernière pesée connue et heure de lecture, pour savoir si Santé a bien reçu la pesée du jour.
    private func freshness(_ all: [WeighIn]) -> String {
        let fr = Locale(identifier: "fr_FR")
        var parts: [String] = []
        if let last = all.map(\.date).max() {
            parts.append("Dernière pesée : \(last.formatted(.dateTime.day(.twoDigits).month(.twoDigits).hour().minute().locale(fr)))")
        }
        if let read = steps.weighInsReadAt { parts.append("lu à \(read.formatted(.dateTime.hour().minute().locale(fr)))") }
        return parts.joined(separator: " · ").capitalizedFirst
    }

    private func weightColumn(_ name: String, _ t: WeightTrend?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            column(name, t.map { "\(Format.value($0.average)) kg" } ?? "–", .title2.weight(.semibold))
            if let change = t?.change, let direction = t?.direction {
                Label("\(direction.rawValue) \(change > 0 ? "+" : "")\(Format.value(change)) kg", systemImage: symbol(direction))
                    .font(.subheadline.weight(.medium)).foregroundStyle(Theme.accent)
                    .lineLimit(1).minimumScaleFactor(0.6)
            } else {
                Text("–").font(.subheadline).foregroundStyle(.secondary).accessibilityLabel("Tendance inconnue")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func symbol(_ d: WeightTrend.Direction) -> String {
        switch d {
        case .up: return "arrow.up.right"
        case .stable: return "arrow.right"
        case .down: return "arrow.down.right"
        }
    }

    // MARK: Un jour

    @ViewBuilder private func dayCard(_ key: String) -> some View {
        let r = journal.history[key]
        let e = expense(key)
        let name = Text(dayName(key)).font(.subheadline.weight(.semibold))
        Card {
            if let r {
                Toggle(isOn: Binding(get: { !r.excluded }, set: { on in store.update { $0.setExcluded(!on, key) } })) { name }
            } else {
                name
            }
            VStack(alignment: .leading, spacing: 6) {
                values(kcal: r?.totals.kcal, prot: r?.totals.prot, spent: spent(key), gap: balance(key).map(Double.init), font: .headline)
                if let e { Text(detail(e)).font(.caption).foregroundStyle(.secondary) }
                if r == nil { Text("Aucun aliment noté ce jour-là.").font(.caption).foregroundStyle(.secondary) }
            }
            .opacity(r?.excluded == true ? 0.4 : 1)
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

    /// Dépense totale du jour, base comprise. nil si une mesure ou les pas de ce jour manquent : elle serait trop basse.
    private func spent(_ key: String) -> Double? {
        let s = journal.settings
        guard let e = expense(key), e.walk != nil,
              let basal = DailyEnergy.basal(weightKg: s.weightKg, heightCm: s.heightCm, birthYear: s.birthYear, sex: s.sex, today: journal.date)
        else { return nil }
        return DailyEnergy.day(basal: basal, e)
    }

    /// nil sans aliment noté : le jour ne compte pas pour 0 calorie.
    private func balance(_ key: String) -> Int? {
        guard let r = journal.history[key], !r.foods.isEmpty, let spent = spent(key) else { return nil }
        return DailyEnergy.balance(eaten: r.totals.kcal, spent: spent)
    }

    private func mean(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    private func detail(_ e: DayExpense) -> String {
        var parts: [String] = []
        if let w = e.walk { parts.append("pas \(Format.value(w, digits: 0)) kcal") }
        if let s = e.sport { parts.append(s > 0 ? "sport \(Format.value(s, digits: 0)) kcal" : "pas de séance") }
        return "Activité : " + parts.joined(separator: " · ")
    }

    private func values(kcal: Double?, prot: Double?, spent: Double?, gap: Double?, font: Font) -> some View {
        VStack(spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                column("Calories", kcal.map { "\(Format.value($0, digits: 0)) kcal" } ?? "–", font)
                column("Dépense", spent.map { "≈ \(Format.value($0, digits: 0)) kcal" } ?? "–", font, color: Theme.accent)
            }
            HStack(alignment: .top, spacing: 8) {
                column("Protéines", prot.map { "\(Format.value($0, digits: 0)) g" } ?? "–", font)
                column((gap ?? 0) > 0 ? "Surplus" : "Déficit", gap.map { "≈ \(Format.value(abs($0), digits: 0)) kcal" } ?? "–", font, color: gap.map { Theme.balance($0, journal.settings.phase) } ?? .primary)
            }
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
