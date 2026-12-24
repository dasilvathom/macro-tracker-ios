import SwiftUI
import UIKit

/// Couleurs de Kalo, en clair et en sombre.
/// Une couleur par valeur suivie. Le vert et le rouge sont réservés aux bonnes et aux mauvaises nouvelles.
enum Theme {
    static let background = Color(light: 0xECEFF5, dark: 0x0B1024)
    static let card = Color(light: 0xFFFFFF, dark: 0x171E3B)
    static let soft = Color(light: 0xE3E7F0, dark: 0x252E54)
    static let ink = Color(light: 0x141B38, dark: 0xF3F5FC)
    static let secondary = Color(light: 0x59607A, dark: 0xA9B1CE)

    /// Grand panneau foncé en haut de l'accueil et de « 7 jours ».
    static let hero = Color(light: 0x17224D, dark: 0x222D61)
    static let heroSecondary = Color(hex: 0xC3CAE6)
    static let heroGhost = Color(light: 0x33407A, dark: 0x3D4A86)
    static let heroGood = Color(hex: 0x8FF0C6)
    static let heroBad = Color(hex: 0xFFA9A5)

    /// Boutons ordinaires et choix sélectionnés.
    static let action = Color(light: 0x17224D, dark: 0xF3F5FC)
    static let onAction = Color(light: 0xFFFFFF, dark: 0x141B38)
    /// Bouton +, et boutons qui ajoutent un aliment.
    static let add = Color(hex: 0xFF6B2C)
    static let onAdd = Color(hex: 0x141B38)
    static let switchOn = Color(light: 0x17224D, dark: 0x6F80D6)

    static let good = Color(light: 0x0E7350, dark: 0x63DBA9)
    static let goodBackground = Color(light: 0xD6F2E5, dark: 0x143D34)
    static let bad = Color(light: 0xBF2A2A, dark: 0xFF9490)
    static let badBackground = Color(light: 0xFCE1E0, dark: 0x4B2030)

    /// Dépense : de base, pas, séance.
    static let base = Color(light: 0x8D97B8, dark: 0x56628F)
    static let walk = Color(light: 0x4F5E94, dark: 0x8E9CD0)
    static let gym = Color(light: 0x17224D, dark: 0xDDE3FA)

    /// Couleur pleine : jauges et barres.
    static func fill(_ k: MacroKey) -> Color {
        switch k {
        case .kcal: return Color(light: 0xFF6B2C, dark: 0xFF7C42)
        case .prot: return Color(light: 0x7B5CF0, dark: 0x8F74F7)
        case .gluc: return Color(light: 0xF2B01E, dark: 0xF5BC3A)
        case .lip: return Color(light: 0xF0609A, dark: 0xF472A8)
        case .fibr: return Color(light: 0x1FA8A0, dark: 0x2FBDB4)
        }
    }

    /// Même couleur, assez contrastée pour du texte.
    static func text(_ k: MacroKey) -> Color {
        switch k {
        case .kcal: return Color(light: 0xB8430A, dark: 0xFF9F73)
        case .prot: return Color(light: 0x5F3FD6, dark: 0xB8A6FF)
        case .gluc: return Color(light: 0x7D5700, dark: 0xF5C95C)
        case .lip: return Color(light: 0xB32A64, dark: 0xFF9CC2)
        case .fibr: return Color(light: 0x0A6C67, dark: 0x62D6CE)
        }
    }

    /// Même couleur, très claire : fond des jauges et des champs.
    static func tint(_ k: MacroKey) -> Color {
        switch k {
        case .kcal: return Color(light: 0xFFE9DF, dark: 0x3A2430)
        case .prot: return Color(light: 0xE9E4FD, dark: 0x2A2858)
        case .gluc: return Color(light: 0xFCF0CF, dark: 0x35301F)
        case .lip: return Color(light: 0xFDE3ED, dark: 0x3A2342)
        case .fibr: return Color(light: 0xD8F1EF, dark: 0x173844)
        }
    }

