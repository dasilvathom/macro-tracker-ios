import Foundation

/// Séances du jour et des 30 jours passés, lues directement chez Hevy avec la clé API de l'utilisateur (compte Hevy Pro).
@MainActor
final class HevyService: ObservableObject {
    @Published private(set) var connected = HevyKey.read() != nil
    @Published private(set) var loading = false
    @Published private(set) var error: String?
    @Published private var recent: [GymSession] = []
    private var loaded = false

    private static let maxPages = 5

    var today: [GymSession] {
        recent.filter { Calendar.current.isDateInToday($0.start) }.sorted { $0.start < $1.start }
    }

    /// nil tant que Hevy n'a pas répondu : « pas de séance » serait faux.
    func past(before today: String, days: Int = Journal.historyDays) -> [GymSession]? {
        loaded ? recent.past(before: today, days: days) : nil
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
        loaded = false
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
        do {
            // Hevy donne les séances de la plus récente à la plus ancienne, 10 au plus par page
            let oldest = DateKey.adding(-Activity.days, to: DateKey.from(Date()))
            var found: [GymSession] = []
            for number in 1...Self.maxPages {
                let (data, response) = try await URLSession.shared.data(for: request(page: number, key: key))
                switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
                case 200:
                    break
                case 401, 403:
                    error = "Hevy refuse cette clé. Vérifie-la, et vérifie que ton abonnement Hevy Pro est actif."
                    return false
                case let code:
                    error = "Hevy ne répond pas correctement (erreur \(code)). Réessaie plus tard."
                    return false
                }
                let page = try HevyResponse.page(from: data)
                found += page.sessions
                if number >= page.pageCount { break }
                if let last = page.sessions.last, DateKey.from(last.start) < oldest { break }
            }
            loaded = true
            recent = found
            return true
        } catch is DecodingError {
            error = "La réponse de Hevy est illisible."
        } catch {
            self.error = "Connexion à Hevy impossible. Vérifie ta connexion internet."
        }
        return false
    }

    private func request(page: Int, key: String) -> URLRequest {
        var request = URLRequest(url: URL(string: "https://api.hevyapp.com/v1/workouts?page=\(page)&pageSize=10")!)
        request.setValue(key, forHTTPHeaderField: "api-key")
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        return request
    }
}
