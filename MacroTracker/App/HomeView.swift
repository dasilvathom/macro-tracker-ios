import SwiftUI

/// Aujourd'hui : calories restantes, macros, bilan mangé et dépensé, journal.
struct HomeView: View {
    let pastRead: Bool
    @EnvironmentObject private var store: Store

    private var journal: Journal { store.journal }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if store.saveFailed {
                    Text("L'enregistrement a échoué. Vérifie l'espace libre sur l'iPhone.").font(.footnote).foregroundStyle(Theme.bad)
                }
                ScreenHeader(title: title) { dayPicker }
                CaloriesPanel(eaten: journal.totals.kcal, target: journal.targets.kcal)
                gauges
                BalanceCard(pastRead: pastRead)
                log
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
        }
    }

    private var title: String {
        let d = DateKey.date(journal.date) ?? Date()
        return d.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(Locale(identifier: "fr_FR"))).capitalizedFirst
    }

    private var dayPicker: some View {
        let settings = journal.settings, name = settings.label(for: journal.day)
        return Menu {
            Picker("Type de jour", selection: Binding(get: { journal.day }, set: { d in store.update { $0.setDay(d) } })) {
                ForEach(settings.visibleDays) { Text(settings.label(for: $0)).tag($0) }
            }
        } label: {
            HStack(spacing: 6) {
                Text(name).font(.callout.weight(.bold)).lineLimit(1)
                Image(systemName: "chevron.down").font(.caption.weight(.bold))
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(Theme.card, in: Capsule())
        }
        .accessibilityLabel("Type de jour : \(name)")
    }

    private var gauges: some View {
        HStack(alignment: .top, spacing: 10) {
            ForEach([MacroKey.prot, .gluc, .lip, .fibr]) { k in
                MacroGauge(key: k, eaten: journal.totals[k], target: journal.targets[k])
            }
        }
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var log: some View {
        Card(spacing: 8) {
            let n = journal.foods.count
            HStack {
                CardTitle("Journal")
                Spacer()
                if n > 0 { Text("\(n) aliment\(n > 1 ? "s" : "")").font(.subheadline).foregroundStyle(Theme.secondary) }
            }
            if n == 0 { Note("Aucun aliment aujourd'hui. Touche + pour en ajouter un.") }
            ForEach(journal.foods) { f in
                HStack(spacing: 4) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(f.name).font(.body.weight(.semibold))
                        MacroLine(macros: f.macros)
                    }
                    Spacer(minLength: 8)
                    Text(f.macros.kcal.shown).font(.figure(.title2)).accessibilityLabel("\(f.macros.kcal.shown) kcal")
                    Button { store.update { $0.remove(f.id) } } label: {
                        Image(systemName: "xmark").font(.footnote.weight(.semibold)).foregroundStyle(Theme.secondary)
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Supprimer \(f.name)")
                }
                .padding(.trailing, -12)
            }
        }
    }
}

/// Calories restantes, et la flamme qui se remplit.
struct CaloriesPanel: View {
    let eaten: Double
    let target: Double

    var body: some View {
        let over = eaten > target
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(over ? "En trop" : "Il reste").font(.headline)
                Text(abs(target - eaten).shown).font(.figure(size: 100)).foregroundStyle(.white)
                    .lineLimit(1).minimumScaleFactor(0.4)
                Text("\(eaten.shown) sur \(target.shown) kcal").font(.headline).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(Theme.heroSecondary)
            Spacer(minLength: 12)
            FlameGauge(ratio: reached(eaten, target), height: 156)
        }
        .padding(.horizontal, 24).padding(.vertical, 20)
        .background(Theme.hero, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Calories")
        .accessibilityValue("\(abs(target - eaten).shown) \(over ? "en trop" : "restantes"), \(eaten.shown) sur \(target.shown)")
    }
}
