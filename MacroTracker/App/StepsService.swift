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
    /// Dernier poids et dernière taille trouvés dans Santé (vide sans accès à Santé).
    @Published private(set) var body = BodyMeasures()

    /// Pas faits pendant les séances Hevy du jour : leurs calories sont déjà dans celles de la séance.
    @Published private(set) var sessionSteps = 0

    private let pedometer = CMPedometer()
    #if SANTE
    private let health = HKHealthStore()
    #endif

    /// Demande l'accès si besoin (iOS ne pose la question qu'une fois par donnée), puis lit le poids et la taille.
    func readBody() async {
        #if SANTE
        guard await authorizeHealth() else { return }
        async let weight = latest(.bodyMass, unit: .gramUnit(with: .kilo))
        async let height = latest(.height, unit: .meterUnit(with: .centi))
        body = await BodyMeasures(weightKg: weight, heightCm: height)
        #endif
    }

    /// Lit les pas depuis minuit (dont ceux faits pendant les séances), et au passage le poids et la taille.
    func refresh(sessions: [GymSession]) async {
        if case .ready = state {} else { state = .loading }
        let now = Date()
        let start = Calendar.current.startOfDay(for: now)

        await readBody()

        #if SANTE
        // iOS ne dit jamais si la lecture a été refusée : on reçoit alors 0 pas, d'où le passage au podomètre
        if let n = await healthSteps(from: start, to: now), n > 0 {
            var during = 0
            for s in sessions { during += await healthSteps(from: s.start, to: s.end) ?? 0 }
            sessionSteps = min(during, n)
            state = .ready(steps: n, source: .health)
            return
        }
        #endif
        sessionSteps = 0

        guard CMPedometer.isStepCountingAvailable() else {
            state = .unavailable("Cet appareil ne compte pas les pas.")
            return
        }
        if let n = await pedometerSteps(from: start, to: now) {
            var during = 0
            for s in sessions { during += await pedometerSteps(from: s.start, to: s.end) ?? 0 }
            sessionSteps = min(during, n)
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
    private func authorizeHealth() async -> Bool {
        guard HKHealthStore.isHealthDataAvailable() else { return false }
        let types: Set<HKObjectType> = [
            HKQuantityType(.stepCount), HKQuantityType(.bodyMass), HKQuantityType(.height),
        ]
        do { try await health.requestAuthorization(toShare: [], read: types) } catch { return false }
        return true
    }

    /// La mesure la plus récente, ou nil (aucune mesure, ou lecture refusée : iOS ne fait pas la différence).
    private func latest(_ id: HKQuantityTypeIdentifier, unit: HKUnit) async -> Double? {
        await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: HKQuantityType(id),
                predicate: nil,
                limit: 1,
                sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)]
            ) { _, samples, _ in
                continuation.resume(returning: (samples?.first as? HKQuantitySample)?.quantity.doubleValue(for: unit))
            }
            health.execute(query)
        }
    }

    private func healthSteps(from start: Date, to end: Date) async -> Int? {
        guard HKHealthStore.isHealthDataAvailable() else { return nil }
        let type = HKQuantityType(.stepCount)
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
