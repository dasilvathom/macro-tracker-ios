import SwiftUI

struct HomeView: View {
    enum Sheet: String, Identifiable {
        case settings, averages
        var id: String { rawValue }
    }

    @EnvironmentObject private var store: Store
    @State private var sheet: Sheet?
    @StateObject private var draft = FoodDraft()
    @FocusState private var focus: FoodField?

    private var journal: Journal { store.journal }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if store.saveFailed {
                        Text("L'enregistrement a échoué. Vérifie l'espace libre sur l'iPhone.").font(.footnote).foregroundStyle(Theme.red)
                    }
                    dayPicker
                    MacroGrid(eaten: journal.totals, targets: journal.targets)
                    StepsCard()
                    HevyCard()
                    EnergyCard()
                    presets
                    LabelCard(draft: draft)
                    AddFoodCard(draft: draft, focus: $focus)
                    log
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) { Button { sheet = .averages } label: { Image(systemName: "clock.arrow.circlepath") }.accessibilityLabel("7 jours") }
                ToolbarItem(placement: .navigationBarTrailing) { Button { sheet = .settings } label: { Image(systemName: "gearshape") }.accessibilityLabel("Réglages") }
                ToolbarItemGroup(placement: .keyboard) {
                    // Passer au champ suivant le fait défiler au-dessus du clavier
                    if let next = focus?.next { Button("Suivant") { focus = next } }
                    Spacer()
                    Button("OK") { UIApplication.shared.endEditing() }
                }
            }
            .sheet(item: $sheet) {
                switch $0 {
                case .settings: SettingsView()
                case .averages: AveragesView()
                }
            }
        }
    }

    private var title: String {
        // JJ/MM/AA
        let d = DateKey.date(journal.date) ?? Date()
        return d.formatted(.dateTime.day(.twoDigits).month(.twoDigits).year(.twoDigits).locale(Locale(identifier: "fr_FR")))
    }

    @ViewBuilder private var dayPicker: some View {
        let settings = journal.settings, days = settings.visibleDays
        if days.count <= 4, days.allSatisfy({ settings.label(for: $0).count <= 11 }) {
            Picker("Type de jour", selection: Binding(get: { journal.day }, set: { d in store.update { $0.setDay(d) } })) {
                ForEach(days) { Text(settings.label(for: $0)).tag($0) }
            }
            .pickerStyle(.segmented)
        } else {
            // Trop de choix ou des noms trop longs pour une seule rangée
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: min(days.count, 4)), spacing: 6) {
                ForEach(days) { dayButton($0, settings.label(for: $0)) }
            }
        }
    }

    private func dayButton(_ d: DayType, _ name: String) -> some View {
        let selected = d == journal.day
        return Button { store.update { $0.setDay(d) } } label: {
            Text(name)
                .font(.footnote.weight(selected ? .semibold : .regular))
                .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
                .foregroundStyle(selected ? Color.white : .primary)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(selected ? Theme.accent : Theme.card, in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.border, lineWidth: selected ? 0 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var presets: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("Ajout rapide")
            let named = journal.settings.presets.filter { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
            if named.isEmpty {
                Text("Aucun raccourci. Ajoutes-en dans Réglages.").font(.footnote).foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(named) { p in
                            Button(p.name) { store.update { $0.add(name: p.name, macros: p.macros) } }
                                .font(.body.weight(.medium))
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 16)
                                .frame(minHeight: 48)
                                .background(Theme.card, in: Capsule())
                                .overlay(Capsule().strokeBorder(Theme.border, lineWidth: 1))
                        }
                    }
                }
            }
        }
    }

    private var log: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("Journal du jour")
            Card {
                if journal.foods.isEmpty {
                    Text("Aucun aliment ajouté").foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.vertical, 12)
                }
                ForEach(journal.foods) { f in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(f.name)
                            Text("\(Format.value(f.macros.prot))g P · \(Format.value(f.macros.gluc))g G · \(Format.value(f.macros.lip))g L · \(Format.value(f.macros.fibr))g Fib")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(Format.value(f.macros.kcal)) kcal").font(.subheadline.weight(.medium))
                        Button { store.update { $0.remove(f.id) } } label: {
                            Image(systemName: "xmark").foregroundStyle(.secondary).frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Supprimer \(f.name)")
                    }
                    if f.id != journal.foods.last?.id { Divider() }
                }
            }
        }
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