    /// Dépasser l'objectif est une bonne nouvelle pour les protéines et les fibres.
    static func overIsGood(_ k: MacroKey) -> Bool { k == .prot || k == .fibr }
}

extension Color {
    init(hex: UInt32) { self.init(UIColor(hex: hex)) }
    init(light: UInt32, dark: UInt32) {
        self.init(UIColor { UIColor(hex: $0.userInterfaceStyle == .dark ? dark : light) })
    }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension Font {
    /// Chiffres : étroits et très gras.
    static func figure(_ style: Font.TextStyle) -> Font { .system(style).weight(.heavy).width(.condensed) }
    static func figure(size: CGFloat) -> Font { .system(size: size, weight: .heavy).width(.condensed) }
}

extension Double {
    /// Nombre affiché : une décimale au plus, milliers séparés. 1 700 ou 153,5.
    var shown: String { formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "fr_FR"))) }
    /// Sans décimale.
    var whole: String { Int(rounded()).shown }
}

extension Int {
    var shown: String { formatted(.number.locale(Locale(identifier: "fr_FR"))) }
}

// MARK: Blocs communs

struct Card<Content: View>: View {
    var spacing: CGFloat = 12
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: spacing) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

struct CardTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.headline.weight(.bold)).accessibilityAddTraits(.isHeader) }
}

/// Titre d'un écran, avec un bouton à droite si besoin.
struct ScreenHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing
    var body: some View {
        HStack {
            Text(title).font(.title.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            trailing
        }
        .frame(minHeight: 44)
    }
}

extension ScreenHeader where Trailing == EmptyView {
    init(title: String) { self.init(title: title) { EmptyView() } }
}

/// Bonne ou mauvaise nouvelle, sur fond vert ou rouge.
struct StatePill: View {
    let text: String
    let good: Bool
    var body: some View {
        Text(text)
            .font(.subheadline.weight(.bold)).lineLimit(1)
            .foregroundStyle(good ? Theme.good : Theme.bad)
            .padding(.horizontal, 9).padding(.vertical, 2)
            .background(good ? Theme.goodBackground : Theme.badBackground, in: Capsule())
    }
}

struct Note: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.subheadline).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

/// Bouton pleine largeur.
struct WideButton: ButtonStyle {
    var background = Theme.action
    var foreground = Theme.onAction
    var height: CGFloat = 54
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.bold)).lineLimit(1).minimumScaleFactor(0.8)
            .foregroundStyle(foreground)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.4)
            .contentShape(Rectangle())
    }
}

extension ButtonStyle where Self == WideButton {
    static var wide: WideButton { WideButton() }
    static var wideAdd: WideButton { WideButton(background: Theme.add, foreground: Theme.onAdd) }
    static var wideSoft: WideButton { WideButton(background: Theme.background, foreground: Theme.ink, height: 46) }
    static var wideDelete: WideButton { WideButton(background: Theme.background, foreground: Theme.bad, height: 46) }
}

