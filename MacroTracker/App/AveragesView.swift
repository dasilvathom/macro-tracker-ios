import SwiftUI

/// Les 7 derniers jours : déficit moyen, mangé et dépensé jour par jour, protéines et poids.
struct AveragesView: View {
    let pastRead: Bool
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var steps: StepsService
    @EnvironmentObject private var hevy: HevyService
    @Environment(\.scenePhase) private var phase
    @State private var picked: String?

    private var journal: Journal { store.journal }

    /// Jours avec des aliments notés ou une dépense connue.
    private var shownDays: [String] {
        journal.lastDays.filter { journal.pastDays.contains($0) || (expense($0)?.total ?? 0) > 0 }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ScreenHeader(title: "7 jours")
                if shownDays.isEmpty {
                    if !pastRead || hevy.loading {
                        ProgressView().frame(maxWidth: .infinity).padding(.vertical, 40)
                    } else {
                        Card {
                            Note("Rien à afficher sur les 7 derniers jours : aucun aliment noté, aucun pas et aucune séance.")
                            notes
                        }
                    }
                } else {
                    average
                    dayByDay
                    if !journal.pastDays.isEmpty { proteins }
                }
                weight
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
        }
        // Relu aussi au retour dans l'app, par exemple après une pesée
        .task(id: phase) { if phase == .active { await steps.readWeighIns() } }
    }

    // MARK: Moyenne

    private var average: some View {
        let days = shownDays.filter { journal.history[$0]?.excluded != true }
        let gaps = days.compactMap(balance)
        let gap = mean(gaps.map(Double.init))
        return VStack(alignment: .leading, spacing: 18) {
            if days.isEmpty {
                Text("Tous les jours sont exclus. Remets au moins un jour dans la moyenne, ci-dessous.").font(.headline)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    if let gap {
                        Text(gap > 0 ? "Surplus moyen" : "Déficit moyen").font(.headline)
                        Text(abs(gap).whole).font(.figure(size: 88))
                            .foregroundStyle(journal.settings.phase.isGood(gap) ? Theme.heroGood : Theme.heroBad)
                            .lineLimit(1).minimumScaleFactor(0.5)
                        Text("kcal par jour, sur \(gaps.count) jour\(gaps.count > 1 ? "s" : "")").font(.callout.weight(.semibold))
                    } else {
                        Text("Moyenne par jour").font(.headline)
                    }
                }
                HStack(alignment: .top, spacing: 10) {
                    let a = journal.average
                    heroColumn("Mangé", a.map { $0.eaten.kcal.whole })
                    heroColumn("Dépensé", mean(days.compactMap(spent))?.whole)
                    heroColumn("Protéines", a.map { "\($0.eaten.prot.whole) g" })
                }
            }
        }
        .foregroundStyle(Theme.heroSecondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24).padding(.vertical, 22)
        .background(Theme.hero, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
    }

    private func heroColumn(_ name: String, _ value: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(.subheadline.weight(.semibold))
            Text(value ?? "–").font(.figure(.title)).foregroundStyle(.white)
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: Jour par jour

    private var selected: String? {
        if let picked, shownDays.contains(picked) { return picked }
        return shownDays.first
    }

    private var dayByDay: some View {
        let days = Array(journal.lastDays.reversed())
        let top = max(days.flatMap { [journal.history[$0]?.totals.kcal ?? 0, spent($0) ?? 0] }.max() ?? 0, 1)
        return Card {
            HStack {
                CardTitle("Jour par jour")
                Spacer(minLength: 8)
                legend(Theme.fill(.kcal), "Mangé")
                legend(Theme.base, "Dépensé")
            }
            HStack(alignment: .bottom, spacing: 2) { ForEach(days, id: \.self) { dayBars($0, top) } }
                .padding(.horizontal, -8)
            if let selected {
                Rectangle().fill(Theme.soft).frame(height: 2)
                detail(selected)
            }
            notes
        }
    }

    private func legend(_ color: Color, _ name: String) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 4).fill(color).frame(width: 12, height: 12)
            Text(name).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .accessibilityHidden(true)
    }

    private func dayBars(_ key: String, _ top: Double) -> some View {
        let eaten = journal.history[key]?.totals.kcal, spent = self.spent(key), gap = balance(key)
        let full: CGFloat = 150
        return Button { picked = key } label: {
            VStack(spacing: 6) {
                HStack(alignment: .bottom, spacing: 2) {
                    RoundedRectangle(cornerRadius: 5).fill(Theme.fill(.kcal)).frame(width: 15, height: full * (eaten ?? 0) / top)
                    RoundedRectangle(cornerRadius: 5).fill(Theme.base).frame(width: 15, height: full * (spent ?? 0) / top)
                }
                .frame(height: full, alignment: .bottom)
                .opacity(journal.history[key]?.excluded == true ? 0.45 : 1)
                Text(shortName(key)).font(.system(size: 14, weight: .bold))
                Text(gap.map { "\($0 > 0 ? "+" : $0 < 0 ? "−" : "")\(abs($0))" } ?? "–")
                    .font(.system(size: 16, weight: .heavy).width(.condensed))
                    .foregroundStyle(gap.map { journal.settings.phase.isGood(Double($0)) ? Theme.good : Theme.bad } ?? Theme.secondary)
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(key == selected ? Theme.soft : .clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!shownDays.contains(key))
        .accessibilityLabel(dayName(key))
        .accessibilityValue("Mangé \(eaten.map(\.whole) ?? "inconnu"), dépensé \(spent.map(\.whole) ?? "inconnu")")
        .accessibilityAddTraits(key == selected ? .isSelected : [])
    }

    @ViewBuilder private func detail(_ key: String) -> some View {
        let r = journal.history[key]
        Text(dayName(key)).font(.headline.weight(.bold))
        HStack(alignment: .top, spacing: 8) {
            column("Mangé", r?.totals.kcal.whole)
            column("Dépensé", spent(key)?.whole)
            column("Protéines", r.map { "\($0.totals.prot.whole) g" })
        }
        Note(summary(key))
        if let r {
            Toggle("Compter dans la moyenne", isOn: Binding(get: { !r.excluded }, set: { on in store.update { $0.setExcluded(!on, key) } }))
                .font(.callout.weight(.semibold)).tint(Theme.switchOn)
        }
    }

    private func column(_ name: String, _ value: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.secondary)
            Text(value ?? "–").font(.figure(.title))
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// « Pas 171 kcal, sport 194 kcal. Déficit de 973 kcal. »
    private func summary(_ key: String) -> String {
        var parts: [String] = []
        if let e = expense(key) {
            if let w = e.walk { parts.append("pas \(w.whole) kcal") }
            if let s = e.sport { parts.append(s > 0 ? "sport \(s.whole) kcal" : "pas de séance") }
        }
        var text = parts.isEmpty ? "" : parts.joined(separator: ", ").capitalizedFirst + "."
        if let gap = balance(key) { text += " \(gap > 0 ? "Surplus" : "Déficit") de \(abs(gap).shown) kcal." }
        if journal.history[key] == nil { text += " Aucun aliment noté ce jour-là." }
        return text.trimmingCharacters(in: .whitespaces)
    }

    /// Ce qui manque pour que les dépenses soient complètes.
    @ViewBuilder private var notes: some View {
        let s = journal.settings
        if !s.stepsEnabled {
            Note("Les pas ne sont pas comptés dans les dépenses : active-les dans « Aujourd'hui ».")
        } else if StepCalories(steps: 0, weightKg: s.weightKg, heightCm: s.heightCm) == nil || s.sex == nil || s.birthYear == nil {
            Note("Complète tes mesures dans les Réglages pour voir la dépense et le déficit.")
        }
        if let error = hevy.error {
            Note(error)
            Button("Réessayer") { Task { await store.refresh(steps, hevy) } }.font(.callout.weight(.bold)).frame(minHeight: 44)
        }
    }

    // MARK: Protéines

    private var proteins: some View {
        let days = Array(journal.lastDays.reversed())
        let top = max(days.map { journal.history[$0]?.totals.prot ?? 0 }.max() ?? 0, 1)
        return Card {
            CardTitle("Protéines par jour")
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(days, id: \.self) { key in
                    let r = journal.history[key]
                    VStack(spacing: 5) {
                        Text(r.map { $0.totals.prot.whole } ?? "–").font(.system(size: 16, weight: .heavy).width(.condensed))
                        RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.fill(.prot))
                            .frame(width: 28, height: 64 * (r?.totals.prot ?? 0) / top)
                            .opacity(r?.excluded == true ? 0.4 : 1)
                        Text(shortName(key)).font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.secondary)
                    }
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(dayName(key))
                    .accessibilityValue(r.map { "\($0.totals.prot.whole) g de protéines" } ?? "aucun aliment noté")
                }
            }
        }
    }

    // MARK: Poids

    /// Pesées de Santé, aujourd'hui compris : moyenne, tendance et kilos pris ou perdus.
    private var weight: some View {
        Card {
            HStack(alignment: .firstTextBaseline) {
                CardTitle("Poids")
                Spacer(minLength: 8)
                if let last = steps.weighIns?.map(\.date).max() {
                    Text("Dernière pesée : \(last.formatted(.dateTime.day(.twoDigits).month(.twoDigits).hour().minute().locale(Locale(identifier: "fr_FR"))))")
                        .font(.footnote).foregroundStyle(Theme.secondary).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            if let all = steps.weighIns {
                let week = WeightTrend(all, days: 7, until: journal.date), month = WeightTrend(all, days: 30, until: journal.date)
                if month == nil {
                    Note("Aucune pesée trouvée dans Santé sur les 30 derniers jours.")
                } else {
                    HStack(alignment: .top, spacing: 8) {
                        weightColumn("Moyenne 7 jours", week)
                        weightColumn("Moyenne 30 jours", month)
                    }
                    if week?.change == nil || month?.change == nil { Note("Tiret : pas assez de pesées pour cette période.") }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
    }

    private func weightColumn(_ name: String, _ t: WeightTrend?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.secondary)
            Text(t.map { "\($0.average.shown) kg" } ?? "–").font(.figure(.title))
            if let change = t?.change, let direction = t?.direction {
                Label("\(direction.rawValue) \(change > 0 ? "+" : change < 0 ? "−" : "")\(abs(change).shown) kg", systemImage: symbol(direction))
                    .font(.callout.weight(.bold))
            } else {
                Text("–").foregroundStyle(Theme.secondary).accessibilityLabel("Tendance inconnue")
            }
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func symbol(_ d: WeightTrend.Direction) -> String {
        switch d {
        case .up: return "arrow.up.right"
        case .stable: return "arrow.right"
        case .down: return "arrow.down.right"
        }
    }

    // MARK: Calculs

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

    private func dayName(_ key: String) -> String {
        (DateKey.date(key) ?? Date()).formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "fr_FR"))).capitalizedFirst
    }

    private func shortName(_ key: String) -> String {
        (DateKey.date(key) ?? Date()).formatted(.dateTime.weekday(.abbreviated).locale(Locale(identifier: "fr_FR")))
    }
}
