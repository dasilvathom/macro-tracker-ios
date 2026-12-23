import Foundation

/// Séance de musculation lue dans Hevy.
struct GymSession: Equatable, Identifiable {
    /// MET d'une séance de musculation à plusieurs exercices, 8 à 15 répétitions
    /// (Compendium of Physical Activities 2024, code 02054).
    static let met = 3.5

    let id: String
    let title: String
    let start: Date
    let end: Date
    let sets: Int
    /// Somme de charge × répétitions, en kg.
    let volumeKg: Double

    var minutes: Int { Int((end.timeIntervalSince(start) / 60).rounded()) }

    /// Dépense en plus du repos : (MET - 1) × poids × heures, car 1 MET correspond au repos.
    func kcal(weightKg: Double?) -> Double? {
        guard let w = weightKg, StepCalories.weightRange.contains(w) else { return nil }
        return (Self.met - 1) * w * end.timeIntervalSince(start) / 3600
    }
}

/// Réponse de `GET https://api.hevyapp.com/v1/workouts`, réduite à ce que l'app utilise.
enum HevyResponse {
    static func sessions(from data: Data) throws -> [GymSession] {
        try JSONDecoder().decode(Page.self, from: data).workouts.compactMap { w in
            guard let start = date(w.start_time), let end = date(w.end_time), end >= start else { return nil }
            let sets = (w.exercises ?? []).flatMap { $0.sets ?? [] }
            return GymSession(
                id: w.id,
                title: w.title ?? "",
                start: start,
                end: end,
                sets: sets.count,
                volumeKg: sets.reduce(0) { $0 + ($1.weight_kg ?? 0) * ($1.reps ?? 0) }
            )
        }
    }

    private static func date(_ text: String) -> Date? {
        let f = ISO8601DateFormatter()
        if let d = f.date(from: text) { return d }
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: text)
    }

    private struct Page: Decodable { let workouts: [Workout] }
    private struct Workout: Decodable {
        let id: String
        let title: String?
        let start_time: String
        let end_time: String
        let exercises: [Exercise]?
    }
    private struct Exercise: Decodable { let sets: [WorkSet]? }
    private struct WorkSet: Decodable {
        let weight_kg: Double?
        let reps: Double?
    }
}
