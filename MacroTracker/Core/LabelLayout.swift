import Foundation

/// Un mot reconnu et sa position en pixels (origine en haut à gauche).
struct TextWord: Equatable {
    var text: String
    var x0: Double
    var y0: Double
    var x1: Double
    var y1: Double
}

/// Un morceau de texte reconnu d'un seul tenant, mots de gauche à droite.
struct TextLine: Equatable {
    var words: [TextWord]
    var x0: Double { words.map(\.x0).min() ?? 0 }
    var x1: Double { words.map(\.x1).max() ?? 0 }
    var y0: Double { words.map(\.y0).min() ?? 0 }
    var y1: Double { words.map(\.y1).max() ?? 0 }
    var cy: Double { (y0 + y1) / 2 }
    var h: Double { y1 - y0 }
    var text: String { words.map(\.text).joined(separator: " ") }
}

/// Reconstitue les lignes du tableau (libellé + valeurs) à partir des morceaux de texte.
enum LabelLayout {
    private static let label = Regex2(#"energ|brennwert|calori|mati.res|gras|lipid|graiss|\bfat\b|\bfett|vetten|satur|satt?igt|gl[a-z]{0,2}c[a-z]{0,2}des|glucid|hydrat|hidrat|carbo|sucre|sugar|zucker|zuccher|azucar|suiker|fibr|fiber|ballast|vezel|prot.in|eiwei|eiwit|\bsel\b|\bsale?\b|salz|zout|salt|sodium"#)
    private static let numberWord = Regex2(#"^[^a-z0-9]{0,2}\d"#, ignoreCase: true)
    private static let headerInLabel = Regex2(#"pour|per\b|valeurs?\s+nutri"#)
    private static let header = Regex2(#"\b(pour|per|valeurs?|moyennes?)\b"#)
    private static let starts100 = Regex2(#"^100"#)
    private static let gramWord = Regex2(#"^(g|gr|ml|9)$"#, ignoreCase: true)

    // MARK: Colonne « pour 100 g »

    private static let valueWord = Regex2(#"^[<~≤(]{0,2}\d+(?:[.,]\d+)?(?:g|gr|mg|kj|kcal|ml)?[)]?$"#, ignoreCase: true)
    private static let unitWord = Regex2(#"^(?:g|gr|mg|ml|kj|k?cal|/|[<~≤:|-])$"#, ignoreCase: true)
    private static let hundredWord = Regex2(#"^\(?100(g|gr|ml)?\)?$"#, ignoreCase: true)

    /// Sur un tableau à plusieurs colonnes de valeurs, ne garde que celle placée sous l'en-tête « 100 g ».
    /// Sans en-tête clair, rien n'est retiré.
    static func only100(_ lines: [TextLine]) -> [TextLine] {
        struct Group { var line: Int; var range: Range<Int>; var x0: Double; var x1: Double }
        var groups: [Group] = [], headers: [(x0: Double, x1: Double, cy: Double)] = []

        for (n, l) in lines.enumerated() {
            for (i, w) in l.words.enumerated() where hundredWord.test(w.text) {
                let unitNext = i + 1 < l.words.count && gramWord.test(l.words[i + 1].text)
                if unitNext || w.text.rangeOfCharacter(from: .letters) != nil { headers.append((w.x0, l.words[unitNext ? i + 1 : i].x1, w.y1)) }
            }
            // Valeurs du morceau : nombres et unités seulement, coupées aux grands espaces entre deux colonnes
            guard let first = l.words.firstIndex(where: { valueWord.test($0.text) }) else { continue }
            var start = first
            for i in first..<l.words.count {
                let last = i + 1 == l.words.count
                if last || (valueWord.test(l.words[i + 1].text) && l.words[i + 1].x0 - l.words[i].x1 > l.h * 0.9) {
                    let part = l.words[start...i]
                    if part.allSatisfy({ valueWord.test($0.text) || unitWord.test($0.text) }) {
                        groups.append(Group(line: n, range: start..<(i + 1), x0: part.first!.x0, x1: part.last!.x1))
                    }
                    start = i + 1
                }
            }
        }

        // Colonnes : les valeurs qui se chevauchent horizontalement
        var columns: [(x0: Double, x1: Double, groups: [Group])] = []
        for g in groups.sorted(by: { $0.x0 < $1.x0 }) {
            if let i = columns.lastIndex(where: { g.x0 < $0.x1 }) {
                columns[i].groups.append(g)
                columns[i].x1 = max(columns[i].x1, g.x1)
            } else { columns.append((g.x0, g.x1, [g])) }
        }
        columns = columns.filter { $0.groups.count >= 3 }
        guard columns.count >= 2 else { return lines }

        // L'en-tête doit être au-dessus de la colonne et la recouvrir
        func overlap(_ c: (x0: Double, x1: Double, groups: [Group])) -> Double {
            headers.map { min($0.x1, c.x1) - max($0.x0, c.x0) }.max() ?? 0
        }
        guard let best = columns.indices.max(by: { overlap(columns[$0]) < overlap(columns[$1]) }), overlap(columns[best]) > 0 else { return lines }

        var out = lines
        // Une valeur collée à son propre libellé (« Fibres : 3,8 g » en deuxième moitié d'étiquette) n'est pas une autre colonne
        func hasLabels(_ c: (x0: Double, x1: Double, groups: [Group])) -> Bool {
            c.groups.filter { g in
                let w = lines[g.line].words, i = g.range.lowerBound
                return i > 0 && !valueWord.test(w[i - 1].text) && w[i].x0 - w[i - 1].x1 < lines[g.line].h * 0.9
            }.count * 2 > c.groups.count
        }
        let removed = columns.indices.filter { $0 != best && !hasLabels(columns[$0]) }.flatMap { columns[$0].groups }
        for g in removed.sorted(by: { $0.range.lowerBound > $1.range.lowerBound }) { out[g.line].words.removeSubrange(g.range) }
        return out.filter { !$0.words.isEmpty }
    }

    /// Lecture par lignes : les morceaux à la même hauteur, sans chevauchement horizontal, forment une ligne.
    static func rows(_ lines: [TextLine]) -> String {
        struct Row { var cy: Double; var h: Double; var parts: [TextLine] }
        var rows: [Row] = []
        for l in lines.sorted(by: { $0.cy < $1.cy }) {
            var best: (index: Int, distance: Double)?
            for (i, r) in rows.enumerated() {
                let d = abs(r.cy - l.cy)
                if d >= min(l.h, r.h) * 0.55 { continue }
                if r.parts.contains(where: { l.x0 < $0.x1 && $0.x0 < l.x1 }) { continue }
                if best == nil || d < best!.distance { best = (i, d) }
            }
            if let b = best { rows[b.index].parts.append(l) } else { rows.append(Row(cy: l.cy, h: l.h, parts: [l])) }
        }
        return rows.map { $0.parts.flatMap(\.words).sorted { $0.x0 < $1.x0 }.map(\.text).joined(separator: " ") }.joined(separator: "\n")
    }

    /// Lecture par colonnes, pour les photos en biais ou les emballages courbés : chaque valeur peut alors tomber
    /// sur la ligne voisine (Glucides prendrait « dont sucres »). On associe donc libellés et valeurs dans l'ordre.
    /// nil si les deux colonnes n'ont pas le même nombre de lignes.
    static func columns(_ lines: [TextLine]) -> String? {
        struct Item { var words: [TextWord]; var cy: Double; var h: Double; var x0: Double }
        struct Label { var text: String; var cy: Double; var h: Double; var hasValue: Bool }
        var labels: [Label] = [], values: [Item] = []

        for l in lines {
            let k = l.words.firstIndex { numberWord.test($0.text) }
            let labelWords = Array(l.words[..<(k ?? l.words.count)])
            let text = LabelParser.normalize(labelWords.map(\.text).joined(separator: " "))
            if !labelWords.isEmpty, label.test(text), !headerInLabel.test(text) {
                let t = TextLine(words: labelWords)
                labels.append(Label(text: t.text, cy: t.cy, h: t.h, hasValue: k != nil))
            }
            guard let k else { continue }
            var vw = Array(l.words[k...])
            // En-tête « Pour 100 g » sur la même ligne que les valeurs : on saute le « 100 g »
            if header.test(text) {
                if let j = vw.firstIndex(where: { starts100.test($0.text) }) {
                    vw = Array(vw[(j + 1)...])
                    if let f = vw.first, gramWord.test(f.text) { vw.removeFirst() }
                }
                if !vw.contains(where: { numberWord.test($0.text) }) { continue }
            }
            guard let w = vw.first else { continue }
            values.append(Item(words: vw, cy: (w.y0 + w.y1) / 2, h: w.y1 - w.y0, x0: w.x0))
        }
        guard labels.count >= 3 else { return nil }

        // Libellés coupés en deux morceaux très proches (« Matières » / « grasses ») : on les réunit
        var lab: [Label] = []
        for l in labels.sorted(by: { $0.cy < $1.cy }) {
            if let last = lab.last, l.cy - last.cy < min(l.h, last.h) * 0.5 {
                if l.hasValue, last.hasValue { return nil }  // deux moitiés d'étiquette côte à côte
                lab[lab.count - 1].text += " " + l.text
            } else { lab.append(l) }
        }
        guard lab.count >= 2 else { return nil }
        let gaps = zip(lab.dropFirst(), lab).map { $0.cy - $1.cy }.sorted()
        let pitch = max(gaps[gaps.count / 2], lab[0].h)
        let top = lab[0].cy - pitch * 1.15, bottom = lab[lab.count - 1].cy + pitch * 1.15

        struct Row { var cy: Double; var h: Double; var parts: [Item] }
        var rows: [Row] = []
        for v in values.filter({ $0.cy > top && $0.cy < bottom }).sorted(by: { $0.cy < $1.cy }) {
            if let i = rows.firstIndex(where: { abs($0.cy - v.cy) < min($0.h, v.h) * 0.5 }) { rows[i].parts.append(v) }
            else { rows.append(Row(cy: v.cy, h: v.h, parts: [v])) }
        }
        guard rows.count == lab.count else { return nil }
        return zip(lab, rows).map { l, r in
            l.text + " " + r.parts.sorted { $0.x0 < $1.x0 }.flatMap(\.words).map(\.text).joined(separator: " ")
        }.joined(separator: "\n")
    }

    /// Une ou deux lectures d'une même reconnaissance. La lecture par colonnes compte double.
    static func readings(_ all: [TextLine]) -> [LabelReading] {
        let lines = only100(all)
        var byRow = LabelParser.parse(rows(lines))
        if byRow.portion == nil { byRow.portion = LabelParser.portion(LabelParser.cleanLines(rows(all))) }
        guard let c = columns(lines) else { return [byRow] }
        var byColumn = LabelParser.parse(c, weight: 2)
        // Le texte par colonnes n'a que les lignes du tableau : la portion et « 100 g » viennent de la lecture complète
        byColumn.has100 = byColumn.has100 || byRow.has100
        return [byRow, byColumn]
    }
}
