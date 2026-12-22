#if canImport(Vision)
import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import Vision

/// Lit une étiquette avec la reconnaissance de texte d'Apple. Tout se passe sur l'appareil.
enum LabelVision {
    /// nil si aucune valeur n'a été trouvée. À appeler hors du fil principal.
    static func read(_ image: CGImage, orientation: CGImagePropertyOrientation = .up) throws -> LabelResult? {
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
        return LabelResult(readings: readings)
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

        // Inclinaison de la photo : angle médian des lignes
        let angles = found.filter { $0.boundingBox.width > 0.05 }.map {
            atan2(Double($0.topLeft.y - $0.topRight.y) * height, Double($0.topRight.x - $0.topLeft.x) * width)
        }.sorted()
        let angle = angles.isEmpty ? 0 : angles[angles.count / 2]
        let c = cos(-angle), s = sin(-angle)
        func straighten(_ p: CGPoint) -> (Double, Double) {
            let x = Double(p.x) * width, y = (1 - Double(p.y)) * height
            return (x * c - y * s, x * s + y * c)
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
