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
