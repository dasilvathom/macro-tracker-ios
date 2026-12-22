import CoreMotion
import Foundation
#if SANTE
import HealthKit
#endif

/// Pas du jour. Source : l'app Santé si cette version y a accès (pas de l'iPhone et de l'Apple Watch),
/// sinon le podomètre de l'iPhone, qui ne demande aucune autorisation spéciale d'Apple.
@MainActor
final class StepsService: ObservableObject {
    enum Source: String {
        case health = "Santé"
        case pedometer = "podomètre de l'iPhone"
    }

    enum State: Equatable {
        case idle
        case loading
        case ready(steps: Int, source: Source)
        case unavailable(String)
    }

    @Published private(set) var state: State = .idle

    private let pedometer = CMPedometer()
    #if SANTE
    private let health = HKHealthStore()
    #endif

    /// Demande l'accès si besoin (iOS n'affiche la question qu'une fois), puis lit les pas depuis minuit.
    func refresh() async {
        if case .ready = state {} else { state = .loading }
        let now = Date()
        let start = Calendar.current.startOfDay(for: now)

        #if SANTE
        // iOS ne dit jamais si la lecture a été refusée : on reçoit alors 0 pas, d'où le passage au podomètre
        if let n = await healthSteps(from: start, to: now), n > 0 {
            state = .ready(steps: n, source: .health)
            return
        }
        #endif

        guard CMPedometer.isStepCountingAvailable() else {
            state = .unavailable("Cet appareil ne compte pas les pas.")
            return
        }
        if let n = await pedometerSteps(from: start, to: now) {
            state = .ready(steps: n, source: .pedometer)
        } else {
            switch CMPedometer.authorizationStatus() {
            case .denied, .restricted:
                state = .unavailable("Accès aux pas refusé. Autorise « Mouvements et forme » pour Macros dans les Réglages de l'iPhone.")
            default:
                state = .unavailable("Lecture des pas impossible pour le moment.")
            }
        }
    }

    private func pedometerSteps(from start: Date, to end: Date) async -> Int? {
        await withCheckedContinuation { continuation in
            pedometer.queryPedometerData(from: start, to: end) { data, _ in
                continuation.resume(returning: data?.numberOfSteps.intValue)
            }
        }
    }

    #if SANTE
    private func healthSteps(from start: Date, to end: Date) async -> Int? {
        guard HKHealthStore.isHealthDataAvailable() else { return nil }
        let type = HKQuantityType(.stepCount)
        do { try await health.requestAuthorization(toShare: [], read: [type]) } catch { return nil }
        return await withCheckedContinuation { continuation in
            // La somme de Santé ne compte pas deux fois les pas vus par l'iPhone et par la montre
            let query = HKStatisticsQuery(
                quantityType: type,
                quantitySamplePredicate: HKQuery.predicateForSamples(withStart: start, end: end),
                options: .cumulativeSum
            ) { _, result, _ in
                continuation.resume(returning: result?.sumQuantity().map { Int($0.doubleValue(for: .count())) })
            }
            health.execute(query)
        }
    }
    #endif
}
