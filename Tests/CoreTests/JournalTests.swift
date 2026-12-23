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
        let t = Date(timeIntervalSince1970: 1_800_000_000)
        let hour = GymSession(start: t, end: t.addingTimeInterval(3600))
        XCTAssertEqual(hour.minutes, 60)
        XCTAssertEqual(try XCTUnwrap(hour.kcal(weightKg: 70)), 175, accuracy: 0.001)
        XCTAssertNil(hour.kcal(weightKg: nil))
        // Le chiffre de Santé passe avant l'estimation, sauf s'il vaut 0
        let measured = GymSession(start: t.addingTimeInterval(60), end: t.addingTimeInterval(3500), healthKcal: 240)
        XCTAssertEqual(measured.kcal(weightKg: nil), 240)
        XCTAssertNil(GymSession(start: t, end: t, healthKcal: 0).healthKcal)
        // Même séance écrite deux fois : une seule reste. Une autre séance plus tard est gardée.
        let evening = GymSession(start: t.addingTimeInterval(9000), end: t.addingTimeInterval(10_000))
        XCTAssertEqual(GymSession.withoutOverlaps([evening, hour, measured]), [measured, evening])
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
