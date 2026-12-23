import Foundation

/// Une pesée enregistrée dans Santé.
struct WeighIn: Equatable {
    let date: Date
    let kg: Double
}

/// Poids sur les `days` derniers jours, aujourd'hui compris. Chaque jour pesé compte autant, même avec plusieurs pesées.
struct WeightTrend: Equatable {
    enum Direction: String { case up = "Hausse", stable = "Stable", down = "Baisse" }

    static let minimumDays = 3
    /// En dessous, l'écart se confond avec les variations normales d'un jour à l'autre.
    static let stableKg = 0.3

    let average: Double
    /// Kilos pris (positif) ou perdus (négatif) entre le premier et le dernier jour pesé, arrondis au dixième.
    /// Suit la droite qui passe au plus près de toutes les pesées : une pesée inhabituelle fausse moins le résultat
    /// que la dernière moins la première. nil avec moins de 3 jours pesés, ou s'ils couvrent moins de la moitié de la période.
    let change: Double?

    var direction: Direction? {
        change.map { abs($0) < Self.stableKg ? .stable : $0 > 0 ? .up : .down }
    }

    /// nil sans pesée plausible sur la période.
    init?(_ all: [WeighIn], days: Int, until today: String) {
        // Rang du jour (0 = le plus ancien de la période) et poids moyen de ce jour
        let byDay = Dictionary(grouping: all.filter { StepCalories.weightRange.contains($0.kg) }) { DateKey.from($0.date) }
        let points: [(x: Double, y: Double)] = (0..<days).compactMap { i in
            guard let day = byDay[DateKey.adding(i + 1 - days, to: today)] else { return nil }
            return (Double(i), day.reduce(0) { $0 + $1.kg } / Double(day.count))
        }
        guard let first = points.first, let last = points.last else { return nil }
        let n = Double(points.count)
        let meanX = points.reduce(0) { $0 + $1.x } / n, meanY = points.reduce(0) { $0 + $1.y } / n
        average = meanY
        let span = last.x - first.x
        guard points.count >= Self.minimumDays, span >= Double(days / 2) else { change = nil; return }
        let slope = points.reduce(0) { $0 + ($1.x - meanX) * ($1.y - meanY) } / points.reduce(0) { $0 + ($1.x - meanX) * ($1.x - meanX) }
        change = (slope * span * 10).rounded() / 10
    }
}
