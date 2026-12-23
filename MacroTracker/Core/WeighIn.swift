import Foundation

/// Une pesée enregistrée dans Santé.
struct WeighIn: Equatable {
    let date: Date
    let kg: Double
}

extension [WeighIn] {
    /// Poids moyen sur les `days` derniers jours, aujourd'hui compris. nil sans pesée plausible sur la période.
    /// Chaque jour pesé compte autant, même avec plusieurs pesées.
    func average(days: Int, until today: String) -> Double? {
        let first = DateKey.adding(1 - days, to: today)
        let kept = filter { StepCalories.weightRange.contains($0.kg) && (first...today).contains(DateKey.from($0.date)) }
        let daily = Dictionary(grouping: kept) { DateKey.from($0.date) }.values
            .map { day in day.reduce(0) { $0 + $1.kg } / Double(day.count) }
        return daily.isEmpty ? nil : daily.reduce(0, +) / Double(daily.count)
    }
}
