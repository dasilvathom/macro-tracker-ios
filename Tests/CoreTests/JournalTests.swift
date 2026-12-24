import XCTest
@testable import MacroCore

final class JournalTests: XCTestCase {
    private let meal = Macros(kcal: 300, prot: 17, gluc: 39, lip: 7, fibr: 3)

    func testTotauxDuJour() {
        var j = Journal(today: "2026-12-22")
        j.add(name: "Barre", macros: meal)
        j.add(name: "Barre", macros: meal)
        XCTAssertEqual(j.totals, Macros(kcal: 600, prot: 34, gluc: 78, lip: 14, fibr: 6))
        j.remove(j.foods[0].id)
        XCTAssertEqual(j.totals, meal)
    }

    func testNouveauJourArchiveLePrecedent() {
        var j = Journal(today: "2026-12-31")
        j.setDay(.sport)
        j.add(name: "Barre", macros: meal)
        XCTAssertFalse(j.rollOver(to: "2026-12-31"))
        XCTAssertTrue(j.rollOver(to: "2027-01-01"))
        XCTAssertTrue(j.foods.isEmpty)
        XCTAssertEqual(j.day, .sport)
        XCTAssertEqual(j.pastDays, ["2026-12-31"])
        XCTAssertEqual(j.history["2026-12-31"]?.targets, DayType.sport.defaultTargets)
    }

    func testOnNeGardeQueSeptJours() {
        var j = Journal(today: "2026-12-01")
        for d in 1...12 {
            j.rollOver(to: String(format: "2026-12-%02d", d))
            j.add(name: "Barre", macros: meal)
        }
        XCTAssertEqual(j.pastDays.count, 7)
        XCTAssertEqual(j.pastDays.last, "2026-12-05")
    }

    func testMoyenneSansLesJoursExclus() {
        var j = Journal(today: "2026-12-20")
        j.add(name: "A", macros: Macros(kcal: 1000))
        j.rollOver(to: "2026-12-21")
        j.add(name: "B", macros: Macros(kcal: 2000))
        j.rollOver(to: "2026-12-22")
        j.add(name: "Aujourd'hui", macros: Macros(kcal: 9999))
        XCTAssertEqual(j.average?.eaten.kcal, 1500)
        j.setExcluded(true, "2026-12-20")
        XCTAssertEqual(j.average?.eaten.kcal, 2000)
        XCTAssertEqual(j.average?.days, 1)
        j.setExcluded(true, "2026-12-21")
        XCTAssertNil(j.average)
    }

    func testIlResteToujoursUnTypeDeJour() {
        var j = Journal(today: "2026-12-22")
        j.setVisible(false, .dietSport)
        XCTAssertEqual(j.day, .dietRest)
        j.setVisible(false, .dietRest)
        XCTAssertEqual(j.day, .sport)
        DayType.allCases.forEach { j.setVisible(false, $0) }
        XCTAssertEqual(j.settings.visibleDays, [.dietRest2])
        XCTAssertEqual(j.day, .dietRest2)
    }

    func testRenommerUnObjectif() throws {
        var j = Journal(today: "2026-12-22")
        let targets = j.targets
        j.rename(.dietSport, to: " Sèche muscu ")
        XCTAssertEqual(j.settings.label(for: .dietSport), "Sèche muscu")
        XCTAssertEqual(j.settings.label(for: .sport), "Sport")
        XCTAssertEqual(j.targets, targets)
        XCTAssertEqual(try JSONDecoder().decode(Journal.self, from: JSONEncoder().encode(j)), j)
        // Champ vidé : le nom d'origine revient
        j.rename(.dietSport, to: " ")
        XCTAssertEqual(j.settings.label(for: .dietSport), "Sèche sport")
    }

