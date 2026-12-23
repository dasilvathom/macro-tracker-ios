import Foundation

/// Séance de musculation enregistrée par Hevy dans Santé.
struct GymSession: Equatable {
    /// MET d'une séance de musculation à plusieurs exercices, 8 à 15 répétitions
    /// (Compendium of Physical Activities 2024, code 02054).
    static let met = 3.5

    let start: Date
    let end: Date
    /// Calories actives données par Santé, si elles existent.
    let healthKcal: Double?

    init(start: Date, end: Date, healthKcal: Double? = nil) {
        self.start = start
        self.end = max(start, end)
        self.healthKcal = healthKcal.flatMap { $0 > 0 ? $0 : nil }
    }

    var minutes: Int { Int((end.timeIntervalSince(start) / 60).rounded()) }

    /// Dépense en plus du repos. Sans chiffre de Santé : (MET - 1) × poids × heures, car 1 MET correspond au repos.
    func kcal(weightKg: Double?) -> Double? {
        if let healthKcal { return healthKcal }
        guard let w = weightKg, StepCalories.weightRange.contains(w) else { return nil }
        return (Self.met - 1) * w * end.timeIntervalSince(start) / 3600
    }

    /// Une même séance peut être écrite deux fois (iPhone et montre) : on n'en garde qu'une par créneau,
    /// de préférence celle qui a des calories.
    static func withoutOverlaps(_ sessions: [GymSession]) -> [GymSession] {
        let preferred = sessions.filter { $0.healthKcal != nil } + sessions.filter { $0.healthKcal == nil }
        var kept: [GymSession] = []
        for s in preferred where !kept.contains(where: { s.start < $0.end && $0.start < s.end }) { kept.append(s) }
        return kept.sorted { $0.start < $1.start }
    }
}
