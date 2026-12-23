import Foundation

/// Poids et taille lus dans Santé, arrondis au dixième. nil si la valeur manque ou n'est pas plausible.
struct BodyMeasures: Equatable {
    let weightKg: Double?
    let heightCm: Double?

    init(weightKg: Double? = nil, heightCm: Double? = nil) {
        func clean(_ v: Double?, _ range: ClosedRange<Double>) -> Double? {
            v.map { ($0 * 10).rounded() / 10 }.flatMap { range.contains($0) ? $0 : nil }
        }
        self.weightKg = clean(weightKg, StepCalories.weightRange)
        self.heightCm = clean(heightCm, StepCalories.heightRange)
    }
}

/// Estimation des calories dépensées en marchant, à partir du nombre de pas.
///
/// - Longueur d'un pas : 41,4 % de la taille (approximation courante pour un adulte qui marche).
/// - Coût de la marche à plat : l'équation de l'ACSM compte 0,1 ml d'oxygène par kg et par mètre,
///   soit environ 0,5 kcal par kg et par km.
///
/// C'est la dépense de la marche en plus du repos, pas la dépense totale de la journée.
/// Elle ne tient compte ni des côtes, ni de la course, ni de la musculation.
struct StepCalories: Equatable {
    static let strideRatio = 0.414
    static let kcalPerKgPerKm = 0.5
    static let weightRange = 25.0...350.0
    static let heightRange = 100.0...250.0

    let km: Double
    let kcal: Double

    /// nil si le poids ou la taille manque ou n'est pas plausible.
    init?(steps: Int, weightKg: Double?, heightCm: Double?) {
        guard steps >= 0,
              let w = weightKg, Self.weightRange.contains(w),
              let h = heightCm, Self.heightRange.contains(h) else { return nil }
        km = Double(steps) * h / 100 * Self.strideRatio / 1000
        kcal = km * w * Self.kcalPerKgPerKm
    }
}