    func testSupprimerUnObjectif() throws {
        var j = Journal(today: "2026-12-22")
        j.add(name: "Barre", macros: meal)
        j.rollOver(to: "2026-12-23")
        j.add(name: "Barre", macros: meal)
        // Celui du jour : on passe au premier restant, le jour passé garde le sien
        j.deleteDay(.dietSport)
        XCTAssertFalse(j.settings.days.contains(.dietSport))
        XCTAssertEqual(j.day, .dietRest)
        XCTAssertEqual(j.history["2026-12-23"]?.targets, DayType.dietRest.defaultTargets)
        XCTAssertEqual(j.history["2026-12-22"]?.day, .dietSport)
        XCTAssertEqual(j.history["2026-12-22"]?.targets, DayType.dietSport.defaultTargets)
        XCTAssertEqual(try JSONDecoder().decode(Journal.self, from: JSONEncoder().encode(j)), j)
        // Un autre : le jour ne change pas
        j.deleteDay(.sport)
        XCTAssertEqual(j.day, .dietRest)
        // Seul affiché : un objectif masqué revient
        DayType.allCases.filter { $0 != .dietRest }.forEach { j.setVisible(false, $0) }
        j.deleteDay(.dietRest)
        XCTAssertEqual(j.settings.visibleDays, [.rest])
        XCTAssertEqual(j.day, .rest)
        // Le dernier ne peut pas être supprimé
        DayType.allCases.forEach { j.deleteDay($0) }
        XCTAssertEqual(j.settings.days, [.dietRest2])
        XCTAssertEqual(j.day, .dietRest2)
        XCTAssertEqual(j.settings.visibleDays, [.dietRest2])
    }

    /// Un journal enregistré avant les quatre nouveaux objectifs garde son jour, ses aliments et ses valeurs.
    func testNouveauxObjectifsSansToucherAuxAnciens() throws {
        let old = """
        {"date":"2026-12-22","day":"sport","foods":[],"history":{},
         "settings":{"targets":{"diet_sport":{"kcal":1950,"prot":151,"gluc":181,"lip":61,"fibr":26}},"hiddenDays":["repos"],"presets":[]}}
        """
        let j = try JSONDecoder().decode(Journal.self, from: Data(old.utf8))
        XCTAssertEqual(j.day, .sport)
        XCTAssertEqual(j.settings.targets(for: .dietSport), Macros(kcal: 1950, prot: 151, gluc: 181, lip: 61, fibr: 26))
        XCTAssertEqual(j.settings.visibleDays, [.dietSport, .dietRest, .sport, .muscleSport, .muscleRest, .dietSport2, .dietRest2])
        XCTAssertEqual(j.settings.targets(for: .muscleSport), Macros(kcal: 2765, prot: 156, gluc: 355, lip: 80, fibr: 35))
        XCTAssertEqual(j.settings.targets(for: .muscleRest), Macros(kcal: 2565, prot: 156, gluc: 305, lip: 80, fibr: 35))
        XCTAssertEqual(j.settings.targets(for: .dietSport2), Macros(kcal: 2205, prot: 165, gluc: 240, lip: 65, fibr: 35))
        XCTAssertEqual(j.settings.targets(for: .dietRest2), Macros(kcal: 2025, prot: 165, gluc: 195, lip: 65, fibr: 35))
    }

    func testChangerUnObjectifMetAJourLeJourEnCours() {
        var j = Journal(today: "2026-12-22")
        j.add(name: "Barre", macros: meal)
        j.setTarget(170, .prot, for: .dietSport)
        XCTAssertEqual(j.targets.prot, 170)
        XCTAssertEqual(j.history["2026-12-22"]?.targets.prot, 170)
    }

    func testRaccourcis() {
        var j = Journal(today: "2026-12-22")
        let first = j.settings.presets[0], second = j.settings.presets[1]
        j.movePreset(first.id, by: -1)
        XCTAssertEqual(j.settings.presets[0], first)
        j.movePreset(first.id, by: 1)
        XCTAssertEqual(j.settings.presets.prefix(2).map(\.id), [second.id, first.id])
        j.deletePreset(first.id)
        XCTAssertEqual(j.settings.presets.count, Preset.defaults.count - 1)
    }

