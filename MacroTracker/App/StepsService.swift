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

    /// Pas des jours passés, sans ceux faits pendant les séances. Un jour absent n'a pas pu être lu.
    @Published private(set) var pastWalk: [String: Int] = [:]

    /// Pesées des 30 derniers jours trouvées dans Santé. nil tant qu'elles n'ont pas été lues.
    @Published private(set) var weighIns: [WeighIn]?
    /// Heure de la dernière lecture des pesées.
    @Published private(set) var weighInsReadAt: Date?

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

    /// Lit les pesées des 30 derniers jours. Vide sans accès à Santé.
    func readWeighIns() async {
        var found: [WeighIn] = []
        #if SANTE
        if await authorizeHealth() { found = await weights(since: Date().addingTimeInterval(-31 * 86400)) }
        #endif
        if !Task.isCancelled {
            weighIns = found
            weighInsReadAt = Date()
        }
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
                state = .unavailable("Accès aux pas refusé. Autorise « Mouvements et forme » pour Kalo dans les Réglages de l'iPhone.")
            default:
                state = .unavailable("Lecture des pas impossible pour le moment.")
            }
        }
    }

    /// Lit les pas de jours passés, dans Santé si elle répond, sinon avec le podomètre.
    func readPast(days: [String], sessions: [GymSession]) async {
        #if SANTE
        if await authorizeHealth() {
            let found = await past(days, sessions, read: healthSteps)
            // Que des zéros : lecture sans doute refusée, comme pour les pas du jour
            if found.values.contains(where: { $0 > 0 }) {
                if !Task.isCancelled { pastWalk = found }
                return
            }
        }
        #endif
        guard CMPedometer.isStepCountingAvailable() else { return }
        // L'iPhone ne garde que 7 jours de pas : le jour le plus ancien serait incomplet
        let limit = Date().addingTimeInterval(-7 * 86400)
        let complete = days.filter { key in DateKey.date(key).map { Calendar.current.startOfDay(for: $0) >= limit } ?? false }
        let found = await past(complete, sessions, read: pedometerSteps)
        if !Task.isCancelled { pastWalk = found }
    }

    private func past(_ days: [String], _ sessions: [GymSession], read: (Date, Date) async -> Int?) async -> [String: Int] {
        var result: [String: Int] = [:]
        for key in days {
            guard let noon = DateKey.date(key), let day = Calendar.current.dateInterval(of: .day, for: noon),
                  let n = await read(day.start, day.end) else { continue }
            var during = 0
            for s in sessions where DateKey.from(s.start) == key { during += await read(s.start, s.end) ?? 0 }
            result[key] = max(n - during, 0)
        }
        return result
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

    private func weights(since start: Date) async -> [WeighIn] {
        await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: HKQuantityType(.bodyMass),
                predicate: HKQuery.predicateForSamples(withStart: start, end: nil),
                limit: HKObjectQueryNoLimit,
                sortDescriptors: nil
            ) { _, samples, _ in
                continuation.resume(returning: (samples ?? []).compactMap { $0 as? HKQuantitySample }.map {
                    WeighIn(date: $0.startDate, kg: $0.quantity.doubleValue(for: .gramUnit(with: .kilo)))
                })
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
