import SwiftUI

struct SettingsView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case general = "Général", targets = "Objectifs", presets = "Raccourcis"
        var id: String { rawValue }
    }

    @EnvironmentObject private var store: Store
    @EnvironmentObject private var steps: StepsService
    @EnvironmentObject private var hevy: HevyService
    @Environment(\.dismiss) private var dismiss
    @State private var tab = Tab.general
    @State private var confirmClear = false
    @State private var confirmPresets = false
    @State private var editingBody = false
    @State private var hevyKey = ""

    private var settings: AppSettings { store.journal.settings }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Picker("Rubrique", selection: $tab) { ForEach(Tab.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                    switch tab {
                    case .general: general
                    case .targets: targets
                    case .presets: presets
                    }
                    Text("App iPhone, version \(AppInfo.version) · \(AppInfo.build)")
                        .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background)
            .navigationTitle("Réglages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fermer") { dismiss() } } }
            .sheet(isPresented: $editingBody) { BodyForm() }
        }
    }

    @ViewBuilder private var general: some View {
        Card {
            Text("Période en cours").font(.headline)
            Picker("Période en cours", selection: Binding(get: { settings.phase }, set: { p in store.update { $0.setPhase(p) } })) {
                ForEach(Phase.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
        }
        Card {
            Text("Objectifs affichés").font(.headline)
            ForEach(settings.days) { d in
                Toggle(settings.label(for: d), isOn: Binding(get: { settings.isVisible(d) }, set: { on in store.update { $0.setVisible(on, d) } }))
                    .disabled(settings.visibleDays == [d])
            }
        }
        Card {
            Text("Pas du jour").font(.headline)
            if settings.stepsEnabled {
                Text("Poids : \(Format.optional(settings.weightKg)) kg\(source(steps.body.weightKg, settings.weightKg))").font(.footnote).foregroundStyle(.secondary)
                Text("Taille : \(Format.optional(settings.heightCm)) cm\(source(steps.body.heightCm, settings.heightCm))").font(.footnote).foregroundStyle(.secondary)
                Text("Sexe : \(settings.sex?.label ?? "?") · Année de naissance : \(settings.birthYear.map(String.init) ?? "?")").font(.footnote).foregroundStyle(.secondary)
                Button("Modifier mes mesures") { editingBody = true }
                Button("Ne plus afficher les pas", role: .destructive) { store.update { $0.setSteps(enabled: false) } }
            } else {
                Button("Activer les pas") { Task { if await !store.activate(steps, hevy) { editingBody = true } } }
            }
        }
        Card {
            Text("Séances Hevy").font(.headline)
            if hevy.connected {
                Text("Clé API enregistrée sur cet iPhone. La séance du jour s'affiche sous les pas.").font(.footnote).foregroundStyle(.secondary)
                Button("Retirer ma clé Hevy", role: .destructive) { Task { await store.disconnect(hevy, steps) } }
            } else {
                Text("Colle ta clé API pour voir les calories estimées de ta séance. Elle se crée sur hevy.com, dans Settings puis Developer, avec un compte Hevy Pro. Elle reste dans le trousseau de cet iPhone et n'est envoyée qu'à Hevy.")
                    .font(.footnote).foregroundStyle(.secondary)
                SecureField("Clé API Hevy", text: $hevyKey)
                    .textFieldStyle(.roundedBorder).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button(hevy.loading ? "Vérification…" : "Connecter Hevy") {
                    Task { if await store.connect(hevy, key: hevyKey, steps) { hevyKey = "" } }
                }
                .disabled(hevy.loading || hevyKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if let error = hevy.error { Text(error).font(.footnote).foregroundStyle(.red) }
            }
        }
        Card {
            let n = store.journal.foods.count
            Text("Journal du jour").font(.headline)
            Text(n == 0 ? "Aucun aliment aujourd'hui" : "\(n) aliment\(n > 1 ? "s" : "") aujourd'hui").font(.footnote).foregroundStyle(.secondary)
            Button("Réinitialiser le journal du jour", role: .destructive) { confirmClear = true }
                .disabled(n == 0)
                .confirmationDialog("Réinitialiser le journal du jour ?", isPresented: $confirmClear, titleVisibility: .visible) {
                    Button("Réinitialiser", role: .destructive) { store.update { $0.clearDay() } }
                }
        }
    }

    private func source(_ health: Double?, _ used: Double?) -> String {
        health != nil && health == used ? " (lu dans Santé)" : ""
    }

    @ViewBuilder private var targets: some View {
        ForEach(settings.days) { TargetEditor(day: $0) }
    }

    @ViewBuilder private var presets: some View {
        ForEach(settings.presets) { p in PresetEditor(preset: p, isFirst: p.id == settings.presets.first?.id, isLast: p.id == settings.presets.last?.id) }
        Button { store.update { $0.addPreset(Preset(name: "", macros: Macros())) } } label: {
            Label("Nouveau raccourci", systemImage: "plus").frame(maxWidth: .infinity, minHeight: 32)
        }
        .buttonStyle(.bordered)
        Button("Rétablir les raccourcis par défaut") { confirmPresets = true }
            .frame(maxWidth: .infinity, minHeight: 44)
            .confirmationDialog("Remplacer tes raccourcis par ceux d'origine ?", isPresented: $confirmPresets, titleVisibility: .visible) {
                Button("Rétablir", role: .destructive) { store.update { $0.resetPresets() } }
            }
    }
}

struct MacroFields: View {
    let values: Macros
    let onChange: (MacroKey, Double) -> Void
    var body: some View {
        HStack(spacing: 6) {
            ForEach(MacroKey.allCases) { k in NumberField(label: k.short, value: values[k]) { onChange(k, $0) } }
        }
    }
}

/// Objectifs d'un type de jour. Le crayon permet de le renommer ou de le supprimer.
struct TargetEditor: View {
    @EnvironmentObject private var store: Store
    let day: DayType
    @State private var renaming = false
    @State private var confirmDelete = false
    @State private var name = ""

    var body: some View {
        let settings = store.journal.settings, label = settings.label(for: day)
        Card {
            HStack {
                Text(label).font(.headline).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 8)
                Menu {
                    Button { name = label; renaming = true } label: { Label("Renommer", systemImage: "pencil") }
                    Button(role: .destructive) { confirmDelete = true } label: { Label("Supprimer", systemImage: "trash") }
                        .disabled(settings.days == [day])
                } label: {
                    // Le rond s'aligne sur le bord des champs ; la zone à toucher le dépasse.
                    // La marge négative l'empêche d'agrandir la ligne, ce qui ferait descendre le titre.
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 14, weight: .semibold))
                        .offset(x: 0.5, y: -1)
                        .foregroundStyle(Theme.accent)
                        .frame(width: 30, height: 30)
                        .background(Theme.accent.opacity(0.12), in: Circle())
                        .contentShape(Rectangle().inset(by: -7))
                        .padding(.vertical, -4)
                }
                .accessibilityLabel("Modifier \(label)")
                .confirmationDialog("Supprimer l'objectif « \(label) » ?", isPresented: $confirmDelete, titleVisibility: .visible) {
                    Button("Supprimer", role: .destructive) { store.update { $0.deleteDay(day) } }
                }
            }
            MacroFields(values: settings.targets(for: day)) { k, v in store.update { $0.setTarget(v, k, for: day) } }
        }
        .alert("Renommer l'objectif", isPresented: $renaming) {
            TextField("Nom", text: $name)
            Button("Annuler", role: .cancel) {}
            Button("Enregistrer") { store.update { $0.rename(day, to: name) } }
        }
    }
}

