import Foundation

enum Sex: String, Codable, CaseIterable, Identifiable {
    case male, female
    var id: String { rawValue }
    var label: String { self == .male ? "Homme" : "Femme" }
}

/// Activité moyenne par jour sur les `days` derniers jours, sans aujourd'hui qui n'est pas fini.
struct Activity: Equatable {
    static let days = 30

    /// Jours dont les pas sont connus. Les autres ne comptent pas pour 0.
    let stepDays: Int
    /// Pas par jour, sans ceux faits pendant les séances.
    let steps: Double
    let sessionsPerWeek: Double
    /// Dépense moyenne par jour de la marche et des séances, en plus du repos.
    let kcal: Double

    /// `walk` : pas de chaque jour, sans ceux des séances. `sessions` : nil si elles ne sont pas connues.
    /// nil si aucun jour n'a de pas connus, ou si le poids ou la taille manque.
    init?(before today: String, walk: [String: Int], sessions: [GymSession]?, weightKg: Double?, heightCm: Double?) {
        let known = DateKey.before(today, count: Self.days).compactMap { walk[$0] }
        guard !known.isEmpty else { return nil }
        let mean = Double(known.reduce(0, +)) / Double(known.count)
        guard let walking = StepCalories(steps: Int(mean.rounded()), weightKg: weightKg, heightCm: heightCm) else { return nil }
        let done = (sessions ?? []).past(before: today, days: Self.days)
        stepDays = known.count
        steps = mean
        sessionsPerWeek = Double(done.count) * 7 / Double(Self.days)
        kcal = walking.kcal + done.reduce(0) { $0 + ($1.kcal(weightKg: weightKg) ?? 0) } / Double(Self.days)
    }
}

/// Dépense totale d'une journée habituelle (TDEE) : métabolisme de base × niveau d'activité.
///
/// - Métabolisme de base : équation de Mifflin-St Jeor (poids, taille, âge, sexe).
/// - Niveau d'activité : 1,4 pour un travail assis presque sans activité (Black et coll., 1996), augmenté
///   de l'activité moyenne des 30 derniers jours, rapportée au métabolisme de base.
///
/// La dépense du jour (`today`) part de la même base sans activité, et y ajoute les pas et la séance du jour
/// au lieu de la moyenne des 30 jours : l'activité n'est jamais comptée deux fois.
/// Ils ne changent ni les objectifs ni les moyennes.
struct DailyEnergy: Equatable {
    static let seatedLevel = 1.4
    static let ageRange = 15...100

    let basal: Double
    let level: Double
    var total: Double { basal * level }
    /// Journée entière assise, jusqu'à minuit, sans pas ni séance.
    var base: Double { basal * Self.seatedLevel }

    /// Dépense d'aujourd'hui : la base de la journée entière, plus l'activité déjà faite.
    func today(_ done: DayExpense) -> Double { base + done.total }

    /// Calories mangées moins dépense d'aujourd'hui, à partir des valeurs arrondies affichées.
    /// Négatif : déficit. Positif : surplus.
    func balance(eaten: Double, _ done: DayExpense) -> Int { Int(eaten.rounded()) - Int(today(done).rounded()) }

    init?(weightKg: Double?, heightCm: Double?, birthYear: Int?, sex: Sex?, today: String, activity: Activity) {
        guard let w = weightKg, StepCalories.weightRange.contains(w),
              let h = heightCm, StepCalories.heightRange.contains(h),
              let sex, let birthYear, let age = Self.age(birthYear: birthYear, today: today) else { return nil }
        basal = 10 * w + 6.25 * h - 5 * Double(age) + (sex == .male ? 5 : -161)
        guard basal > 0 else { return nil }
        level = Self.seatedLevel + activity.kcal / basal
    }

    /// À un an près, soit 5 kcal. nil si l'année n'est pas plausible.
    static func age(birthYear: Int, today: String) -> Int? {
        guard let year = Int(today.prefix(4)), ageRange.contains(year - birthYear) else { return nil }
        return year - birthYear
    }
}
