import Foundation

enum Format {
    /// Nombre saisi au clavier (virgule ou point), ou nil si le champ est vide ou illisible.
    static func number(_ text: String) -> Double? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        guard let v = Double(t), v.isFinite, v >= 0 else { return nil }
        return v
    }

    static func roundToHalf(_ v: Double) -> Double { (v * 2).rounded() / 2 }

    /// Une décimale au plus, avec la virgule : 4,5 ou 12.
    static func value(_ v: Double, digits: Int = 1) -> String {
        let p = pow(10, Double(digits))
        let r = (v * p).rounded() / p
        if r == r.rounded() { return String(format: "%.0f", r == 0 ? 0 : r) }
        return String(format: "%.\(digits)f", r).replacingOccurrences(of: ".", with: ",")
    }

    /// Comme `value`, mais « ? » quand la valeur n'a pas été lue.
    static func optional(_ v: Double?, digits: Int = 1) -> String {
        v.map { value($0, digits: digits) } ?? "?"
    }
}

/// Dates sous la forme AAAA-MM-JJ, dans le fuseau du téléphone. L'ordre alphabétique est l'ordre des jours.
enum DateKey {
    private static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }

    static func from(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func date(_ key: String) -> Date? {
        let p = key.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        // Midi : un changement d'heure ne peut pas faire glisser la date.
        return calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: 12))
    }

    static func adding(_ days: Int, to key: String) -> String {
        guard let d = date(key), let r = calendar.date(byAdding: .day, value: days, to: d) else { return key }
        return from(r)
    }

    /// Les `count` jours avant `key`, du plus récent au plus ancien.
    static func before(_ key: String, count: Int) -> [String] { (1...count).map { adding(-$0, to: key) } }
}
