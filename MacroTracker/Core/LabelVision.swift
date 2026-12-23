#if canImport(Vision)
import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import Vision

/// Lit une étiquette avec la reconnaissance de texte d'Apple. Tout se passe sur l'appareil.
enum LabelVision {
    /// nil si aucune valeur n'a été trouvée. À appeler hors du fil principal.
    /// Règles sur le texte reconnu, puis Apple Intelligence si cette lecture n'est pas sûre et si l'iPhone le permet.
    static func read(_ image: CGImage, orientation: CGImagePropertyOrientation = .up) async throws -> LabelResult? {
        let readings = try readings(image, orientation: orientation)
        if LabelParser.isConfident(LabelParser.combine(readings), readings) { return LabelResult(readings: readings) }
        #if canImport(FoundationModels)
        if #available(iOS 27, macOS 27, *) {
            let second = await LabelAI.readings(image, orientation: orientation) {
                LabelParser.unproven(LabelParser.combine(readings + $0), rules: readings, ai: $0).isEmpty
            }
            return LabelResult(readings: readings, ai: second)
        }
        #endif
        return LabelResult(readings: readings)
    }

    /// Lecture par règles seulement.
    static func readings(_ image: CGImage, orientation: CGImagePropertyOrientation = .up) throws -> [LabelReading] {
        var readings: [LabelReading] = []
        for correction in [false, true] {
            readings += LabelLayout.readings(try recognize(image, orientation, correction: correction))
        }
        if !LabelParser.isConfident(LabelParser.combine(readings), readings), let large = enlarged(image) {
            // Lecture pas assez sûre : on relit l'image agrandie et plus contrastée
            for correction in [false, true] {
                readings += LabelLayout.readings(try recognize(large, orientation, correction: correction))
            }
        }
        return readings
    }

    static func recognize(_ image: CGImage, _ orientation: CGImagePropertyOrientation, correction: Bool) throws -> [TextLine] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = correction
        request.recognitionLanguages = ["fr-FR", "en-US"]
        try VNImageRequestHandler(cgImage: image, orientation: orientation).perform([request])

        // Les positions sont données entre 0 et 1, dans l'image redressée selon son orientation
        let swapped = [.left, .leftMirrored, .right, .rightMirrored].contains(orientation)
        let width = Double(swapped ? image.height : image.width), height = Double(swapped ? image.width : image.height)
        let found = request.results ?? []

        // Redresse la photo, même sur un emballage courbé : chaque morceau de texte donne la pente du papier à
        // son endroit, et on en déduit pente(x, y) = a + b·x + c·y.
        let slopes = found.compactMap { o -> (x: Double, y: Double, slope: Double, weight: Double)? in
            let dx = Double(o.topRight.x - o.topLeft.x) * width, dy = Double(o.topLeft.y - o.topRight.y) * height
            let h = Double(o.topLeft.y - o.bottomLeft.y) * height
            // Les morceaux courts (« 3 % ») sont souvent rendus à plat : leur pente ne dit rien
            guard dx > h * 3, abs(dy) < dx else { return nil }
            return (Double(o.boundingBox.midX), 1 - Double(o.boundingBox.midY), dy / dx, dx * dx / (width * width))
        }
        let p = slopePlane(slopes)
        func straighten(_ q: CGPoint) -> (Double, Double) {
            let u = Double(q.x), v = 1 - Double(q.y)
            // Hauteur de la ligne ramenée au milieu de l'image
            let shift = (p.a + p.c * v) * (u - 0.5) + p.b * (u * u - 0.25) / 2
            return (u * width + p.a * v * height, v * height - shift * width)
        }

        return found.compactMap { obs -> TextLine? in
            guard let text = obs.topCandidates(1).first else { return nil }
            let string = text.string
            let words = string.split(whereSeparator: \.isWhitespace).map { part -> TextWord in
                let box = (try? text.boundingBox(for: part.startIndex..<part.endIndex)) ?? obs
                let pts = [box.topLeft, box.topRight, box.bottomLeft, box.bottomRight].map(straighten)
                return TextWord(text: String(part),
                                x0: pts.map(\.0).min()!, y0: pts.map(\.1).min()!,
                                x1: pts.map(\.0).max()!, y1: pts.map(\.1).max()!)
            }
            return words.isEmpty ? nil : TextLine(words: words)
        }
    }

    /// Plan des pentes par moindres carrés, un peu freiné pour ne pas inventer de courbure avec peu de texte.
    static func slopePlane(_ s: [(x: Double, y: Double, slope: Double, weight: Double)]) -> (a: Double, b: Double, c: Double) {
        guard !s.isEmpty else { return (0, 0, 0) }
        let sorted = s.map(\.slope).sorted(), median = sorted[sorted.count / 2]
        let kept = s.filter { abs($0.slope - median) < 0.35 }
        let total = kept.map(\.weight).reduce(0, +)
        let mx = kept.map { $0.x * $0.weight }.reduce(0, +) / total, my = kept.map { $0.y * $0.weight }.reduce(0, +) / total
        let ms = kept.map { $0.slope * $0.weight }.reduce(0, +) / total
        var xx = 0.002 * total, yy = xx, xy = 0.0, xs = 0.0, ys = 0.0
        for k in kept {
            let x = k.x - mx, y = k.y - my, d = k.slope - ms
            xx += k.weight * x * x; yy += k.weight * y * y; xy += k.weight * x * y
            xs += k.weight * x * d; ys += k.weight * y * d
        }
        let det = xx * yy - xy * xy
        let b = (xs * yy - ys * xy) / det, c = (ys * xx - xs * xy) / det
        return (ms - b * mx - c * my, b, c)
    }

    private static func enlarged(_ image: CGImage) -> CGImage? {
        let side = Double(max(image.width, image.height))
        let scale = min(3, max(1, 3000 / side))
        let gray = CIImage(cgImage: image)
            .applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: scale])
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0, kCIInputContrastKey: 1.3])
        return CIContext().createCGImage(gray, from: gray.extent.integral)
    }
}
#endif
