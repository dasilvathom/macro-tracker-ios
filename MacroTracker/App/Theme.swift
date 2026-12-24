import SwiftUI
import UIKit

/// Couleurs de l'appli web, en clair et en sombre.
enum Theme {
    static let green = Color(hex: 0x1D9E75)
    static let blue = Color(hex: 0x378ADD)
    static let amber = Color(hex: 0xE07B1A)
    static let red = Color(hex: 0xE24B4A)
    /// Couleur unique des boutons, des icônes et des chiffres estimés (dépense, tendance du poids).
    /// Les autres couleurs sont réservées aux macros et aux alertes.
    static let accent = blue
    static let background = Color(light: 0xF5F5F0, dark: 0x111111)
    static let card = Color(light: 0xFFFFFF, dark: 0x1E1E1E)
    static let border = Color(light: 0xDCDCD4, dark: 0x3A3A3A)

    /// Déficit ou surplus : vert s'il va dans le sens de la période (sèche ou prise de masse), rouge sinon.
    static func balance(_ gap: Double, _ phase: Phase) -> Color { phase.isGood(gap) ? green : red }

    static func bar(_ k: MacroKey) -> Color {
        switch k {
        case .kcal, .gluc: return blue
        case .prot, .fibr: return green
        case .lip: return amber
        }
    }

    /// Couleur d'un dépassement : rouge pour les calories, vert quand dépasser est bon, orange sinon.
    static func over(_ k: MacroKey) -> Color {
        switch k {
        case .kcal: return red
        case .prot, .fibr: return green
        case .gluc, .lip: return amber
        }
    }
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

struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.border, lineWidth: 1))
    }
}

struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).accessibilityAddTraits(.isHeader)
    }
}

/// Champ avec son libellé au-dessus.
struct LabeledField: View {
    let label: String
    @Binding var text: String
    var decimal = true
    var placeholder = "0"
    /// Libellé et valeur centrés, pour les rangées de petits champs.
    var centered = false
    var focus: FocusState<FoodField?>.Binding?
    var field: FoodField?

    var body: some View {
        VStack(alignment: centered ? .center : .leading, spacing: 4) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            input
                .keyboardType(decimal ? .decimalPad : .default)
                .multilineTextAlignment(centered ? .center : .leading)
                .padding(.horizontal, centered ? 4 : 10)
                .frame(minHeight: 44)
                .background(Theme.background, in: RoundedRectangle(cornerRadius: 9))
                .accessibilityLabel(label)
        }
    }

    @ViewBuilder private var input: some View {
        if let focus, let field {
            TextField(placeholder, text: $text).focused(focus, equals: field)
        } else {
            TextField(placeholder, text: $text)
        }
    }
}

/// Champs du formulaire « Ajouter un aliment », dans l'ordre de saisie.
enum FoodField: Hashable {
    case name
    case macro(MacroKey)

    static let order: [FoodField] = [.name] + MacroKey.allCases.map(FoodField.macro)

    var next: FoodField? {
        guard let i = Self.order.firstIndex(of: self), i + 1 < Self.order.count else { return nil }
        return Self.order[i + 1]
    }
}

/// Champ numérique enregistré à chaque frappe. Vide = 0.
struct NumberField: View {
    let label: String
    let value: Double
    let onChange: (Double) -> Void
    @State private var text: String

    init(label: String, value: Double, onChange: @escaping (Double) -> Void) {
        self.label = label
        self.value = value
        self.onChange = onChange
        _text = State(initialValue: Format.value(value))
    }

    var body: some View {
        LabeledField(label: label, text: $text, centered: true)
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
