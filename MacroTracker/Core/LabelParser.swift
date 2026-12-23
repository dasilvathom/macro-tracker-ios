import Foundation

/// Expression régulière avec des groupes faciles à lire.
struct Regex2 {
    private let re: NSRegularExpression
    init(_ pattern: String, ignoreCase: Bool = false) {
        // Les motifs sont des constantes du code, couvertes par les tests.
        re = try! NSRegularExpression(pattern: pattern, options: ignoreCase ? [.caseInsensitive] : [])
    }

    struct Match {
        let range: Range<String.Index>
        let groups: [String?]
    }

    func first(in s: String, from: String.Index? = nil) -> Match? {
        let part = String(s[(from ?? s.startIndex)...])
        guard let m = re.firstMatch(in: part, range: NSRange(part.startIndex..., in: part)),
              let r = Range(m.range, in: part) else { return nil }
        return Match(range: r, groups: groups(m, part))
    }

    func all(in s: String) -> [String] {
        re.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap { Range($0.range, in: s).map { String(s[$0]) } }
    }

    func test(_ s: String) -> Bool { first(in: s) != nil }

    func replace(_ s: String, _ template: String) -> String {
        re.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: template)
    }

    private func groups(_ m: NSTextCheckingResult, _ s: String) -> [String?] {
        (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: s).map { String(s[$0]) } }
    }
}

/// Une valeur possible pour un nombre lu, avec son poids (1 = lecture telle quelle).
struct Candidate: Equatable {
    var value: Double
    var weight: Double
}

/// Liste de candidats sans doublon : on garde le plus grand poids, dans l'ordre d'arrivée.
struct CandidateList {
    private(set) var items: [Candidate] = []

    mutating func keepMax(_ v: Double, _ w: Double) {
        if let i = items.firstIndex(where: { $0.value == v }) {
            if items[i].weight < w { items[i].weight = w }
        } else { items.append(Candidate(value: v, weight: w)) }
    }

    mutating func sum(_ v: Double, _ w: Double) {
        if let i = items.firstIndex(where: { $0.value == v }) { items[i].weight += w } else { items.append(Candidate(value: v, weight: w)) }
    }

    /// Du plus probable au moins probable ; à égalité, l'ordre d'arrivée.
    var ranked: [Candidate] {
        items.enumerated().sorted { ($0.element.weight, -$0.offset) > ($1.element.weight, -$1.offset) }.map(\.element)
    }
}

/// Valeurs suivies, plus les lignes « dont » qui servent à vérifier (sucres ≤ glucides, saturés ≤ lipides).
enum LabelField: String, CaseIterable {
    case kcal, prot, gluc, lip, fibr, sugars, saturated
}

struct Portion: Equatable, Hashable {
    var name: String
    var grams: Double
}

/// Une lecture du tableau nutritionnel.
struct LabelReading {
    var candidates: [LabelField: [Candidate]]
    var portion: Portion?
    /// L'étiquette mentionne « 100 g » ou « 100 ml ». Sinon les valeurs sont peut-être par portion.
    var has100: Bool
    var hasFibreLine = false
    var weight = 1.0

    func best(_ f: LabelField) -> Double? {
        let c = candidates[f] ?? []
        if let asRead = c.first(where: { $0.weight == 1 }) { return asRead.value }
        var list = CandidateList()
        c.forEach { list.keepMax($0.value, $0.weight) }
        return list.ranked.first?.value
    }
}

/// Valeurs pour 100 g retenues après comparaison des lectures. nil = pas trouvée.
struct LabelValues: Equatable {
    var kcal: Double?
    var prot: Double?
    var gluc: Double?
    var lip: Double?
    var fibr: Double?

