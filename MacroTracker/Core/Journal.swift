import Foundation

struct AppSettings: Codable, Equatable {
    var targets: [String: Macros] = [:]
    /// Noms choisis pour les types de jour, tels que saisis.
    var dayNames: [String: String] = [:]
    var presets: [Preset] = Preset.defaults
    var hiddenDays: Set<String> = []
    /// Types de jour supprimés. Leur identifiant reste lisible pour les jours passés.
    var deletedDays: Set<String> = []
    var stepsEnabled = false
    var weightKg: Double?
    var heightCm: Double?
    /// Valeur corrigée à la main : celle de Santé ne la remplace plus.
    var weightIsManual = false
    var heightIsManual = false
    /// Demandés seulement pour la dépense de base.
    var sex: Sex?
    var birthYear: Int?
    var phase = Phase.cut

    init() {}

    // Lecture tolérante : un réglage ajouté dans une version future ne fait pas perdre les autres.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        targets = try c.decodeIfPresent([String: Macros].self, forKey: .targets) ?? [:]
        dayNames = try c.decodeIfPresent([String: String].self, forKey: .dayNames) ?? [:]
        presets = try c.decodeIfPresent([Preset].self, forKey: .presets) ?? Preset.defaults
        hiddenDays = try c.decodeIfPresent(Set<String>.self, forKey: .hiddenDays) ?? []
        deletedDays = try c.decodeIfPresent(Set<String>.self, forKey: .deletedDays) ?? []
        stepsEnabled = try c.decodeIfPresent(Bool.self, forKey: .stepsEnabled) ?? false
        weightKg = try c.decodeIfPresent(Double.self, forKey: .weightKg)
        heightCm = try c.decodeIfPresent(Double.self, forKey: .heightCm)
        weightIsManual = try c.decodeIfPresent(Bool.self, forKey: .weightIsManual) ?? false
        heightIsManual = try c.decodeIfPresent(Bool.self, forKey: .heightIsManual) ?? false
        sex = try c.decodeIfPresent(Sex.self, forKey: .sex)
        birthYear = try c.decodeIfPresent(Int.self, forKey: .birthYear)
        phase = try c.decodeIfPresent(Phase.self, forKey: .phase) ?? .cut
    }

    func targets(for day: DayType) -> Macros { targets[day.rawValue] ?? day.defaultTargets }
    /// Nom affiché : celui choisi, ou celui d'origine si le champ est vide.
    func label(for day: DayType) -> String {
        let name = (dayNames[day.rawValue] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? day.defaultLabel : name
    }
    func isVisible(_ day: DayType) -> Bool { !hiddenDays.contains(day.rawValue) }
    /// Types de jour qui n'ont pas été supprimés.
    var days: [DayType] { DayType.allCases.filter { !deletedDays.contains($0.rawValue) } }
    var visibleDays: [DayType] { days.filter(isVisible) }
}

/// Tout ce que l'app enregistre : le journal du jour, les 7 derniers jours et les réglages.
struct Journal: Codable, Equatable {
    static let historyDays = 7

    private(set) var date: String
    private(set) var day: DayType = .dietSport
    private(set) var foods: [Food] = []
    private(set) var history: [String: DayRecord] = [:]
    private(set) var settings = AppSettings()

    init(today: String) { date = today }

    var targets: Macros { settings.targets(for: day) }
    var totals: Macros { foods.reduce(Macros()) { $0 + $1.macros } }

    // MARK: Changement de jour

    /// À appeler à l'ouverture et au retour dans l'app. Le jour précédent est déjà dans l'historique.
    @discardableResult
    mutating func rollOver(to today: String) -> Bool {
        guard today != date else { return false }
        sync()
        date = today
        foods = []
        sync()
        return true
    }

    private mutating func sync() {
        history[date] = foods.isEmpty ? nil : DayRecord(day: day, foods: foods, targets: targets)
        let start = DateKey.adding(-Self.historyDays, to: date)
        history = history.filter { $0.key >= start && $0.key <= date }
    }

    // MARK: Journal du jour

    mutating func setDay(_ newDay: DayType) { day = newDay; sync() }

    mutating func add(name: String, macros: Macros) {
        foods.append(Food(name: name, macros: macros))
        sync()
    }

    mutating func remove(_ id: UUID) {
        foods.removeAll { $0.id == id }
        sync()
    }

    mutating func clearDay() { foods = []; sync() }

    // MARK: Réglages

