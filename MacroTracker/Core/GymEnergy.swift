import Foundation

/// Famille d'un exercice Hevy, déduite des muscles qu'il fait travailler.
enum ExerciseKind: String, Codable {
    /// Grands mouvements des jambes ou du corps entier : squat, soulevé de terre, presse, relevé de bassin.
    case big
    /// Mouvements du haut du corps à plusieurs articulations : développés, tirages. Sert aussi si le type est inconnu.
    case compound
    /// Un seul groupe musculaire : curl, élévation latérale, leg curl.
    case isolation
    case core
    case cardio

    /// MET d'une séance faite seulement de ces exercices, au rythme `GymEnergy.usualSetsPerHour`.
    /// Valeurs du Compendium of Physical Activities 2024, sauf `isolation`, placé entre `core` et `compound`.
    fileprivate var met: Double {
        switch self {
        case .big: return 5  // 02052, squat et soulevé de terre
        case .compound: return 3.5  // 02054, plusieurs exercices, 8 à 15 répétitions
        case .isolation: return 3
        case .core: return 2.8  // 02024, abdominaux et planche
        case .cardio: return 5
        }
    }

    init(primary: String, secondary: [String]) {
        let legs: Set = ["quadriceps", "hamstrings", "glutes"]
        // Muscles qui accompagnent un mouvement sans en faire un exercice à plusieurs articulations
        let helpers: Set = ["neck", "calves", "abductors", "adductors"]
        switch primary {
        case "cardio": self = .cardio
        case "full_body": self = .big
        case "abdominals": self = .core
        case let p where legs.contains(p) && !legs.isDisjoint(with: secondary): self = .big
        default: self = Set(secondary).subtracting(helpers).isEmpty ? .isolation : .compound
        }
    }
}

struct GymSet: Equatable {
    var weightKg: Double?
    var reps: Double?
    var seconds: Double?
    var meters: Double?
}

struct GymExercise: Equatable {
    let templateID: String
    /// nil tant que Hevy n'a pas donné les muscles de cet exercice.
    var kind: ExerciseKind?
    let sets: [GymSet]

    /// Une distance avec une durée suffit à reconnaître du cardio, même si le type est inconnu.
    var isCardio: Bool {
        kind == .cardio || (kind == nil && sets.contains { $0.meters != nil && $0.seconds != nil })
    }
}

/// Dépense d'une séance en plus du repos.
///
/// Musculation = poids × (1 × heures hors cardio + coût de chaque série) + 1 kcal par tonne soulevée.
/// - Le « 1 × heures » couvre les repos entre les séries, debout ou en marchant dans la salle.
/// - Le coût d'une série est réglé pour retrouver le MET de son type au rythme habituel : à durée égale,
///   plus de séries donnent plus de calories.
/// - 1 kcal par tonne est l'ordre de grandeur du travail de lever 1000 kg sur 50 cm.
///
/// Cardio = calculé à part sur sa durée, qui est retirée de celle de la musculation.
enum GymEnergy {
    /// Une série toutes les 2 min 45 environ, repos compris.
    static let usualSetsPerHour = 22.0
    /// Dépense entre les séries, en MET au-dessus du repos.
    static let betweenSets = 1.0
    static let kcalPerTonne = 1.0
    /// Plafond de la musculation : effort vigoureux, 6 MET (code 02050) moins le repos.
    static let maxNet = 5.0
    /// Séance sans détail exploitable : 3,5 MET moins le repos.
    static let unknownNet = 2.5
    /// Au-dessus de cette vitesse (7,2 km/h), on court.
    static let runningMetersPerMinute = 120.0

    static func kcal(exercises: [GymExercise], hours: Double, weightKg w: Double) -> Double {
        guard hours > 0 else { return 0 }
        let cardio = exercises.filter(\.isCardio)
        let strength = exercises.filter { !$0.isCardio && !$0.sets.isEmpty }

        let cardioHours = cardio.flatMap(\.sets).reduce(0) { $0 + max($1.seconds ?? 0, 0) } / 3600
        guard cardioHours > 0 || !strength.isEmpty else { return unknownNet * w * hours }
        let cardioKcal = cardio.reduce(0) { sum, e in sum + e.sets.reduce(0) { $0 + net(e.templateID, $1) } } * w
        // Un cardio plus long que la séance déborde de ses horaires : ses pas y sont déjà comptés dans la marche
        let counted = cardioHours > hours ? cardioKcal * hours / cardioHours : cardioKcal
        guard !strength.isEmpty else { return counted }

        let left = max(hours - cardioHours, 0)
        let sets = strength.reduce(0) { $0 + Double($1.sets.count) * perSet($1.kind ?? .compound) }
        let tonnes = strength.flatMap(\.sets).reduce(0) { $0 + max($1.weightKg ?? 0, 0) * max($1.reps ?? 0, 0) } / 1000
        let lifting = w * (betweenSets * left + sets) + kcalPerTonne * tonnes
        return counted + min(lifting, maxNet * w * left)
    }

    /// kcal par kg pour une série de ce type.
    private static func perSet(_ kind: ExerciseKind) -> Double { (kind.met - 1 - betweenSets) / usualSetsPerHour }

    /// kcal par kg d'un passage de cardio, en plus du repos.
    private static func net(_ id: String, _ set: GymSet) -> Double {
        guard let s = set.seconds, s > 0 else { return 0 }
        if onFoot.contains(id), let m = set.meters, m > 0 {
            // Équations de l'ACSM à plat, comme pour les pas : la course coûte le double de la marche par km
            let perKm = StepCalories.kcalPerKgPerKm * (m / (s / 60) > runningMetersPerMinute ? 2 : 1)
            return m / 1000 * perKm
        }
        return ((mets[id] ?? ExerciseKind.cardio.met) - 1) * s / 3600
    }

    /// Tapis, course, marche, randonnée, sprints : la distance suffit.
    private static let onFoot: Set = ["243710DE", "AC1BB830", "33EDD7DB", "1C34A172", "9283BABA"]

    /// MET du Compendium 2024 par exercice Hevy. Les autres comptent pour un effort modéré, 5 MET.
    private static let mets: [String: Double] = [
        "243710DE": 3.8, "33EDD7DB": 3.8,  // tapis et marche sans distance notée : 5 km/h
        "AC1BB830": 8.3,  // course sans distance notée : 8 km/h
        "D8F7F851": 6.8, "7FD2EC3E": 6.8, "43573BB8": 6.8,  // vélos
        "213AB238": 9,  // cours de vélo
        "3303376C": 5,  // elliptique
        "0222DB42": 5,  // rameur
        "4377A52B": 9.3, "4377A52C": 9.3,  // escalier
        "5D99A2FA": 6.8,  // ski
        "040BA2E3": 11,  // corde à sauter
        "023947AB": 7,  // HIIT
        "5E0DDACE": 7.3,  // aérobic
    ]
}
