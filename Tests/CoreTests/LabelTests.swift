import XCTest
@testable import MacroCore

final class LabelTests: XCTestCase {
    private func values(_ text: String) -> LabelValues { LabelParser.combine([LabelParser.parse(text)]) }

    /// Un tableau fait de morceaux de texte séparés : libellés à gauche, valeurs à droite.
    private func table(_ rows: [(String, String)], shift: Double = 0) -> [TextLine] {
        func line(_ s: String, _ x: Double, _ y: Double) -> TextLine {
            var left = x
            return TextLine(words: s.split(separator: " ").map {
                let w = Double($0.count) * 12
                defer { left += w + 8 }
                return TextWord(text: String($0), x0: left, y0: y, x1: left + w, y1: y + 24)
            })
        }
        return rows.enumerated().flatMap { i, r in
            [line(r.0, 0, Double(i) * 40), line(r.1, 500, Double(i) * 40 + shift)]
        }
    }

    private let yogurt = [
        ("Énergie", "641 kJ / 153 kcal"), ("Matières grasses", "4,3 g"), ("dont acides gras saturés", "2,8 g"),
        ("Glucides", "22 g"), ("dont sucres", "21 g"), ("Protéines", "8,0 g"), ("Sel", "0,09 g"),
    ]

    func testTableauFrancais() {
        let v = values("""
        Valeurs nutritionnelles pour 100 g
        Énergie 1 559 kJ / 371 kcal
        Matières grasses 7,0 g
        dont acides gras saturés 1,2 g
        Glucides 58,7 g
        dont sucres 1,1 g
        Fibres alimentaires 10 g
        Protéines 13,5 g
        """)
        XCTAssertEqual(v, LabelValues(kcal: 371, prot: 13.5, gluc: 58.7, lip: 7, fibr: 10))
    }

    func testTableauAnglais() {
        let v = values("Energy 180kJ / 43kcal\nFat 0.2 g\nof which saturates 0.1 g\nCarbohydrate 4 g\nof which sugars 4 g\nProtein 6 g")
        XCTAssertEqual(v, LabelValues(kcal: 43, prot: 6, gluc: 4, lip: 0.2, fibr: nil))
    }

    func testMorceauxAlignes() {
        let r = LabelLayout.readings(table(yogurt))
        XCTAssertEqual(LabelParser.combine(r), LabelValues(kcal: 153, prot: 8, gluc: 22, lip: 4.3, fibr: nil))
    }

    func testValeursDecaleesNePrennentPasDontSucres() {
        let r = LabelLayout.readings(table(yogurt, shift: 30)) + LabelLayout.readings(table(yogurt, shift: 30))
        XCTAssertEqual(LabelParser.combine(r).gluc, 22)
        XCTAssertEqual(LabelParser.combine(r).lip, 4.3)
    }

    func testCaloriesAbsentesRecalculees() {
        XCTAssertEqual(values("Matières grasses 10 g\nGlucides 20 g\nProtéines 5 g").kcal, 190)
    }

    func testPortionRameneeA100g() throws {
        let r = LabelParser.parse("Par biscuit (15 g)\nÉnergie 314 kJ / 75 kcal\nMatières grasses 3,5 g\nGlucides 10 g\nProtéines 1 g")
        let l = try XCTUnwrap(LabelResult(readings: [r]))
        XCTAssertEqual(l.portion, Portion(name: "biscuit", grams: 15))
        XCTAssertTrue(l.convertedFromPortion)
        XCTAssertEqual(l.per100.kcal, 500)
        XCTAssertEqual(l.macros(grams: 15).kcal, 75)
    }

    func testColonnePour100gEnDeuxieme() {
        func at(_ s: String, _ x: Double, _ y: Double) -> TextLine {
            TextLine(words: [TextWord(text: s, x0: x, y0: y, x1: x + 60, y1: y + 24)])
        }
        let rows = [("Énergie", "132kcal", "440kcal"), ("Lipides", "4,2g", "14g"), ("Glucides", "20g", "68g"), ("Protéines", "2,4g", "8,1g")]
        let lines = [at("30g", 300, 0), at("100g", 500, 0)] + rows.enumerated().flatMap { i, r in
            [at(r.0, 0, Double(i + 1) * 40), at(r.1, 300, Double(i + 1) * 40), at(r.2, 500, Double(i + 1) * 40)]
        }
        XCTAssertEqual(LabelParser.combine(LabelLayout.readings(lines)), LabelValues(kcal: 440, prot: 8.1, gluc: 68, lip: 14, fibr: nil))
    }

    func testIngredientsIgnores() {
        let v = values("Ingrédients : matières grasses 12 %, fibres de blé 2 %, protéines de lait 4 %\nÉnergie 1845 kJ / 440 kcal\nLipides 14 g\nGlucides 68 g\nFibres 3,8 g\nProtéines 8,1 g")
        XCTAssertEqual(v, LabelValues(kcal: 440, prot: 8.1, gluc: 68, lip: 14, fibr: 3.8))
    }

    func testValeursEnUnePhrase() {
        let v = values("Pour 100 g : Énergie 1845 kJ / 440 kcal ; Matières grasses 14 g, dont acides gras\nsaturés 6,2 g ; Glucides 68 g, dont sucres 27 g ; Fibres 3,8 g ; Protéines 8,1 g ; Sel 0,65 g.")
        XCTAssertEqual(v, LabelValues(kcal: 440, prot: 8.1, gluc: 68, lip: 14, fibr: 3.8))
    }

    /// Les chiffres lus par l'IA seule doivent être confirmés par une deuxième lecture et par les calories.
    func testChiffresDeLIAConfirmes() throws {
        let rules = [LabelParser.parse("Pour 100 g\nÉnergie 645 kJ / 153 kcal\nMatières grasses\nGlucides\nProtéines")]
        let good = LabelParser.parse("Énergie 153 kcal\nMatières grasses 4,3 g\nGlucides 22 g\nProtéines 8,0 g")
        let bad = LabelParser.parse("Énergie 153 kcal\nMatières grasses 4,3 g\nGlucides 52 g\nProtéines 8,0 g")
        let full = LabelValues(kcal: 153, prot: 8, gluc: 22, lip: 4.3, fibr: nil)
        let empty = LabelValues(kcal: 153, prot: nil, gluc: nil, lip: nil, fibr: nil)
        XCTAssertEqual(LabelResult(readings: rules, ai: [good, good])?.per100, full)
        XCTAssertEqual(LabelResult(readings: rules, ai: [good])?.per100, empty)
        XCTAssertEqual(LabelResult(readings: rules, ai: [bad, bad])?.per100, empty)
        XCTAssertNil(try XCTUnwrap(LabelResult(readings: rules, ai: [good, bad])).per100.gluc)
    }

    func testTexteSansValeur() {
        XCTAssertNil(LabelResult(readings: [LabelParser.parse("Ingrédients : lait, ferments")]))
        XCTAssertNil(LabelResult(readings: []))
        XCTAssertTrue(LabelLayout.readings([]).first?.portion == nil)
    }
}