    mutating func setTarget(_ value: Double, _ key: MacroKey, for d: DayType) {
        var t = settings.targets(for: d)
        t[key] = value
        settings.targets[d.rawValue] = t
        sync()
    }

    mutating func rename(_ d: DayType, to name: String) { settings.dayNames[d.rawValue] = name }

    /// Supprime un type de jour, sauf le dernier. Les jours passés gardent leurs objectifs.
    mutating func deleteDay(_ d: DayType) {
        guard settings.days.contains(where: { $0 != d }) else { return }
        settings.deletedDays.insert(d.rawValue)
        // Il ne restait que des types masqués : on en réaffiche un
        if settings.visibleDays.isEmpty, let first = settings.days.first { settings.hiddenDays.remove(first.rawValue) }
        if day == d, let first = settings.visibleDays.first { day = first; sync() }
    }

    /// Affiche ou masque un type de jour. Il en reste toujours au moins un.
    mutating func setVisible(_ visible: Bool, _ d: DayType) {
        if visible {
            settings.hiddenDays.remove(d.rawValue)
        } else if settings.visibleDays.contains(where: { $0 != d }) {
            settings.hiddenDays.insert(d.rawValue)
        }
        if !settings.isVisible(day), let first = settings.visibleDays.first { day = first; sync() }
    }

    mutating func addPreset(_ p: Preset) { settings.presets.append(p) }
    mutating func updatePreset(_ p: Preset) {
        if let i = settings.presets.firstIndex(where: { $0.id == p.id }) { settings.presets[i] = p }
    }
    mutating func deletePreset(_ id: UUID) { settings.presets.removeAll { $0.id == id } }
    mutating func movePreset(_ id: UUID, by offset: Int) {
        guard let i = settings.presets.firstIndex(where: { $0.id == id }) else { return }
        let j = i + offset
        guard settings.presets.indices.contains(j) else { return }
        settings.presets.swapAt(i, j)
    }
    mutating func resetPresets() { settings.presets = Preset.defaults }

    mutating func setSteps(enabled: Bool) { settings.stepsEnabled = enabled }

    /// Saisie à la main. Une valeur différente de celle de Santé est gardée, même si Santé change ensuite.
    mutating func setBody(weightKg: Double?, heightCm: Double?, health: BodyMeasures = BodyMeasures()) {
        settings.weightKg = weightKg
        settings.heightCm = heightCm
        settings.weightIsManual = health.weightKg != nil && health.weightKg != weightKg
        settings.heightIsManual = health.heightCm != nil && health.heightCm != heightCm
    }

    mutating func setPhase(_ phase: Phase) { settings.phase = phase }

    mutating func setProfile(sex: Sex?, birthYear: Int?) {
        settings.sex = sex
        settings.birthYear = birthYear
    }

    /// Reprend le poids et la taille de Santé, sauf ceux corrigés à la main. Une valeur absente ne change rien.
    mutating func applyHealth(_ m: BodyMeasures) {
        if let w = m.weightKg, !settings.weightIsManual { settings.weightKg = w }
        if let h = m.heightCm, !settings.heightIsManual { settings.heightCm = h }
    }

    // MARK: Moyennes

    /// Jours passés, du plus récent au plus ancien. Aujourd'hui n'est pas fini, il fausserait la moyenne.
    var pastDays: [String] {
        let start = DateKey.adding(-Self.historyDays, to: date)
        return history.keys.filter { $0 >= start && $0 < date && !(history[$0]?.foods.isEmpty ?? true) }.sorted(by: >)
    }

    /// Les 7 jours avant aujourd'hui, du plus récent au plus ancien, même sans aucun aliment noté.
    var lastDays: [String] { DateKey.before(date, count: Self.historyDays) }

    mutating func setExcluded(_ excluded: Bool, _ key: String) { history[key]?.excluded = excluded }

    struct Average: Equatable {
        var days: Int
        var eaten: Macros
        var targets: Macros
    }

    /// Moyenne par jour sur les jours comptés, ou nil si aucun ne l'est.
    var average: Average? {
        let records = pastDays.compactMap { history[$0] }.filter { !$0.excluded }
        guard !records.isEmpty else { return nil }
        let n = Double(records.count)
        var eaten = Macros(), targets = Macros()
        for k in MacroKey.allCases {
            eaten[k] = records.reduce(0) { $0 + $1.totals[k] } / n
            targets[k] = records.reduce(0) { $0 + $1.targets[k] } / n
        }
        return Average(days: records.count, eaten: eaten, targets: targets)
    }
}
