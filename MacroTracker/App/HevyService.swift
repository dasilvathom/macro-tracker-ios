import Foundation

/// Séances du jour, lues directement chez Hevy avec la clé API de l'utilisateur (compte Hevy Pro).
@MainActor
final class HevyService: ObservableObject {
    @Published private(set) var connected = HevyKey.read() != nil
    @Published private(set) var loading = false
    @Published private(set) var error: String?
    @Published private var recent: [GymSession] = []

    var today: [GymSession] {
        recent.filter { Calendar.current.isDateInToday($0.start) }.sorted { $0.start < $1.start }
    }

    /// Essaie la clé et ne la garde que si Hevy l'accepte.
    func connect(key: String) async -> Bool {
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, await load(key: key) else { return false }
        guard HevyKey.save(key) else {
            error = "La clé n'a pas pu être enregistrée dans le trousseau de l'iPhone."
            return false
        }
        connected = true
        return true
    }

    func disconnect() {
        HevyKey.delete()
        connected = false
        recent = []
        error = nil
    }

    func refresh() async {
        guard let key = HevyKey.read() else { return }
        connected = true
        _ = await load(key: key)
    }

    private func load(key: String) async -> Bool {
        loading = true
        error = nil
        defer { loading = false }
        var request = URLRequest(url: URL(string: "https://api.hevyapp.com/v1/workouts?page=1&pageSize=10")!)
        request.setValue(key, forHTTPHeaderField: "api-key")
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
            case 200:
                recent = try HevyResponse.sessions(from: data)
                return true
            case 401, 403:
                error = "Hevy refuse cette clé. Vérifie-la, et vérifie que ton abonnement Hevy Pro est actif."
            case let code:
                error = "Hevy ne répond pas correctement (erreur \(code)). Réessaie plus tard."
            }
        } catch is DecodingError {
            error = "La réponse de Hevy est illisible."
        } catch {
            self.error = "Connexion à Hevy impossible. Vérifie ta connexion internet."
        }
        return false
    }
}
