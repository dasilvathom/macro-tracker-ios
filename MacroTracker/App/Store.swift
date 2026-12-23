import Foundation
import SwiftUI

/// Garde le journal en mémoire et l'enregistre sur l'iPhone à chaque changement.
@MainActor
final class Store: ObservableObject {
    @Published private(set) var journal: Journal
    @Published var saveFailed = false

    private let file: URL

    init(file: URL = Store.defaultFile) {
        self.file = file
        let today = DateKey.from(Date())
        if let data = try? Data(contentsOf: file) {
            if let saved = try? JSONDecoder().decode(Journal.self, from: data) {
                journal = saved
            } else {
                // Fichier illisible : on le met de côté au lieu de l'écraser
                let backup = file.deletingPathExtension().appendingPathExtension("illisible.json")
                try? FileManager.default.removeItem(at: backup)
                try? FileManager.default.moveItem(at: file, to: backup)
                journal = Journal(today: today)
            }
        } else {
            journal = Journal(today: today)
        }
        refreshDay()
    }

    nonisolated static var defaultFile: URL {
        URL.applicationSupportDirectory.appendingPathComponent("journal.json")
    }

    /// Applique un changement puis enregistre. Si minuit est passé, on change d'abord de jour.
    func update(_ change: (inout Journal) -> Void) {
        var j = journal
        j.rollOver(to: DateKey.from(Date()))
        change(&j)
        journal = j
        save()
    }

    /// Met à jour les pas, puis le poids et la taille si Santé les donne.
    func refresh(_ steps: StepsService) async {
        await steps.refresh()
        apply(steps.body)
    }

    /// Active les pas si le poids et la taille sont connus. Renvoie false s'il faut les demander.
    func activate(_ steps: StepsService) async -> Bool {
        await steps.readBody()
        apply(steps.body)
        let s = journal.settings
        guard StepCalories(steps: 0, weightKg: s.weightKg, heightCm: s.heightCm) != nil else { return false }
        update { $0.setSteps(enabled: true) }
        await refresh(steps)
        return true
    }

    private func apply(_ body: BodyMeasures) {
        var j = journal
        j.applyHealth(body)
        if j != journal { update { $0.applyHealth(body) } }
    }

    func refreshDay() {
        if journal.date != DateKey.from(Date()) { update { _ in } }
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(journal).write(to: file, options: .atomic)
            saveFailed = false
        } catch {
            saveFailed = true
        }
    }
}