    subscript(key: MacroKey) -> Double? {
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

    static let main: [MacroKey] = [.kcal, .prot, .gluc, .lip]
    var foundCount: Int { Self.main.filter { self[$0] != nil }.count }

    /// Énergie recalculée (fibres comprises), si protéines, glucides et lipides sont connus.
    var estimatedKcal: Double? {
        guard let p = prot, let g = gluc, let l = lip else { return nil }
        return p * 4 + g * 4 + l * 9 + (fibr ?? 0) * 2
    }
}

/// Lecture d'un tableau nutritionnel (français ou anglais) à partir du texte reconnu.
/// Mêmes règles que l'appli web (index.html), mises au point sur un banc de photos.
enum LabelParser {
    // Nettoyage des lignes
    private static let dots = Regex2(#"[.…·_~\-+]{3,}\S*"#)
    private static let thousands = Regex2(#"(^|[^\d.,])(\d{1,2})[ \u00a0](\d{3})(?![\d.,])"#)
    private static let comma = Regex2(#"(\d)\s?,\s?(\d)"#)
    private static let zero = Regex2(#"o(?=[.,]\d)"#)

    /// Minuscules sans accents.
    static func normalize(_ s: String) -> String {
        String(String.UnicodeScalarView(s.lowercased().decomposedStringWithCanonicalMapping.unicodeScalars.filter {
            !(0x300...0x36f).contains($0.value)
        }))
    }

    static func cleanLines(_ text: String) -> [String] {
        text.split(whereSeparator: \.isNewline).map { raw in
            var l = normalize(String(raw))
            l = dots.replace(l, " ")
            l = thousands.replace(l, "$1$2$3")   // 1 650 -> 1650
            l = comma.replace(l, "$1.$2")        // 7,5 -> 7.5
            l = zero.replace(l, "0")             // o.5 -> 0.5
            return l.trimmingCharacters(in: .whitespacesAndNewlines)
        }.filter { !$0.isEmpty }
    }

    // MARK: Nombres

    private static let decimalPlusUnit = Regex2(#"^\d+\.\d+[0689]$"#)
    private static let twoDecimals = Regex2(#"\.\d\d$"#)
    private static let border = Regex2(#"^1[1-9]"#)
    private static let zeroDigit = Regex2(#"^0\d$"#)
    private static let pointNine = Regex2(#"^\d+\.9$"#)
    private static let twoOrThree = Regex2(#"^\d{2,3}$"#)
    private static let twoToFour = Regex2(#"^\d{2,4}$"#)
    private static let endsLikeG = Regex2(#"[0689]$"#)

    /// Interprétations possibles d'un nombre lu.
    /// Erreurs fréquentes : virgule perdue (« 8,0 » -> « 80 »), « g » lu comme un chiffre (« 8,0g » -> « 8,09 »).
    static func numberCandidates(_ raw: String) -> [Candidate] {
        var out = CandidateList()
        func add(_ v: Double, _ w: Double) {
            let r = (v * 100).rounded() / 100
            if r.isFinite, r >= 0, r <= 100 { out.keepMax(r, w) }
        }
        func n(_ s: String) -> Double { Double(s) ?? .nan }
        let v = n(raw)
        if decimalPlusUnit.test(raw) {
            let cut = String(raw.dropLast())
            add(n(cut), 1)
            if twoDecimals.test(cut) { add((n(cut) * 10).rounded(.down) / 10, 0.6) }
            add(v, 0.3)
        } else { add(v, 1) }
        if border.test(raw), raw.count >= 3 { add(n(String(raw.dropFirst())), 0.4) }  // bordure du tableau lue « 1 »
        if zeroDigit.test(raw) { add(v / 10, 1.1) }                                    // 05 -> 0,5
        if pointNine.test(raw) { add(v.rounded(.down), 0.5) }                          // « 15 g » lu « 15,9 »
        if twoOrThree.test(raw) { add(v / 10, 0.35) }                                  // 80 -> 8,0
        if twoToFour.test(raw), endsLikeG.test(raw) {                                  // 809 -> 80 ou 8,0
            let cut = String(raw.dropLast())
            add(n(cut), 0.45)
            if cut.count >= 2 { add(n(cut) / 10, 0.4) }
        }
        return out.items
    }

    // MARK: Lignes du tableau

    private static let firstNumber = Regex2(#"(?:^|[\s:(/|<])<?\s*(\d+(?:\.\d+)?)(?![\d.]*\s*%)"#)
    private static let onlyNumbers = Regex2(#"^[<\s\d.,gmq%]+$"#)
    private static let subLine = Regex2(#"\bdont\b|\bof which\b|satur|sucre|sugar|\bdavon\b|\bdi cui\b|\bde l[ao]s cuales\b|\bwaarvan\b|\btrans\b"#)
    private static let fat = Regex2(#"matieres? .rasses?|l[i1l]p[i1l]des|graisses|\bfat\b|\bfett\b|\bvetten\b|\bgrassi\b|\bgrasas?\b"#)
    private static let carbs = Regex2(#"glucides|gl[a-z]{0,2}c[a-z]{0,2}des|h[iy]drat[eo]s de carbono?|carbohydrates?|kohlenhydrate|koolhydraten|carboidrati"#)
    private static let fibres = Regex2(#"fibres?( alimentaires)?|fibras?( alimentaria)?|fiber|ballaststoffe|vezels"#)
    private static let proteins = Regex2(#"p?roteines?|proteins?|proteinas?|eiwei(?:ß|ss|b|s)?|eiwitten"#)
    private static let sugars = Regex2(#"sucres?|sugars?|zucker|zuccheri|azucares|suikers"#)
    private static let saturated = Regex2(#"satur|satt?igte?|verzadigd"#)
    private static let hundred = Regex2(#"\b100(\s?(g|gr|ml|9|q))?\b|\b1009\b"#)

    private static let energyValue = Regex2(#"\d\s*k\s*(?:j|ca[l1i])|\bk\s*(?:j|cal)\W*\d|(?:energ|brennwert|calori)\D*\d"#)
    private static let nutrient = #"(?:energie|valeur energetique|matieres? grasses?|lipides|dont|glucides|fibres|proteines|sel\b)"#
    private static let pair = Regex2(nutrient + #"[^\d;]{0,40}\d"#)
    private static let beforeNutrient = Regex2(#"[\s;,.(]+(?="# + nutrient + ")")

    /// Valeurs écrites en une phrase (« … ; Glucides 68 g, dont sucres 27 g ; … ») : une ligne par nutriment.
    static func splitSentences(_ lines: [String]) -> [String] {
        guard let i = lines.firstIndex(where: { pair.all(in: $0).count >= 2 }) else { return lines }
        return lines[..<i] + beforeNutrient.replace(lines[i...].joined(separator: " "), "\n").split(separator: "\n").map(String.init)
    }

    /// Le premier nombre de chaque ligne est retenu : la première colonne est en général « pour 100 g ».
    static func parse(_ text: String, weight: Double = 1) -> LabelReading {
        let all = splitSentences(cleanLines(text))
        // Le tableau commence à l'énergie : avant, « protéines de lait 4 % » vient de la liste des ingrédients
        let table = all.firstIndex { energyValue.test($0) } ?? 0

        func find(_ re: Regex2, exclude: Regex2? = nil) -> [Candidate] {
            let c = find(re, exclude: exclude, in: Array(all[table...]))
            return c.isEmpty ? find(re, exclude: exclude, in: Array(all[..<table])) : c
        }
        func find(_ re: Regex2, exclude: Regex2?, in lines: [String]) -> [Candidate] {
            for (i, l) in lines.enumerated() {
                guard let m = re.first(in: l) else { continue }
                if let ex = exclude, ex.test(l) { continue }
                var raw = firstNumber.first(in: l, from: m.range.upperBound)?.groups[1]
                if raw == nil, i + 1 < lines.count, onlyNumbers.test(lines[i + 1]) {
                    raw = firstNumber.first(in: lines[i + 1])?.groups[1]
                }
                guard let r = raw else { continue }
                let c = numberCandidates(r)
                if !c.isEmpty { return c }
            }
            return []
        }

        return LabelReading(
            candidates: [
                .kcal: energy(all),
                .lip: find(fat, exclude: subLine),
                .gluc: find(carbs, exclude: subLine),
                .fibr: find(fibres),
                .prot: find(proteins),
                .sugars: find(sugars),
                .saturated: find(saturated),
            ],
            portion: portion(all),
            has100: all.contains { hundred.test($0) },
            hasFibreLine: all[table...].contains(where: fibres.test),
            weight: weight)
    }

    // MARK: Énergie

    private static let energyLine = Regex2(#"energ|brennwert|calori|k\s*ca[l1i]|\bkj\b"#)
    private static let anyNumber = Regex2(#"\d+(?:\.\d+)?"#)
    private static let borderNumber = Regex2(#"^1\d{2,}"#)
    private static let beforeKcal = Regex2(#"(\d+(?:\.\d+)?)\s*k\s*ca[l1i]"#)
    private static let afterKcal = Regex2(#"k\s*ca[l1i]\w*\s*[:=]?\s*(\d+(?:\.\d+)?)\b"#)
    private static let calories = Regex2(#"^calories\s+(\d+)\b"#)
    private static let beforeKJ = Regex2(#"(\d+(?:\.\d+)?)\s*k\s*j"#)
    private static let afterKJ = Regex2(#"\bk\s*j\s*[:=]?\s*(\d+(?:\.\d+)?)"#)

    /// Énergie en kcal. Le plus sûr : deux nombres dont le rapport vaut 4,184 (kJ et kcal).
    static func energy(_ lines: [String]) -> [Candidate] {
        var out = CandidateList()
        func add(_ v: Double, _ w: Double) { if v > 0, v <= 950 { out.keepMax(v, w) } }

        if let idx = lines.firstIndex(where: { energyLine.test($0) }) {
            let raws = anyNumber.all(in: lines[idx..<min(idx + 3, lines.count)].joined(separator: " "))
            let nums = raws.compactMap(Double.init) + raws.filter(borderNumber.test).compactMap { Double($0.dropFirst()) }
            for a in nums.indices {
                for b in nums.indices where b > a {
                    let kj = max(nums[a], nums[b]), kc = min(nums[a], nums[b])
                    if kc >= 5, abs(kj / kc - 4.184) < 0.12 { add(kc, 1.5); break }
                }
            }
        }
        for l in lines {
            if let raw = beforeKcal.first(in: l)?.groups[1], let v = Double(raw) {
                add(v, 1)
                if borderNumber.test(raw), let w = Double(raw.dropFirst()) { add(w, 0.6) }
                break
            }
            if let raw = afterKcal.first(in: l)?.groups[1], let v = Double(raw) { add(v, 0.8); break }
            if let raw = calories.first(in: l)?.groups[1], let v = Double(raw) { add(v, 1); break }
        }
        if out.items.isEmpty {
            for l in lines {
                if let raw = (beforeKJ.first(in: l) ?? afterKJ.first(in: l))?.groups[1], let v = Double(raw) {
                    add((v / 4.184).rounded(), 0.8)
                    break
                }
            }
        }
        return out.items
    }

    // MARK: Portion

    private static let notAPortion = Regex2(#"^(100|cent|g|gr|kg|ml|l|kcal|kj|jour|j)$"#)
    private static let trailingDe = Regex2(#"\s+(de|d)$"#)
    private static let portionPatterns = [
        Regex2(#"\b(?:par|pour|per)\s+(?:1\s+|une?\s+)?([a-z]{3,}(?:\s[a-z]{3,})?)\s*(?:de\s*|=\s*)?\(?\s*(\d+(?:\.\d+)?)\s*(?:g|gr|9)\b"#),
        Regex2(#"\b1\s+([a-z]{3,})\s*(?:=|:|de)\s*(\d+(?:\.\d+)?)\s*(?:g|gr)\b"#),
        Regex2(#"\b(serving) size\D.*\((\d+(?:\.\d+)?)\s*g\)"#),
        Regex2(#"\b(portion|part)\s+(?:de\s*)?\(?\s*(\d+(?:\.\d+)?)\s*(?:g|gr)\b"#),
    ]

    /// « par portion (40 g) », « pour 1 barre de 35 g », « 1 wrap = 62 g »…
    static func portion(_ lines: [String]) -> Portion? {
        for l in lines {
            for re in portionPatterns {
                guard let m = re.first(in: l), let n = m.groups[1], let g = m.groups[2].flatMap(Double.init) else { continue }
                let name = trailingDe.replace(n.trimmingCharacters(in: .whitespaces), "")
                if notAPortion.test(name) || g < 1 || g > 1000 || g == 100 { continue }
                return Portion(name: name, grams: g)
            }
        }
        return nil
    }

    // MARK: Vote entre les lectures

    /// Compare les lectures : vote par valeur, puis cohérence avec l'énergie.
    static func combine(_ readings: [LabelReading]) -> LabelValues {
        let keys: [(MacroKey, LabelField)] = [(.kcal, .kcal), (.prot, .prot), (.gluc, .gluc), (.lip, .lip), (.fibr, .fibr)]
        let sub: [LabelField: LabelField] = [.gluc: .sugars, .lip: .saturated]

        func votes(_ f: LabelField) -> [Candidate] {
            var v = CandidateList()
            for r in readings {
                // « dont » lu sur la même valeur que la ligne au-dessus : signe de lignes décalées, la lecture compte moins
                var factor = 1.0
                if let s = sub[f], let b = r.best(f), b == r.best(s) { factor = 0.5 }
                (r.candidates[f] ?? []).forEach { v.sum($0.value, $0.weight * factor * r.weight) }
            }
            return v.ranked
        }

        let cands: [[(Double?, Double)]] = keys.map { _, f in votes(f).prefix(4).map { ($0.value, $0.weight) } + [(nil, 0)] }
        // Valeur la plus lue pour « dont sucres » et « dont saturés », si elle est assez confirmée
        var subBest: [(index: Int, key: MacroKey, value: Double)] = []
        for (i, k) in keys.enumerated() {
            if let s = sub[k.1], let top = votes(s).first, top.weight >= 2 { subBest.append((i, k.0, top.value)) }
        }

        let bonus = max(2, Double(readings.count) / 2)
        var best: (score: Double, values: LabelValues)?

        func walk(_ i: Int, _ cur: LabelValues, _ score: Double) {
            guard i == keys.count else {
                for (v, n) in cands[i] {
                    var next = cur
                    next[keys[i].0] = v
                    walk(i + 1, next, score + n)
                }
                return
            }
            var s = score
            if let kcal = cur.kcal, let est = cur.estimatedKcal { s += abs(kcal - est) <= est * 0.1 + 8 ? bonus : -bonus }
            let grams = [cur.prot, cur.gluc, cur.lip, cur.fibr].reduce(0.0) { $0 + ($1 ?? 0) }
            if grams > 101 { s -= 5 }
            // Glucides ≥ dont sucres, lipides ≥ dont saturés. L'égalité est possible (lait : 4,7 / 4,7),
            // mais suspecte quand une valeur plus grande a aussi été lue.
            for sb in subBest {
                guard let c = cur[sb.key] else { continue }
                if c < sb.value { s -= bonus }
                else if c == sb.value, cands[sb.index].contains(where: { ($0.0 ?? 0) > sb.value && $0.1 >= 1 }) { s -= bonus / 2 }
            }
            if best == nil || s > best!.score { best = (s, cur) }
        }
        walk(0, LabelValues(), 0)

        var v = best?.values ?? LabelValues()
        // Énergie absente ou incohérente : on la recalcule
        if let est = v.estimatedKcal, v.kcal == nil || abs(v.kcal! - est) > est * 0.25 + 15 { v.kcal = est.rounded() }
        return v
    }

    /// L'IA peut inventer un chiffre. Une valeur que le texte reconnu ne contient pas n'est gardée que si deux lectures
    /// de l'IA la donnent et si les calories, lues dans le texte, confirment l'ensemble. Renvoie les valeurs à vider.
    static func unproven(_ v: LabelValues, rules: [LabelReading], ai: [LabelReading]) -> [MacroKey] {
        func count(_ readings: [LabelReading], _ f: LabelField, _ x: Double) -> Int {
            readings.filter { ($0.candidates[f] ?? []).contains { $0.value == x && $0.weight >= 1 } }.count
        }
        let fields: [(MacroKey, LabelField)] = [(.kcal, .kcal), (.prot, .prot), (.gluc, .gluc), (.lip, .lip), (.fibr, .fibr)]
        var energyAgrees = false
        if let kcal = v.kcal, let est = v.estimatedKcal, count(rules, .kcal, kcal) > 0 { energyAgrees = abs(kcal - est) <= est * 0.05 + 4 }
        return fields.compactMap { k, f in
            guard let x = v[k], count(rules, f, x) == 0 else { return nil }
            // Les fibres pèsent trop peu dans les calories pour être confirmées ainsi : il faut au moins avoir lu leur nom
            let named = k != .fibr || rules.contains(where: \.hasFibreLine)
            return energyAgrees && named && count(ai, f, x) >= 2 ? nil : k
        }
    }

    /// Lecture sûre : tout est trouvé, cohérent avec l'énergie, et chaque valeur a été lue telle quelle au moins deux fois.
    static func isConfident(_ v: LabelValues, _ readings: [LabelReading]) -> Bool {
        guard v.foundCount == LabelValues.main.count, let kcal = v.kcal, let est = v.estimatedKcal,
              abs(kcal - est) <= est * 0.1 + 8 else { return false }
        let fields: [(MacroKey, LabelField)] = [(.kcal, .kcal), (.prot, .prot), (.gluc, .gluc), (.lip, .lip)]
        return fields.allSatisfy { k, f in
            readings.filter { r in (r.candidates[f] ?? []).contains { $0.value == v[k] && $0.weight >= 1 } }.count >= 2
        }
    }
}

/// Résultat final : valeurs pour 100 g et portion éventuelle.
struct LabelResult: Equatable {
    var per100: LabelValues
    var portion: Portion?
    /// Les valeurs étaient données par portion et ont été ramenées à 100 g.
    var convertedFromPortion = false

    /// nil si aucune valeur n'a été trouvée. `ai` : lectures de la photo par Apple Intelligence.
    init?(readings rules: [LabelReading], ai: [LabelReading] = []) {
        let readings = rules + ai
        per100 = LabelParser.combine(readings)
        if !ai.isEmpty {
            for k in LabelParser.unproven(per100, rules: rules, ai: ai) { per100[k] = nil }
            if per100.kcal == nil { per100.kcal = LabelParser.combine(rules).kcal ?? per100.estimatedKcal?.rounded() }
        }
        guard per100.foundCount > 0 else { return nil }
        var counts: [(Portion, Int)] = []
        for p in readings.compactMap(\.portion) {
            if let i = counts.firstIndex(where: { $0.0 == p }) { counts[i].1 += 1 } else { counts.append((p, 1)) }
        }
        let top = counts.map(\.1).max()
        portion = counts.first { $0.1 == top }?.0
        if let p = portion, !readings.contains(where: \.has100) {
            convertedFromPortion = true
            for k in MacroKey.allCases { per100[k] = per100[k].map { ($0 * 100 / p.grams * 10).rounded() / 10 } }
        }
    }

    /// Macros pour une quantité en grammes (calories à l'unité, le reste au dixième).
    func macros(grams: Double) -> LabelValues {
        var out = LabelValues()
        for k in MacroKey.allCases {
            out[k] = per100[k].map { v in
                k == .kcal ? (v * grams / 100).rounded() : (v * grams / 100 * 10).rounded() / 10
            }
        }
        return out
    }
}