    func testEnregistrementEtRelecture() throws {
        var j = Journal(today: "2026-12-22")
        j.add(name: "Barre", macros: meal)
        j.setBody(weightKg: 70, heightCm: 175)
        j.setProfile(sex: .female, birthYear: 1986)
        j.setPhase(.bulk)
        XCTAssertEqual(try JSONDecoder().decode(Journal.self, from: JSONEncoder().encode(j)), j)
        // Réglages d'une version plus ancienne, sans les champs récents
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8)).presets.count, Preset.defaults.count)
    }

    func testPoidsEtTailleDeSante() throws {
        var j = Journal(today: "2026-12-22")
        j.applyHealth(BodyMeasures(weightKg: 72.44, heightCm: 175))
        XCTAssertEqual(j.settings.weightKg, 72.4)
        XCTAssertEqual(j.settings.heightCm, 175)
        // Santé change : on suit. Santé ne donne rien : on garde.
        j.applyHealth(BodyMeasures(weightKg: 71))
        XCTAssertEqual(j.settings.weightKg, 71)
        XCTAssertEqual(j.settings.heightCm, 175)
        // Poids corrigé à la main : gardé, mais la taille continue de suivre Santé
        let health = BodyMeasures(weightKg: 71, heightCm: 175)
        j.setBody(weightKg: 70, heightCm: 175, health: health)
        j.applyHealth(BodyMeasures(weightKg: 73, heightCm: 176))
        XCTAssertEqual(j.settings.weightKg, 70)
        XCTAssertEqual(j.settings.heightCm, 176)
        XCTAssertEqual(try JSONDecoder().decode(Journal.self, from: JSONEncoder().encode(j)), j)
        // Valeur de Santé reprise dans le formulaire : le suivi recommence
        j.setBody(weightKg: 73, heightCm: 176, health: BodyMeasures(weightKg: 73, heightCm: 176))
        j.applyHealth(BodyMeasures(weightKg: 74))
        XCTAssertEqual(j.settings.weightKg, 74)
        // Saisi parce que Santé était vide : Santé prend le relais dès qu'elle a une mesure
        j.setBody(weightKg: 80, heightCm: 180)
        j.applyHealth(BodyMeasures(weightKg: 79))
        XCTAssertEqual(j.settings.weightKg, 79)
        XCTAssertNil(BodyMeasures(weightKg: 5, heightCm: 1.75).weightKg)
        XCTAssertNil(BodyMeasures(weightKg: 5, heightCm: 1.75).heightCm)
    }

    func testSeanceHevy() throws {
        let json = """
        {"page":1,"page_count":4,"workouts":[
          {"id":"a","title":"Dos","start_time":"2026-01-05T12:00:00+00:00","end_time":"2026-01-05T13:00:00+00:00",
           "exercises":[{"title":"Tirage","exercise_template_id":"T","sets":[{"weight_kg":50,"reps":12},{"weight_kg":32.5,"reps":10}]},
                        {"title":"Planche","exercise_template_id":"P","sets":[{"weight_kg":null,"reps":null,"duration_seconds":60}]}]},
          {"id":"b","title":null,"start_time":"2026-01-04T12:00:00.500Z","end_time":"2026-01-04T12:30:00.500Z","exercises":[]},
          {"id":"c","title":"Date illisible","start_time":"hier","end_time":"hier"}]}
        """
        let page = try HevyResponse.page(from: Data(json.utf8))
        let all = page.sessions
        XCTAssertEqual(page.pageCount, 4)
        XCTAssertEqual(all.map(\.id), ["a", "b"])
        XCTAssertEqual(all[0].minutes, 60)
        XCTAssertEqual(all[0].exercises.map(\.templateID), ["T", "P"])
        XCTAssertEqual(all[0].exercises[0].sets, [GymSet(weightKg: 50, reps: 12), GymSet(weightKg: 32.5, reps: 10)])
        XCTAssertEqual(all[0].exercises[1].sets, [GymSet(seconds: 60)])
        XCTAssertEqual(try XCTUnwrap(all[1].kcal(weightKg: 70)), 87.5, accuracy: 0.001)
        XCTAssertNil(all[0].kcal(weightKg: nil))
        XCTAssertThrowsError(try HevyResponse.page(from: Data("{}".utf8)))
    }

    func testTypesDExercices() throws {
        let json = """
        {"page":1,"page_count":5,"exercise_templates":[
          {"id":"squat","primary_muscle_group":"quadriceps","secondary_muscle_groups":["hamstrings","glutes"]},
          {"id":"burpee","primary_muscle_group":"full_body","secondary_muscle_groups":[]},
          {"id":"couche","primary_muscle_group":"chest","secondary_muscle_groups":["triceps","shoulders"]},
          {"id":"curl","primary_muscle_group":"biceps","secondary_muscle_groups":[]},
          {"id":"legcurl","primary_muscle_group":"hamstrings","secondary_muscle_groups":["calves"]},
          {"id":"shrug","primary_muscle_group":"traps","secondary_muscle_groups":["neck"]},
          {"id":"planche","primary_muscle_group":"abdominals"},
          {"id":"tapis","primary_muscle_group":"cardio","secondary_muscle_groups":[]}]}
        """
        let page = try HevyResponse.kinds(from: Data(json.utf8))
        XCTAssertEqual(page.pageCount, 5)
        XCTAssertEqual(page.kinds, ["squat": .big, "burpee": .big, "couche": .compound, "curl": .isolation,
                                    "legcurl": .isolation, "shrug": .isolation, "planche": .core, "tapis": .cardio])
    }

    func testCaloriesDeSeance() {
        func ex(_ kind: ExerciseKind?, _ n: Int, _ set: GymSet = GymSet(reps: 10), id: String = "x") -> GymExercise {
            GymExercise(templateID: id, kind: kind, sets: Array(repeating: set, count: n))
        }
        func kcal(_ e: [GymExercise], hours: Double = 1) -> Double { GymEnergy.kcal(exercises: e, hours: hours, weightKg: 70) }

        // Au rythme habituel, on retrouve les MET de référence moins le repos
        XCTAssertEqual(kcal([ex(.compound, 22)]), 2.5 * 70, accuracy: 0.001)
        XCTAssertEqual(kcal([ex(.big, 22)]), 4 * 70, accuracy: 0.001)
        XCTAssertEqual(kcal([ex(nil, 22)]), kcal([ex(.compound, 22)]))
        XCTAssertEqual(kcal([]), 2.5 * 70)
        // Type, rythme, charge
        XCTAssertGreaterThan(kcal([ex(.compound, 20)]), kcal([ex(.isolation, 20)]))
        XCTAssertGreaterThan(kcal([ex(.isolation, 20)]), kcal([ex(.core, 20)]))
        XCTAssertGreaterThan(kcal([ex(.compound, 25)]), kcal([ex(.compound, 15)]))
        XCTAssertEqual(kcal([ex(.compound, 10, GymSet(weightKg: 50, reps: 10))]) - kcal([ex(.compound, 10)]), 5, accuracy: 0.001)
        XCTAssertEqual(kcal([ex(.big, 60)]), 5 * 70, accuracy: 0.001)

        // Cardio à part : 10 min de tapis à 7,8 km/h, puis à 4,8 km/h, comptées comme les pas
        let run = ex(.cardio, 1, GymSet(seconds: 600, meters: 1300), id: "243710DE")
        let walk = ex(.cardio, 1, GymSet(seconds: 600, meters: 800), id: "243710DE")
        XCTAssertEqual(kcal([run], hours: 0.5), 1.3 * 70, accuracy: 0.001)
        XCTAssertEqual(kcal([walk], hours: 0.5), 0.4 * 70, accuracy: 0.001)
        XCTAssertEqual(kcal([ex(nil, 1, GymSet(seconds: 600, meters: 1300), id: "243710DE")], hours: 0.5), 1.3 * 70, accuracy: 0.001)
        // Sa durée est retirée de celle de la musculation
        XCTAssertEqual(kcal([ex(.compound, 11), run], hours: 0.5 + 1.0 / 6), kcal([ex(.compound, 11)], hours: 0.5) + 91, accuracy: 0.001)
        // Vélo sans distance : MET × durée. Plus long que la séance : limité à ses horaires
        let bike = ex(.cardio, 1, GymSet(seconds: 1800), id: "D8F7F851")
        XCTAssertEqual(kcal([bike]), 5.8 * 70 / 2, accuracy: 0.001)
        XCTAssertEqual(kcal([bike], hours: 0.25), 5.8 * 70 / 4, accuracy: 0.001)
        XCTAssertEqual(kcal([ex(.cardio, 1, GymSet())]), 2.5 * 70)
    }

    func testMemeDepenseSurTousLesEcrans() throws {
        let start = try XCTUnwrap(DateKey.date("2026-01-20"))
        let s = GymSession(id: "a", title: "", start: start, end: start.addingTimeInterval(3000), exercises: [
            GymExercise(templateID: "squat", kind: nil, sets: Array(repeating: GymSet(weightKg: 80, reps: 10), count: 12)),
        ]).classified(["squat": .big])
        XCTAssertEqual(s.exercises[0].kind, .big)
        let card = try XCTUnwrap(s.kcal(weightKg: 70))
        XCTAssertEqual(DayExpense(walkSteps: nil, sessions: [s], weightKg: 70, heightCm: 175)?.sport, card)
        let a = try XCTUnwrap(Activity(before: "2026-01-21", walk: ["2026-01-20": 0], sessions: [s], weightKg: 70, heightCm: 175))
        XCTAssertEqual(a.kcal, card / 30, accuracy: 0.001)
    }

    func testSeancesDesSeptJoursPasses() throws {
        func session(_ key: String) throws -> GymSession {
            let d = try XCTUnwrap(DateKey.date(key))
            return GymSession(id: key, title: "", start: d, end: d.addingTimeInterval(3600))
        }
        // Aujourd'hui (le 10) et le huitième jour (le 2) sont laissés de côté
        let all = try ["2026-01-02", "2026-01-03", "2026-01-09", "2026-01-10"].map(session)
        XCTAssertEqual(all.past(before: "2026-01-10").map(\.id), ["2026-01-09", "2026-01-03"])
    }

    func testDepensesDUnJour() throws {
        let start = Date(timeIntervalSince1970: 0)
        let session = GymSession(id: "a", title: "", start: start, end: start.addingTimeInterval(3600))
        let both = try XCTUnwrap(DayExpense(walkSteps: 10_000, sessions: [session], weightKg: 70, heightCm: 175))
        XCTAssertEqual(try XCTUnwrap(both.walk), 253.575, accuracy: 0.001)
        XCTAssertEqual(both.sport, 175)
        XCTAssertEqual(both.total, 428.575, accuracy: 0.001)
        // Un jour de repos compte pour 0, une donnée inconnue reste inconnue
        XCTAssertEqual(DayExpense(walkSteps: nil, sessions: [], weightKg: 70, heightCm: 175)?.total, 0)
        XCTAssertNil(DayExpense(walkSteps: 10_000, sessions: nil, weightKg: 70, heightCm: 175)?.sport)
        XCTAssertNil(DayExpense(walkSteps: nil, sessions: nil, weightKg: 70, heightCm: 175))
        XCTAssertNil(DayExpense(walkSteps: 10_000, sessions: [session], weightKg: nil, heightCm: 175))
    }

    func testDepenseDeBase() throws {
        let start = try XCTUnwrap(DateKey.date("2026-01-20"))
        func session(_ d: Date) -> GymSession { GymSession(id: "\(d)", title: "", start: d, end: d.addingTimeInterval(3600)) }
        // 15 séances d'une heure en 30 jours, plus une aujourd'hui et une trop ancienne, laissées de côté
        let sessions = (0...14).map { session(start.addingTimeInterval(-Double($0) * 86400)) }
            + [try XCTUnwrap(DateKey.date("2026-01-31")), try XCTUnwrap(DateKey.date("2025-12-31"))].map(session)
        // Un jour inconnu ne compte pas pour 0 ; aujourd'hui et les jours trop anciens sont ignorés
        let walk = ["2026-01-30": 12_000, "2026-01-01": 8_000, "2026-01-31": 90_000, "2025-12-31": 90_000]
        let a = try XCTUnwrap(Activity(before: "2026-01-31", walk: walk, sessions: sessions, weightKg: 70, heightCm: 175))
        XCTAssertEqual(a.stepDays, 2)
        XCTAssertEqual(a.steps, 10_000)
        XCTAssertEqual(a.sessionsPerWeek, 3.5)
        XCTAssertEqual(a.kcal, 253.575 + 87.5, accuracy: 0.001)

        func energy(_ year: Int?, _ sex: Sex?) -> DailyEnergy? {
            DailyEnergy(weightKg: 70, heightCm: 175, birthYear: year, sex: sex, today: "2026-01-31", activity: a)
        }
        let e = try XCTUnwrap(energy(1986, .male))
        XCTAssertEqual(e.basal, 1598.75)
        XCTAssertEqual(e.total, 1598.75 * 1.4 + 341.075, accuracy: 0.001)
        XCTAssertEqual(energy(1986, .female)?.basal, 1432.75)
        // Aujourd'hui : la base et l'activité du jour, sans la moyenne des 30 jours
        let none = try XCTUnwrap(DayExpense(walkSteps: 0, sessions: [], weightKg: 70, heightCm: 175))
        XCTAssertEqual(DailyEnergy.day(basal: e.basal, none), 2238.25, accuracy: 0.001)
        let done = try XCTUnwrap(DayExpense(walkSteps: 10_000, sessions: [sessions[0]], weightKg: 70, heightCm: 175))
        XCTAssertEqual(DailyEnergy.day(basal: e.basal, done), 2238.25 + 253.575 + 175, accuracy: 0.001)
        XCTAssertEqual(DailyEnergy.balance(eaten: 2000, spent: 2666.8), -667)
        XCTAssertEqual(DailyEnergy.balance(eaten: 3000, spent: 2666.8), 333)
        XCTAssertNil(energy(nil, .male))
        XCTAssertNil(energy(1986, nil))
        XCTAssertNil(energy(86, .male))
        XCTAssertNil(Activity(before: "2026-01-31", walk: [:], sessions: sessions, weightKg: 70, heightCm: 175))
    }

    func testSecheOuPriseDeMasse() throws {
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8)).phase, .cut)
        XCTAssertTrue(Phase.cut.isGood(-300))
        XCTAssertFalse(Phase.cut.isGood(300))
        XCTAssertTrue(Phase.bulk.isGood(300))
        XCTAssertFalse(Phase.bulk.isGood(-300))
        // Les objectifs et le type de jour ne bougent pas
        var j = Journal(today: "2026-12-22")
        let before = (j.targets, j.day)
        j.setPhase(.bulk)
        XCTAssertEqual(j.targets, before.0)
        XCTAssertEqual(j.day, before.1)
    }

    func testPoidsMoyenEtTendance() throws {
        func trend(_ all: [(String, Double)], _ days: Int, until today: String = "2026-01-31") throws -> WeightTrend? {
            WeightTrend(try all.map { WeighIn(date: try XCTUnwrap(DateKey.date($0.0)), kg: $0.1) }, days: days, until: today)
        }
        // Deux pesées le même jour comptent pour un seul jour ; le 7e jour (le 25) compte, le 8e (le 24) non
        let all = [("2026-01-31", 70.0), ("2026-01-31", 72), ("2026-01-25", 73), ("2026-01-24", 78), ("2026-01-02", 78), ("2026-01-01", 200), ("2026-01-30", 5)]
        XCTAssertEqual(try XCTUnwrap(trend(all, 7)).average, 72, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(trend(all, 30)).average, 75, accuracy: 0.001)
        XCTAssertNil(try trend(all, 7, until: "2026-03-15"))
        XCTAssertNil(try trend([], 30))
        // Deux jours seulement sur 7 jours : pas de tendance
        XCTAssertNil(try trend(all, 7)?.change)

        // Baisse régulière de 0,1 kg par jour, du 25 au 31
        let down = (25...31).map { ("2026-01-\($0)", 72 - Double($0 - 25) * 0.1) }
        XCTAssertEqual(try trend(down, 7)?.change, -0.6)
        XCTAssertEqual(try trend(down, 7)?.direction, .down)
        // Ces 7 jours ne disent rien des 30
        XCTAssertNil(try trend(down, 30)?.change)
        // La dernière pesée, inhabituelle, ne donne pas +2 kg
        let spike = (25...30).map { ("2026-01-\($0)", 70.0) } + [("2026-01-31", 72)]
        XCTAssertEqual(try trend(spike, 7)?.change, 1.3)
        XCTAssertEqual(try trend(spike, 7)?.direction, .up)
        XCTAssertEqual(try trend([("2026-01-26", 70), ("2026-01-28", 70.4), ("2026-01-31", 70.1)], 7)?.direction, .stable)
    }

    func testLesSeptJoursPassesMemeVides() {
        let j = Journal(today: "2026-01-03")
        XCTAssertEqual(j.pastDays, [])
        XCTAssertEqual(j.lastDays, ["2026-01-02", "2026-01-01", "2025-12-31", "2025-12-30", "2025-12-29", "2025-12-28", "2025-12-27"])
    }

    func testDates() {
        XCTAssertEqual(DateKey.adding(-7, to: "2027-01-03"), "2026-12-27")
        XCTAssertEqual(DateKey.adding(1, to: "2028-02-28"), "2028-02-29")
        XCTAssertEqual(DateKey.adding(1, to: "2027-03-28"), "2027-03-29")
    }

    func testNombres() {
        XCTAssertEqual(Format.number("4,5"), 4.5)
        XCTAssertNil(Format.number(""))
        XCTAssertNil(Format.number("-3"))
        XCTAssertEqual(Format.value(4.55), "4,6")
        XCTAssertEqual(Format.value(12), "12")
        XCTAssertEqual(Format.roundToHalf(4.3), 4.5)
    }

    func testCaloriesDesPas() throws {
        // 10 000 pas, 70 kg, 175 cm : 7,245 km, puis 7,245 x 70 x 0,5
        let c = try XCTUnwrap(StepCalories(steps: 10_000, weightKg: 70, heightCm: 175))
        XCTAssertEqual(c.km, 7.245, accuracy: 0.001)
        XCTAssertEqual(c.kcal, 253.6, accuracy: 0.1)
        XCTAssertNil(StepCalories(steps: 100, weightKg: nil, heightCm: 175))
        XCTAssertNil(StepCalories(steps: 100, weightKg: 70, heightCm: 1.75))
    }
}