struct PresetEditor: View {
    @EnvironmentObject private var store: Store
    let preset: Preset
    let isFirst: Bool
    let isLast: Bool
    @State private var confirmDelete = false

    var body: some View {
        Card {
            HStack(spacing: 0) {
                TextField("Nom du raccourci", text: Binding(get: { preset.name }, set: { n in change { $0.name = n } })).font(.headline)
                icon("arrow.up", "Monter") { store.update { $0.movePreset(preset.id, by: -1) } }.disabled(isFirst)
                icon("arrow.down", "Descendre") { store.update { $0.movePreset(preset.id, by: 1) } }.disabled(isLast)
                icon("trash", "Supprimer") { confirmDelete = true }.tint(Theme.red)
                    .confirmationDialog("Supprimer le raccourci « \(preset.name.isEmpty ? "sans nom" : preset.name) » ?", isPresented: $confirmDelete, titleVisibility: .visible) {
                        Button("Supprimer", role: .destructive) { store.update { $0.deletePreset(preset.id) } }
                    }
            }
            MacroFields(values: preset.macros) { k, v in change { $0.macros[k] = v } }
        }
    }

    private func change(_ edit: (inout Preset) -> Void) {
        var p = preset
        edit(&p)
        store.update { $0.updatePreset(p) }
    }

    private func icon(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).frame(width: 40, height: 44).contentShape(Rectangle()).padding(.vertical, -11) }.accessibilityLabel(label)
    }
}
