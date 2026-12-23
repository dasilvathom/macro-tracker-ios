#if canImport(FoundationModels) && canImport(Vision)
import CoreGraphics
import CoreImage
import Foundation
import FoundationModels
import ImageIO
import Vision

/// Deuxième lecture de la photo par le modèle d'Apple Intelligence, sur l'appareil : ni réseau, ni compte, ni frais.
/// Utile quand la reconnaissance de texte saute des chiffres (lignes très serrées, par exemple).
@available(iOS 27, macOS 27, *)
enum LabelAI {
    @Generable struct Table {
        @Guide(description: "Énergie en kcal") var kcal: String
        @Guide(description: "Matières grasses, lipides (Fett, grassi, grasas, total fat)") var fat: String
        @Guide(description: "dont acides gras saturés") var saturated: String
        @Guide(description: "Glucides (Kohlenhydrate, carboidrati, hidratos de carbono, carbohydrate)") var carbs: String
        @Guide(description: "dont sucres") var sugars: String
        @Guide(description: "Fibres alimentaires, « ? » si la ligne n'existe pas") var fibre: String
        @Guide(description: "Protéines (Eiweiß, proteine, proteínas)") var protein: String
    }

    private static let instructions = """
        Tu recopies le tableau nutritionnel d'une photo d'étiquette alimentaire. Suis chaque ligne du tableau de gauche à droite \
        et recopie exactement les chiffres imprimés dans la colonne « pour 100 g », ou dans la seule colonne de valeurs, avec leur \
        virgule, sans calculer ni inventer. Si une valeur est illisible, écris « ? ». Ignore la liste des ingrédients et les pourcentages.
        """

    /// Relit la photo sous deux ou trois cadrages : le modèle se trompe parfois, rarement deux fois de la même façon.
    /// S'arrête dès que `enough` est satisfait. Vide si Apple Intelligence est absent, désactivé ou en cours de téléchargement.
    static func readings(_ image: CGImage, orientation: CGImagePropertyOrientation, enough: ([LabelReading]) -> Bool) async -> [LabelReading] {
        guard SystemLanguageModel.default.isAvailable else { return [] }
        let photo = CIImage(cgImage: image).oriented(orientation)
        let table = tableArea(image, orientation).map { photo.cropped(to: $0.applying(CGAffineTransform(scaleX: photo.extent.width, y: photo.extent.height))) } ?? photo
        var out: [LabelReading] = []
        for view in [table, table.transformed(by: CGAffineTransform(scaleX: 1.5, y: 1)), photo] {
            if let r = await read(view) { out.append(r) }
            if out.count >= 2, enough(out) { break }
        }
        return out
    }

    private static func read(_ view: CIImage) async -> LabelReading? {
        guard let image = CIContext().createCGImage(view, from: view.extent.integral) else { return nil }
        let options = GenerationOptions(samplingMode: .greedy, maximumResponseTokens: 300)
        guard let t = try? await LanguageModelSession(instructions: instructions).respond(generating: Table.self, options: options, prompt: {
            "Recopie la colonne « pour 100 g » de ce tableau."
            Attachment(image)
        }).content else { return nil }
        return LabelReading(
            candidates: [
                .kcal: value(t.kcal, max: 950), .lip: value(t.fat, max: 100), .saturated: value(t.saturated, max: 100),
                .gluc: value(t.carbs, max: 100), .sugars: value(t.sugars, max: 100),
                .fibr: value(t.fibre, max: 100), .prot: value(t.protein, max: 100),
            ],
            portion: nil,
            has100: false)
    }

    private static let number = Regex2(#"\d+(?:\.\d+)?"#)

    private static func value(_ s: String, max: Double) -> [Candidate] {
        guard let raw = number.first(in: LabelParser.cleanLines(s).joined(separator: " "))?.groups[0],
              let x = Double(raw), x <= max else { return [] }
        return [Candidate(value: x, weight: 1)]
    }

    private static let nutrient = Regex2(#"energ|brennwert|gras|lipid|fett|gluc|carbo|sucr|sugar|prot|fibr|\bsel\b|kcal|\bkj\b"#)

    /// Bande de la photo qui contient le tableau (entre 0 et 1, origine en bas à gauche).
    private static func tableArea(_ image: CGImage, _ orientation: CGImagePropertyOrientation) -> CGRect? {
        let request = VNRecognizeTextRequest()
        request.recognitionLanguages = ["fr-FR", "en-US"]
        try? VNImageRequestHandler(cgImage: image, orientation: orientation).perform([request])
        let rows = (request.results ?? []).filter { nutrient.test(LabelParser.normalize($0.topCandidates(1).first?.string ?? "")) }.map(\.boundingBox)
        guard rows.count >= 3 else { return nil }
        let bottom = rows.map(\.minY).min()!, top = rows.map(\.maxY).max()!, margin = (top - bottom) * 0.15
        return CGRect(x: 0, y: bottom - margin, width: 1, height: top - bottom + 2 * margin).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
    }
}
#endif
