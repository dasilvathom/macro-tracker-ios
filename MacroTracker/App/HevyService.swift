import Foundation

/// Séances du jour et des 30 jours passés, lues directement chez Hevy avec la clé API de l'utilisateur (compte Hevy Pro).
@MainActor
final class HevyService: ObservableObject {
    @Published private(set) var connected = HevyKey.read() != nil
    @Published private(set) var loading = false
    @Published private(set) var error: String?
    @Published private var recent: [GymSession] = []
    private var loaded = false
    /// Type de chaque exercice déjà vu, gardé sur l'iPhone pour ne pas le redemander à chaque fois.
    private var kinds: [String: ExerciseKind] = {
        let saved = UserDefaults.standard.dictionary(forKey: kindsKey) as? [String: String] ?? [:]
        return saved.compactMapValues(ExerciseKind.init)
    }()

    private static let kindsKey = "hevyExerciseKinds"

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
        kinds = [:]
        UserDefaults.standard.removeObject(forKey: Self.kindsKey)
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
                let (data, response) = try await URLSession.shared.data(for: request("workouts", page: number, size: 10, key: key))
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
            await learnKinds(of: found, key: key)
            loaded = true
            recent = found.map { $0.classified(kinds) }
            return true
        } catch is DecodingError {
            error = "La réponse de Hevy est illisible."
        } catch {
            self.error = "Connexion à Hevy impossible. Vérifie ta connexion internet."
        }
        return false
    }

    /// Demande à Hevy les muscles des exercices encore inconnus. En cas d'échec, l'estimation les compte
    /// comme des exercices moyens, et l'app réessaie à la prochaine lecture.
    private func learnKinds(of sessions: [GymSession], key: String) async {
        var missing = Set(sessions.flatMap(\.exercises).map(\.templateID)).subtracting(kinds.keys)
        guard !missing.isEmpty else { return }
        var number = 1, pageCount = 1
        repeat {
            guard let (data, response) = try? await URLSession.shared.data(for: request("exercise_templates", page: number, size: 100, key: key)),
                  (response as? HTTPURLResponse)?.statusCode == 200,
                  let page = try? HevyResponse.kinds(from: data) else { break }
            for id in missing { if let kind = page.kinds[id] { kinds[id] = kind } }
            missing.subtract(page.kinds.keys)
            pageCount = page.pageCount
            number += 1
        } while !missing.isEmpty && number <= pageCount
        // Toute la liste a été lue : un exercice absent (supprimé, par exemple) ne sera jamais trouvé
        if number > pageCount { for id in missing { kinds[id] = .compound } }
        UserDefaults.standard.set(kinds.mapValues(\.rawValue), forKey: Self.kindsKey)
    }

    private func request(_ path: String, page: Int, size: Int, key: String) -> URLRequest {
        var request = URLRequest(url: URL(string: "https://api.hevyapp.com/v1/\(path)?page=\(page)&pageSize=\(size)")!)
        request.setValue(key, forHTTPHeaderField: "api-key")
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        return request
    }
}