extension UIApplication {
    func endEditing() { sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
}

// MARK: Objectifs

struct MacroGrid: View {
    let eaten: Macros
    let targets: Macros

    var body: some View {
        VStack(spacing: 10) {
            tile(.kcal)
            HStack(spacing: 10) { tile(.prot); tile(.gluc) }
            HStack(spacing: 10) { tile(.lip); tile(.fibr) }
        }
    }

    private func tile(_ k: MacroKey) -> some View {
        let v = eaten[k], t = targets[k], over = v > t
        let ratio = t > 0 ? min(v / t, 1) : (v > 0 ? 1 : 0)
        return Card {
            HStack {
                Text(k.name).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                Spacer()
                // Le nombre seul à l'écran ; VoiceOver précise ce qu'il représente
                let gap = Format.value(abs(t - v)) + k.unit
                Text(over ? "+\(gap)" : gap)
                    .accessibilityLabel("\(gap) \(over ? "en plus" : k == .kcal ? "restantes" : "restants")")
                    .font(.caption2).foregroundStyle(over ? Theme.over(k) : .secondary)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Format.value(v) + k.unit).font(.title2.weight(.semibold)).foregroundStyle(over ? Theme.over(k) : .primary)
                Text("/ \(Format.value(t))\(k == .kcal ? " kcal" : "g")").font(.caption).foregroundStyle(.secondary)
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.1))
                    Capsule().fill(over ? Theme.over(k) : Theme.bar(k)).frame(width: g.size.width * ratio)
                }
            }
            .frame(height: 5)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: Pas

struct StepsCard: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var hevy: HevyService
    @EnvironmentObject private var steps: StepsService
    @State private var editing = false

    private var settings: AppSettings { store.journal.settings }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("Pas du jour")
            Card {
                if !settings.stepsEnabled {
                    Text("Compte tes pas et estime les calories dépensées en marchant.").font(.footnote).foregroundStyle(.secondary)
                    Button("Activer les pas") { Task { if await !store.activate(steps, hevy) { editing = true } } }.buttonStyle(.borderedProminent)
                } else {
                    content
                }
            }
        }
        .sheet(isPresented: $editing) { BodyForm() }
    }

    @ViewBuilder private var content: some View {
        switch steps.state {
        case .idle, .loading:
            ProgressView()
        case .unavailable(let message):
            Text(message).font(.footnote).foregroundStyle(.secondary)
            Button("Réessayer") { Task { await store.refresh(steps, hevy) } }
        case .ready(let n, _):
            if let c = StepCalories(steps: n - steps.sessionSteps, weightKg: settings.weightKg, heightCm: settings.heightCm) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(n.formatted(.number.locale(Locale(identifier: "fr_FR")))) pas").font(.title2.weight(.semibold))
                    Spacer()
                    Text("\(Format.value(c.kcal, digits: 0)) kcal").font(.title3.weight(.semibold)).foregroundStyle(Theme.accent)
                }
            } else {
                Text("\(n) pas").font(.title2.weight(.semibold))
                Button("Indiquer mon poids et ma taille") { editing = true }
            }
        }
    }
}

