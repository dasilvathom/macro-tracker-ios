import SwiftUI

/// Poids, taille, sexe et année de naissance : demandés si Santé ne les donne pas, et modifiables dans les Réglages.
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

    /// Dépense d'une journée sans pas ni séance, avec les valeurs saisies.
    private var base: Double? {
        DailyEnergy.basal(weightKg: Format.number(weight), heightCm: Format.number(height), birthYear: year, sex: sex, today: store.journal.date)
            .map { $0 * DailyEnergy.seatedLevel }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ScreenHeader(title: "Mes mesures") { RoundButton(symbol: "xmark", label: "Annuler") { dismiss() } }
                    HStack(spacing: 12) {
                        measure("Poids", "kg", $weight, steps.body.weightKg)
                        measure("Taille", "cm", $height, steps.body.heightCm)
                    }
                    Card {
                        Text("Sexe").font(.callout.weight(.bold)).foregroundStyle(Theme.secondary)
                        ChoiceBar(choices: [(Sex?.none, "Non indiqué")] + Sex.allCases.map { (Sex?.some($0), $0.label) }, selected: Optional(sex)) { sex = $0 }
                        TextRow(label: "Année de naissance", text: $birthYear, placeholder: "ex : 1980", keyboard: .numberPad)
                    }
                    if let base {
                        HStack(spacing: 12) {
                            Text("Ta dépense de base, sans pas ni séance").font(.callout.weight(.semibold)).foregroundStyle(Theme.heroSecondary)
                            Spacer(minLength: 0)
                            Text(base.whole).font(.figure(size: 42)).foregroundStyle(.white).lineLimit(1)
                        }
                        .padding(.horizontal, 20).padding(.vertical, 16)
                        .background(Theme.hero, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .accessibilityElement(children: .combine)
                    }
                    Note("Ces mesures restent sur ton iPhone. Elles servent à estimer tes calories dépensées."
                        + (steps.body != BodyMeasures() ? " Une valeur que tu changes ici n'est plus mise à jour par Santé." : ""))
                        .padding(.horizontal, 4)
                    if steps.body != BodyMeasures() {
                        Button("Reprendre les valeurs de Santé") { fill(from: steps.body) }
                            .buttonStyle(WideButton(background: Theme.card, foreground: Theme.ink))
                    }
                    Button("Enregistrer", action: save).buttonStyle(.wide).disabled(!valid)
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .keyboardDone()
        }
        .foregroundStyle(Theme.ink)
        .onAppear {
            weight = store.journal.settings.weightKg.map { Format.value($0) } ?? ""
            height = store.journal.settings.heightCm.map { Format.value($0) } ?? ""
            sex = store.journal.settings.sex
            birthYear = store.journal.settings.birthYear.map(String.init) ?? ""
        }
    }

    private func measure(_ name: String, _ unit: String, _ text: Binding<String>, _ health: Double?) -> some View {
        Card(spacing: 4) {
            Text(name).font(.callout.weight(.bold)).foregroundStyle(Theme.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                TextField("–", text: text)
                    .keyboardType(.decimalPad)
                    .font(.figure(size: 50)).minimumScaleFactor(0.5)
                    .accessibilityLabel("\(name) (\(unit))")
                Text(unit).font(.title3.weight(.semibold)).foregroundStyle(Theme.secondary)
            }
            if let health {
                let same = Format.number(text.wrappedValue) == health
                Text(same ? "Lu dans Santé" : "Santé : \(health.shown) \(unit)")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(same ? Theme.good : Theme.secondary)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
        }
    }

    private func save() {
        store.update {
            $0.setBody(weightKg: Format.number(weight), heightCm: Format.number(height), health: steps.body)
            $0.setProfile(sex: sex, birthYear: year)
            if enablesSteps { $0.setSteps(enabled: true) }
        }
        dismiss()
        Task { await store.refresh(steps, hevy) }
    }

    private func fill(from m: BodyMeasures) {
        if let w = m.weightKg { weight = Format.value(w) }
        if let h = m.heightCm { height = Format.value(h) }
    }
}
