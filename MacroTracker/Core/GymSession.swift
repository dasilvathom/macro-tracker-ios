import Foundation

/// Séance de musculation lue dans Hevy.
struct GymSession: Equatable, Identifiable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    var exercises: [GymExercise] = []

    var minutes: Int { Int((end.timeIntervalSince(start) / 60).rounded()) }

    /// Dépense en plus du repos. nil si le poids manque ou n'est pas plausible.
    func kcal(weightKg: Double?) -> Double? {
        guard let w = weightKg, StepCalories.weightRange.contains(w) else { return nil }
        return GymEnergy.kcal(exercises: exercises, hours: end.timeIntervalSince(start) / 3600, weightKg: w)
    }

    func classified(_ kinds: [String: ExerciseKind]) -> GymSession {
        var copy = self
        for i in copy.exercises.indices { copy.exercises[i].kind = kinds[copy.exercises[i].templateID] }
        return copy
    }
}

extension [GymSession] {
    /// Séances des `days` jours avant `today`, sans aujourd'hui, de la plus récente à la plus ancienne.
    func past(before today: String, days: Int = Journal.historyDays) -> [GymSession] {
        let first = DateKey.adding(-days, to: today)
        return filter { (first..<today).contains(DateKey.from($0.start)) }.sorted { $0.start > $1.start }
    }
}

/// Dépense estimée d'un jour, en plus du repos : marche et séances de sport.
struct DayExpense: Equatable {
    /// nil si les pas ne sont pas connus.
    let walk: Double?
    /// nil si les séances ne sont pas connues, 0 s'il n'y en a pas eu.
    let sport: Double?
    var total: Double { (walk ?? 0) + (sport ?? 0) }

    /// `walkSteps` : pas du jour, sans ceux faits pendant les séances. nil si rien ne peut être estimé.
    init?(walkSteps: Int?, sessions: [GymSession]?, weightKg: Double?, heightCm: Double?) {
        guard let w = weightKg, StepCalories.weightRange.contains(w) else { return nil }
        walk = walkSteps.flatMap { StepCalories(steps: $0, weightKg: w, heightCm: heightCm)?.kcal }
        sport = sessions.map { $0.reduce(0) { $0 + ($1.kcal(weightKg: w) ?? 0) } }
        if walk == nil && sport == nil { return nil }
    }
}

/// Réponses de `https://api.hevyapp.com/v1/workouts` et `/v1/exercise_templates`, réduites à ce que l'app utilise.
enum HevyResponse {
    static func page(from data: Data) throws -> (sessions: [GymSession], pageCount: Int) {
        let page = try JSONDecoder().decode(Page.self, from: data)
        let sessions: [GymSession] = page.workouts.compactMap { w in
            guard let start = date(w.start_time), let end = date(w.end_time), end >= start else { return nil }
            let exercises = (w.exercises ?? []).map { e in
                GymExercise(templateID: e.exercise_template_id ?? "", kind: nil, sets: (e.sets ?? []).map {
                    GymSet(weightKg: $0.weight_kg, reps: $0.reps, seconds: $0.duration_seconds, meters: $0.distance_meters)
                })
            }
            return GymSession(id: w.id, title: w.title ?? "", start: start, end: end, exercises: exercises)
        }
        return (sessions, page.page_count ?? 1)
    }

    static func kinds(from data: Data) throws -> (kinds: [String: ExerciseKind], pageCount: Int) {
        let page = try JSONDecoder().decode(TemplatePage.self, from: data)
        let pairs = page.exercise_templates.map {
            ($0.id, ExerciseKind(primary: $0.primary_muscle_group ?? "", secondary: $0.secondary_muscle_groups ?? []))
        }
        return (Dictionary(pairs, uniquingKeysWith: { $1 }), page.page_count ?? 1)
    }

    private static func date(_ text: String) -> Date? {
        let f = ISO8601DateFormatter()
        if let d = f.date(from: text) { return d }
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: text)
    }

    private struct Page: Decodable {
        let page_count: Int?
        let workouts: [Workout]
    }
    private struct Workout: Decodable {
        let id: String
        let title: String?
        let start_time: String
        let end_time: String
        let exercises: [Exercise]?
    }
    private struct Exercise: Decodable {
        let exercise_template_id: String?
        let sets: [WorkSet]?
    }
    private struct WorkSet: Decodable {
        let weight_kg: Double?
        let reps: Double?
        let duration_seconds: Double?
        let distance_meters: Double?
    }
    private struct TemplatePage: Decodable {
        let page_count: Int?
        let exercise_templates: [Template]
    }
    private struct Template: Decodable {
        let id: String
        let primary_muscle_group: String?
        let secondary_muscle_groups: [String]?
    }
}
