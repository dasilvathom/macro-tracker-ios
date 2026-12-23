import Foundation

enum Sex: String, Codable, CaseIterable, Identifiable {
    case male, female
    var id: String { rawValue }
    var label: String { self == .male ? "Homme" : "Femme" }
}

/// Période en cours. Elle dit seulement si un déficit ou un surplus est une bonne nouvelle.
enum Phase: String, Codable, CaseIterable, Identifiable {
    case cut, bulk
    var id: String { rawValue }
    var label: String { self == .cut ? "Sèche" : "Prise de masse" }

    /// `gap` : calories mangées moins dépensées.
    func isGood(_ gap: Double) -> Bool { self == .cut ? gap <= 0 : gap >= 0 }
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
/// La dépense d'un jour (`day`) part de la même base sans activité, et y ajoute les pas et la séance de ce jour
/// au lieu de la moyenne des 30 jours : l'activité n'est jamais comptée deux fois.
/// Ils ne changent ni les objectifs ni les moyennes.
struct DailyEnergy: Equatable {
    static let seatedLevel = 1.4
    static let ageRange = 15...100

    let basal: Double
    let level: Double
    var total: Double { basal * level }

    /// Dépense d'un jour précis : la journée entière assise, jusqu'à minuit, plus les pas et les séances de ce jour.
    static func day(basal: Double, _ done: DayExpense) -> Double { basal * seatedLevel + done.total }

    /// Calories mangées moins dépense du jour, à partir des valeurs arrondies affichées.
    /// Négatif : déficit. Positif : surplus.
    static func balance(eaten: Double, spent: Double) -> Int { Int(eaten.rounded()) - Int(spent.rounded()) }

    init?(weightKg: Double?, heightCm: Double?, birthYear: Int?, sex: Sex?, today: String, activity: Activity) {
        guard let basal = Self.basal(weightKg: weightKg, heightCm: heightCm, birthYear: birthYear, sex: sex, today: today) else { return nil }
        self.basal = basal
        level = Self.seatedLevel + activity.kcal / basal
    }

    /// Métabolisme de base. nil si une mesure manque ou n'est pas plausible.
    static func basal(weightKg: Double?, heightCm: Double?, birthYear: Int?, sex: Sex?, today: String) -> Double? {
        guard let w = weightKg, StepCalories.weightRange.contains(w),
              let h = heightCm, StepCalories.heightRange.contains(h),
              let sex, let birthYear, let age = age(birthYear: birthYear, today: today) else { return nil }
        let kcal = 10 * w + 6.25 * h - 5 * Double(age) + (sex == .male ? 5 : -161)
        return kcal > 0 ? kcal : nil
    }

    /// À un an près, soit 5 kcal. nil si l'année n'est pas plausible.
    static func age(birthYear: Int, today: String) -> Int? {
        guard let year = Int(today.prefix(4)), ageRange.contains(year - birthYear) else { return nil }
        return year - birthYear
    }
}