/// Séance du jour lue dans Hevy. Affichée seulement si une clé API est enregistrée dans les Réglages.
struct HevyCard: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var steps: StepsService
    @EnvironmentObject private var hevy: HevyService
    @State private var editing = false

    private var weight: Double? { store.journal.settings.weightKg }

    var body: some View {
        if hevy.connected {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle("Séance Hevy")
                Card {
                    ForEach(hevy.today) { row($0) }
                    if let error = hevy.error {
                        Text(error).font(.footnote).foregroundStyle(.secondary)
                        Button("Réessayer") { Task { await store.refresh(steps, hevy) } }
                    } else if hevy.today.isEmpty {
                        if hevy.loading {
                            ProgressView()
                        } else {
                            Text("Pas de séance enregistrée aujourd'hui.").font(.footnote).foregroundStyle(.secondary)
                        }
                    } else if weight == nil {
                        Button("Indiquer mon poids et ma taille") { editing = true }
                    }
                }
            }
            .sheet(isPresented: $editing) { BodyForm(enablesSteps: false) }
        }
    }

    private func row(_ s: GymSession) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text("\(s.minutes) min").font(.title2.weight(.semibold))
            Spacer()
            if let kcal = s.kcal(weightKg: weight) {
                Text("\(Format.value(kcal, digits: 0)) kcal").font(.title3.weight(.semibold)).foregroundStyle(Theme.accent)
            }
        }
    }
}

/// Poids et taille : demandés si Santé ne les donne pas, et modifiables dans les Réglages.
struct BodyForm: View {
    var enablesSteps = true
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var steps: StepsService
    @EnvironmentObject private var hevy: HevyService
    @Environment(\.dismiss) private var dismiss
    @State private var weight = ""
    @State private var height = ""
    @State private var sex: Sex?
    @State private var birthYear = ""

    private var valid: Bool {
        StepCalories(steps: 0, weightKg: Format.number(weight), heightCm: Format.number(height)) != nil
            && (birthYear.isEmpty || year != nil)
    }

    private var year: Int? {
        Int(birthYear).flatMap { DailyEnergy.age(birthYear: $0, today: store.journal.date) == nil ? nil : $0 }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledField(label: "Poids (kg)", text: $weight, placeholder: "ex : 70")
                    LabeledField(label: "Taille (cm)", text: $height, placeholder: "ex : 175")
                } footer: {
                    Text("Ils servent à estimer la distance et les calories. Ils restent sur ton iPhone.")
                }
                Section {
                    Picker("Sexe", selection: $sex) {
                        Text("Non indiqué").tag(Sex?.none)
                        ForEach(Sex.allCases) { Text($0.label).tag(Sex?.some($0)) }
                    }
                    LabeledField(label: "Année de naissance", text: $birthYear, placeholder: "ex : 1980")
                } footer: {
                    Text("Seulement pour calculer ta dépense calorique.")
                }
                if steps.body != BodyMeasures() {
                    Section {
                        Button("Reprendre les valeurs de Santé") { fill(from: steps.body) }
                    } footer: {
                        Text("Santé : \(Format.optional(steps.body.weightKg)) kg, \(Format.optional(steps.body.heightCm)) cm. Une valeur que tu changes ici n'est plus mise à jour par Santé.")
                    }
                }
            }
            .navigationTitle("Tes mesures")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") {
                        store.update {
                            $0.setBody(weightKg: Format.number(weight), heightCm: Format.number(height), health: steps.body)
                            $0.setProfile(sex: sex, birthYear: year)
                            if enablesSteps { $0.setSteps(enabled: true) }
                        }
                        dismiss()
                        Task { await store.refresh(steps, hevy) }
                    }
                    .disabled(!valid)
                }
            }
            .onAppear {
                weight = store.journal.settings.weightKg.map { Format.value($0) } ?? ""
                height = store.journal.settings.heightCm.map { Format.value($0) } ?? ""
                sex = store.journal.settings.sex
                birthYear = store.journal.settings.birthYear.map(String.init) ?? ""
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func fill(from m: BodyMeasures) {
        if let w = m.weightKg { weight = Format.value(w) }
        if let h = m.heightCm { height = Format.value(h) }
    }
}
