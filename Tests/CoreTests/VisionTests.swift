#if canImport(Vision)
import ImageIO
import XCTest
@testable import MacroCore

/// Lit de vraies images avec la reconnaissance de texte d'Apple (sur Mac seulement).
/// Les étiquettes sont simulées : photo en biais, ombre, fond foncé, colonnes décalées.
final class VisionTests: XCTestCase {
    func testLectureDesEtiquettes() async throws {
        let dir = try XCTUnwrap(Bundle.module.url(forResource: "Etiquettes", withExtension: nil))
        let expected = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: dir.appendingPathComponent("attendu.json"))) as? [String: [String: Any]])
        var good = 0, total = 0
        for (name, want) in expected.sorted(by: { $0.key < $1.key }) {
            let source = try XCTUnwrap(CGImageSourceCreateWithURL(dir.appendingPathComponent(name + ".jpg") as CFURL, nil))
            let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
            let got = try await LabelVision.read(image)?.per100
            for k in MacroKey.allCases {
                total += 1
                let w = (want[k.rawValue] as? NSNumber)?.doubleValue, g = got?[k]
                if w == g { good += 1 } else { print("ÉCART \(name).\(k.rawValue) : attendu \(w.map { "\($0)" } ?? "rien"), lu \(g.map { "\($0)" } ?? "rien")") }
            }
        }
        print("ÉTIQUETTES : \(good)/\(total)")
        XCTAssertGreaterThanOrEqual(Double(good) / Double(total), 0.95)
    }
}
#endif
