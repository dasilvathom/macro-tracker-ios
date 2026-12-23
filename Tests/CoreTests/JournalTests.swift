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
        j.setVisible(false, .sport)
        j.setVisible(false, .rest)
        XCTAssertEqual(j.settings.visibleDays, [.rest])
        XCTAssertEqual(j.day, .rest)
    }

    func testChangerUnObjectifMetAJourLeJourEnCours() {
        var j = Journal(today: "2026-12-22")
        j.add(name: "Barre", macros: meal)
        j.setTarget(170, .prot, for: .dietSport)
        XCTAssertEqual(j.targets.prot, 170)
        XCTAssertEqual(j.history["2026-12-22"]?.targets.prot, 170)
        j.resetTargets()
        XCTAssertEqual(j.targets, DayType.dietSport.defaultTargets)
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
           "exercises":[{"title":"Tirage","sets":[{"weight_kg":50,"reps":12},{"weight_kg":32.5,"reps":10}]},
                        {"title":"Planche","sets":[{"weight_kg":null,"reps":null,"duration_seconds":60}]}]},
          {"id":"b","title":null,"start_time":"2026-01-04T12:00:00.500Z","end_time":"2026-01-04T12:30:00.500Z","exercises":[]},
          {"id":"c","title":"Date illisible","start_time":"hier","end_time":"hier"}]}
        """
        let page = try HevyResponse.page(from: Data(json.utf8))
        let all = page.sessions
        XCTAssertEqual(page.pageCount, 4)
        XCTAssertEqual(all.map(\.id), ["a", "b"])
        XCTAssertEqual(all[0].minutes, 60)
        XCTAssertEqual(all[0].sets, 3)
        XCTAssertEqual(all[0].volumeKg, 925)
        XCTAssertEqual(try XCTUnwrap(all[0].kcal(weightKg: 70)), 175, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(all[1].kcal(weightKg: 70)), 87.5, accuracy: 0.001)
        XCTAssertNil(all[0].kcal(weightKg: nil))
        XCTAssertThrowsError(try HevyResponse.page(from: Data("{}".utf8)))
    }

    func testSeancesDesSeptJoursPasses() throws {
        func session(_ key: String) throws -> GymSession {
            let d = try XCTUnwrap(DateKey.date(key))
            return GymSession(id: key, title: "", start: d, end: d.addingTimeInterval(3600), sets: 0, volumeKg: 0)
        }
        // Aujourd'hui (le 10) et le huitième jour (le 2) sont laissés de côté
        let all = try ["2026-01-02", "2026-01-03", "2026-01-09", "2026-01-10"].map(session)
        XCTAssertEqual(all.past(before: "2026-01-10").map(\.id), ["2026-01-09", "2026-01-03"])
    }

    func testDepensesDUnJour() throws {
        let start = Date(timeIntervalSince1970: 0)
        let session = GymSession(id: "a", title: "", start: start, end: start.addingTimeInterval(3600), sets: 0, volumeKg: 0)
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
        func session(_ d: Date) -> GymSession { GymSession(id: "\(d)", title: "", start: d, end: d.addingTimeInterval(3600), sets: 0, volumeKg: 0) }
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
        XCTAssertNil(energy(nil, .male))
        XCTAssertNil(energy(1986, nil))
        XCTAssertNil(energy(86, .male))
        XCTAssertNil(Activity(before: "2026-01-31", walk: [:], sessions: sessions, weightKg: 70, heightCm: 175))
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
