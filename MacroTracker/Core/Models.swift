import Foundation

/// Les cinq valeurs suivies, dans l'ordre d'affichage.
enum MacroKey: String, CaseIterable, Codable, Identifiable {
    case kcal, prot, gluc, lip, fibr
    var id: String { rawValue }

    var name: String {
        switch self {
        case .kcal: return "Calories"
        case .prot: return "Protéines"
        case .gluc: return "Glucides"
        case .lip: return "Lipides"
        case .fibr: return "Fibres"
        }
    }

    var short: String {
        switch self {
        case .kcal: return "Kcal"
        case .prot: return "Prot."
        case .gluc: return "Gluc."
        case .lip: return "Lip."
        case .fibr: return "Fib."
        }
    }

    var unit: String { self == .kcal ? "" : "g" }
}

struct Macros: Codable, Equatable {
    var kcal: Double = 0
    var prot: Double = 0
    var gluc: Double = 0
    var lip: Double = 0
    var fibr: Double = 0

    subscript(key: MacroKey) -> Double {
        get {
            switch key {
            case .kcal: return kcal
            case .prot: return prot
            case .gluc: return gluc
            case .lip: return lip
            case .fibr: return fibr
            }
        }
        set {
            switch key {
            case .kcal: kcal = newValue
            case .prot: prot = newValue
            case .gluc: gluc = newValue
            case .lip: lip = newValue
            case .fibr: fibr = newValue
            }
        }
    }

    static func + (a: Macros, b: Macros) -> Macros {
        Macros(kcal: a.kcal + b.kcal, prot: a.prot + b.prot, gluc: a.gluc + b.gluc, lip: a.lip + b.lip, fibr: a.fibr + b.fibr)
    }
}

/// Type de jour : chacun a ses propres objectifs.
enum DayType: String, CaseIterable, Codable, Identifiable {
    case dietSport = "diet_sport"
    case dietRest = "diet_repos"
    case sport
    case rest = "repos"
    case muscleSport = "muscle_sport"
    case muscleRest = "muscle_repos"
    case dietSport2 = "diet_sport_2"
    case dietRest2 = "diet_repos_2"
    var id: String { rawValue }

    /// Nom d'origine. Celui affiché peut être changé : voir `AppSettings.label(for:)`.
    var defaultLabel: String {
        switch self {
        case .dietSport: return "Sèche sport"
        case .dietRest: return "Sèche repos"
        case .sport: return "Sport"
        case .rest: return "Repos"
        case .muscleSport: return "Muscle sport"
        case .muscleRest: return "Muscle repos"
        case .dietSport2: return "Sèche sport 2"
        case .dietRest2: return "Sèche repos 2"
        }
    }

    var defaultTargets: Macros {
        switch self {
        case .dietSport: return Macros(kcal: 1900, prot: 150, gluc: 180, lip: 60, fibr: 25)
        case .dietRest: return Macros(kcal: 1800, prot: 150, gluc: 130, lip: 60, fibr: 25)
        case .sport: return Macros(kcal: 2315, prot: 160, gluc: 250, lip: 75, fibr: 25)
        case .rest: return Macros(kcal: 2215, prot: 160, gluc: 225, lip: 75, fibr: 25)
        case .muscleSport: return Macros(kcal: 2765, prot: 156, gluc: 355, lip: 80, fibr: 35)
        case .muscleRest: return Macros(kcal: 2565, prot: 156, gluc: 305, lip: 80, fibr: 35)
        case .dietSport2: return Macros(kcal: 2205, prot: 165, gluc: 240, lip: 65, fibr: 35)
        case .dietRest2: return Macros(kcal: 2025, prot: 165, gluc: 195, lip: 65, fibr: 35)
        }
    }
}

struct Food: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var macros: Macros
}

struct Preset: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var macros: Macros

    static var defaults: [Preset] {
        [
            Preset(name: "Shaker Peanut", macros: Macros(kcal: 170, prot: 30, gluc: 2, lip: 2.5, fibr: 5.5)),
            Preset(name: "Gaufre", macros: Macros(kcal: 120, prot: 6.5, gluc: 11, lip: 6.5, fibr: 2)),
            Preset(name: "Galette choco", macros: Macros(kcal: 90, prot: 1, gluc: 14, lip: 3, fibr: 0.5)),
            Preset(name: "Galette de riz", macros: Macros(kcal: 45, prot: 0.5, gluc: 7.5, lip: 1, fibr: 0)),
            Preset(name: "Moelleux choco", macros: Macros(kcal: 100, prot: 1.5, gluc: 11, lip: 5.5, fibr: 2)),
            Preset(name: "Barre", macros: Macros(kcal: 300, prot: 17, gluc: 39, lip: 7, fibr: 3)),
            Preset(name: "Barre + Whey", macros: Macros(kcal: 380, prot: 38, gluc: 39, lip: 7, fibr: 3)),
        ]
    }
}

/// Un jour de l'historique, avec les objectifs qui s'appliquaient ce jour-là.
struct DayRecord: Codable, Equatable {
    var day: DayType
    var foods: [Food]
    var targets: Macros
    var excluded = false

    var totals: Macros { foods.reduce(Macros()) { $0 + $1.macros } }
}
