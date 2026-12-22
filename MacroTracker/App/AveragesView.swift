import SwiftUI

struct AveragesView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss

    private var journal: Journal { store.journal }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if journal.pastDays.isEmpty {
                        Text("Pas encore de jour passé. Les moyennes apparaîtront dès demain, à partir des 7 derniers jours.")
                            .foregroundStyle(.secondary).padding(.top, 40)
                    } else {
                        SectionTitle("Moyenne par jour")
                        average
                        SectionTitle("Jours comptés")
                        Text("Désactive un jour mal rempli pour le retirer de la moyenne.").font(.footnote).foregroundStyle(.secondary)
                        Card { ForEach(journal.pastDays, id: \.self, content: row) }
                    }
                }
                .padding(16)
            }
            .background(Theme.background)
            .navigationTitle("Moyennes sur 7 jours")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fermer") { dismiss() } } }
        }
    }

    @ViewBuilder private var average: some View {
        if let a = journal.average {
            MacroGrid(eaten: a.eaten.rounded, targets: a.targets.rounded, average: true)
            let excluded = journal.pastDays.count - a.days
            Text("Calculée sur \(a.days) jour\(a.days > 1 ? "s" : "") parmi les 7 derniers, sans aujourd'hui.\(excluded > 0 ? " \(excluded) jour\(excluded > 1 ? "s exclus" : " exclu")." : "") Les jours plus anciens sont effacés automatiquement.")
                .font(.footnote).foregroundStyle(.secondary)
        } else {
            Text("Tous les jours sont exclus. Active au moins un jour ci-dessous pour voir la moyenne.").foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private func row(_ key: String) -> some View {
        if let r = journal.history[key] {
            let t = r.totals
            Toggle(isOn: Binding(get: { !r.excluded }, set: { on in store.update { $0.setExcluded(!on, key) } })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text((DateKey.date(key) ?? Date()).formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "fr_FR"))).capitalizedFirst)
                    Text("\(Format.value(t.kcal)) kcal · \(Format.value(t.prot))P \(Format.value(t.gluc))G \(Format.value(t.lip))L").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}

private extension Macros {
    var rounded: Macros {
        var m = self
        for k in MacroKey.allCases { m[k] = self[k].rounded() }
        return m
    }
}