/// Bouton rond avec une icône.
struct RoundButton: View {
    let symbol: String
    let label: String
    var background = Theme.card
    var foreground = Theme.ink
    var size: CGFloat = 44
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.body.weight(.semibold)).foregroundStyle(foreground)
                .frame(width: size, height: size).background(background, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Choix entre quelques réponses courtes.
struct ChoiceBar<Value: Hashable>: View {
    let choices: [(Value, String)]
    let selected: Value?
    let onSelect: (Value) -> Void

    var body: some View {
        HStack(spacing: 6) {
            ForEach(choices, id: \.0) { c in
                let on = c.0 == selected
                Button { onSelect(c.0) } label: {
                    Text(c.1).font(.callout.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundStyle(on ? Theme.onAction : Theme.ink)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(on ? Theme.action : Theme.background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

// MARK: Flamme et jauges

/// La flamme du logo.
struct FlameShape: Shape {
    static let ratio: CGFloat = 60 / 86

    func path(in rect: CGRect) -> Path {
        // Tracé du logo : x de 40 à 100, y de 28 à 114
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + (x - 40) / 60 * rect.width, y: rect.minY + (y - 28) / 86 * rect.height)
        }
        var path = Path()
        path.move(to: p(70, 28))
        path.addCurve(to: p(100, 84), control1: p(74, 48), control2: p(100, 58))
        // Demi-cercle du bas, en deux courbes
        let c: CGFloat = 30 * 0.5523
        path.addCurve(to: p(70, 114), control1: p(100, 84 + c), control2: p(70 + c, 114))
        path.addCurve(to: p(40, 84), control1: p(70 - c, 114), control2: p(40, 84 + c))
        path.addCurve(to: p(52, 52), control1: p(40, 70), control2: p(48, 64))
        path.addCurve(to: p(64, 59), control1: p(56, 62), control2: p(61, 63))
        path.addCurve(to: p(70, 28), control1: p(68, 51), control2: p(66, 38))
        path.closeSubpath()
        return path
    }
}

/// Flamme remplie depuis le bas : pleine quand l'objectif de calories est atteint.
struct FlameGauge: View {
    let ratio: Double
    let height: CGFloat

    var body: some View {
        let filled = height * min(max(ratio, 0), 1)
        ZStack(alignment: .bottom) {
            FlameShape().fill(Theme.heroGhost)
            FlameShape().fill(Theme.fill(.kcal))
                .mask(alignment: .bottom) { Rectangle().frame(height: filled) }
        }
        .frame(width: height * FlameShape.ratio, height: height)
        .animation(.easeOut(duration: 0.5), value: ratio)
        .accessibilityHidden(true)
    }
}

/// Part de l'objectif atteinte, de 0 à 1.
func reached(_ value: Double, _ target: Double) -> Double {
    target > 0 ? min(value / target, 1) : (value > 0 ? 1 : 0)
}

/// Jauge verticale d'une macro, avec le mangé, l'objectif et ce qui reste ou dépasse.
struct MacroGauge: View {
    let key: MacroKey
    let eaten: Double
    let target: Double
    private let height: CGFloat = 118

    var body: some View {
        let over = eaten > target
        let gap = abs(target - eaten)
        VStack(alignment: .leading, spacing: 5) {
            Text(key.name).font(.subheadline.weight(.bold)).foregroundStyle(Theme.text(key))
            ZStack(alignment: .bottom) {
                Theme.tint(key)
                RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.fill(key)).frame(height: height * reached(eaten, target))
            }
            .frame(height: height)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .animation(.easeOut(duration: 0.5), value: eaten)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(eaten.shown).font(.figure(.title))
                Text("g").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.secondary)
            }
            Text("sur \(target.shown)").font(.footnote.weight(.medium)).foregroundStyle(Theme.secondary)
            Group {
                if over {
                    StatePill(text: "+\(gap.shown)", good: Theme.overIsGood(key))
                } else {
                    Text("reste \(gap.shown)").font(.footnote.weight(.medium)).foregroundStyle(Theme.secondary)
                }
            }
            .frame(minHeight: 24)
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(key.name)
        .accessibilityValue("\(eaten.shown) g sur \(target.shown), \(gap.shown) \(over ? "en plus" : "restants")")
    }
}

/// Barre découpée en parts proportionnelles.
struct PartsBar: View {
    let parts: [(value: Double, color: Color)]
    var height: CGFloat = 8
    var radius: CGFloat = 4

    var body: some View {
        let shown = parts.filter { $0.value > 0 }
        let total = shown.reduce(0) { $0 + $1.value }
        GeometryReader { g in
            let room = max(g.size.width - 2 * CGFloat(max(shown.count - 1, 0)), 0)
            HStack(spacing: 2) {
                ForEach(shown.indices, id: \.self) { i in
                    shown[i].color.frame(width: room * shown[i].value / total)
                }
            }
        }
        .frame(height: height)
        .background(shown.isEmpty ? Theme.soft : .clear)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// Part des calories venant des protéines, des glucides et des lipides.
struct MacroSplit: View {
    let macros: Macros
    var height: CGFloat = 8
    var body: some View {
        PartsBar(parts: [(macros.prot * 4, Theme.fill(.prot)), (macros.gluc * 4, Theme.fill(.gluc)), (macros.lip * 9, Theme.fill(.lip))],
                 height: height, radius: height / 2)
    }
}

/// « P 30  G 2  L 2,5  Fib 5,5 », chaque valeur dans sa couleur.
struct MacroLine: View {
    let macros: Macros
    var font: Font = .footnote.weight(.bold)

    var body: some View {
        HStack(spacing: 10) {
            part("P", .prot); part("G", .gluc); part("L", .lip); part("Fib", .fibr)
        }
        .font(font).lineLimit(1).minimumScaleFactor(0.7)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([MacroKey.prot, .gluc, .lip, .fibr].map { "\($0.name) \(macros[$0].shown) g" }.joined(separator: ", "))
    }

    private func part(_ short: String, _ k: MacroKey) -> some View {
        Text("\(short) \(macros[k].shown)").foregroundStyle(Theme.text(k))
    }
}

// MARK: Champs

/// Champs du formulaire « À la main », dans l'ordre de saisie.
enum FoodField: Hashable {
    case name
    case macro(MacroKey)

    static let order: [FoodField] = [.name] + MacroKey.allCases.map(FoodField.macro)

    var next: FoodField? {
        guard let i = Self.order.firstIndex(of: self), i + 1 < Self.order.count else { return nil }
        return Self.order[i + 1]
    }
}

/// Champ de texte avec son libellé au-dessus.
struct TextRow: View {
    let label: String
    @Binding var text: String
    var placeholder = ""
    var keyboard = UIKeyboardType.default

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.footnote.weight(.bold)).foregroundStyle(Theme.secondary)
            TextField(placeholder, text: $text)
                .keyboardType(keyboard)
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .background(Theme.background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityLabel(label)
        }
    }
}

/// Champ d'une macro, dans sa couleur.
struct MacroField: View {
    let key: MacroKey
    @Binding var text: String
    var focus: FocusState<FoodField?>.Binding?

    var body: some View {
        VStack(spacing: 0) {
            Text(key.short).font(.footnote.weight(.bold)).foregroundStyle(Theme.text(key)).accessibilityHidden(true)
            input
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.center)
                .font(.figure(.title2)).minimumScaleFactor(0.6)
                .frame(minHeight: 36)
                .accessibilityLabel(key.name)
        }
        .padding(.horizontal, 3).padding(.top, 8).padding(.bottom, 4)
        .frame(maxWidth: .infinity)
        .background(Theme.tint(key), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    @ViewBuilder private var input: some View {
        if let focus {
            TextField("0", text: $text).focused(focus, equals: .macro(key))
        } else {
            TextField("0", text: $text)
        }
    }
}

/// Champ enregistré à chaque frappe. Vide = 0.
struct SavedMacroField: View {
    let key: MacroKey
    let value: Double
    let onChange: (Double) -> Void
    @State private var text: String

    init(key: MacroKey, value: Double, onChange: @escaping (Double) -> Void) {
        self.key = key
        self.value = value
        self.onChange = onChange
        _text = State(initialValue: Format.value(value))
    }

    var body: some View {
        MacroField(key: key, text: $text)
            .onChange(of: text) { t in
                let v = Format.number(t) ?? 0
                if v != value { onChange(v) }
            }
            .onChange(of: value) { v in
                // Changement venu d'ailleurs (« Rétablir ») : on met le champ à jour
                if (Format.number(text) ?? 0) != v { text = Format.value(v) }
            }
    }
}

struct MacroFields: View {
    let values: Macros
    let onChange: (MacroKey, Double) -> Void
    var body: some View {
        HStack(spacing: 6) {
            ForEach(MacroKey.allCases) { k in SavedMacroField(key: k, value: values[k]) { onChange(k, $0) } }
        }
    }
}

extension View {
    /// Bouton « OK » au-dessus du pavé numérique, qui n'a pas de touche pour se fermer.
    func keyboardDone() -> some View {
        toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("OK") { UIApplication.shared.endEditing() }
            }
        }
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

extension UIApplication {
    func endEditing() { sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
}
