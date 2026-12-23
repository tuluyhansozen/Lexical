import Foundation
import SwiftData

public enum StatsPeriod: Int, CaseIterable {
    case week
    case month
    case year

    public var days: Int {
        switch self {
        case .week: return 7
        case .month: return 35
        case .year: return 365
        }
    }

    public var label: String {
        switch self {
        case .week: return String(localized: "Week", bundle: .lexicalCore)
        case .month: return String(localized: "Month", bundle: .lexicalCore)
        case .year: return String(localized: "Year", bundle: .lexicalCore)
        }
    }

}

public struct HeatmapPoint: Identifiable {
    public let date: Date
    public let count: Int

    public var id: Date {
        Calendar.current.startOfDay(for: date)
    }

    public init(date: Date, count: Int) {
        self.date = date
        self.count = count
    }
}

public struct StatsSnapshot {
    /// True when the learner has no interactive history at all.
    public var isEmpty: Bool {
        acquiredCount == 0 && curvePoints.isEmpty && heatmap.allSatisfy { $0.count == 0 }
    }

    public let acquiredCount: Int
    public let todayAcquired: Int
    public let periodAcquired: Int
    public let retentionRate: Double
    public let streak: Int
    public let curvePoints: [(Double, Double)]
    public let heatmap: [HeatmapPoint]

    public var retentionLabel: String {
        switch retentionRate {
        case 0.8...: return String(localized: "Stable", bundle: .lexicalCore)
        case 0.5..<0.8: return String(localized: "Rising", bundle: .lexicalCore)
        case 0.0..<0.1: return String(localized: "New", bundle: .lexicalCore)
        default: return String(localized: "Declining", bundle: .lexicalCore)
        }
    }

    public init(
        acquiredCount: Int,
        todayAcquired: Int = 0,
        periodAcquired: Int = 0,
        retentionRate: Double,
        streak: Int,
        curvePoints: [(Double, Double)],
        heatmap: [HeatmapPoint]
    ) {
        self.acquiredCount = acquiredCount
        self.todayAcquired = todayAcquired
        self.periodAcquired = periodAcquired
        self.retentionRate = retentionRate
        self.streak = streak
        self.curvePoints = curvePoints
        self.heatmap = heatmap
    }
}

/// Service to calculate user learning statistics.
@MainActor
public enum StatsServiceError: Error, Equatable {
    case fetchFailed(String)
}

public class StatsService {
    private let modelContext: ModelContext
    /// Test seam: the only way review events enter the service.
    private let eventSource: (String) throws -> [ReviewEvent]

    public init(modelContext: ModelContext, eventSource: ((String) throws -> [ReviewEvent])? = nil) {
        self.modelContext = modelContext
        self.eventSource = eventSource ?? { userId in
            try modelContext.fetch(FetchDescriptor<ReviewEvent>(predicate: #Predicate { $0.userId == userId }))
        }
    }

    /// Every number comes from real events. A fetch failure throws so the
    /// caller can show an error instead of a fabricated snapshot; no events
    /// yields a genuinely empty snapshot with an empty curve.
    public func loadSnapshot(period: StatsPeriod) throws -> StatsSnapshot {
        let userId = activeUserID()
        let events: [ReviewEvent]
        do {
            events = try eventSource(userId)
        } catch {
            // Never log user content; the error type is enough to diagnose.
            print("StatsService: review event fetch failed (\(type(of: error)))")
            throw StatsServiceError.fetchFailed(String(describing: type(of: error)))
        }
        let acquisitions = AcquisitionService.acquisitions(from: events, ignoredLemmas: ignoredLemmas(userId: userId))
        let interactive = events.filter(isInteractivePerformanceSignal).sorted { $0.reviewDate < $1.reviewDate }
        let today = Calendar.current.startOfDay(for: Date())
        return StatsSnapshot(
            acquiredCount: acquisitions.count,
            todayAcquired: acquisitions.filter { $0.acquiredAt >= today }.count,
            periodAcquired: acquisitions.filter { $0.acquiredAt >= periodCutoff(period) }.count,
            retentionRate: retentionRate(interactiveEvents: interactive.filter { $0.reviewDate >= periodCutoff(period) }),
            streak: streak(from: interactive.map(\.reviewDate)),
            curvePoints: retentionCurve(interactiveEvents: interactive, period: period),
            heatmap: heatmap(interactiveEvents: interactive, period: period)
        )
    }

    /// Returns words acquired today only.
    public func fetchTodayAcquired() -> Int {
        (try? loadSnapshot(period: .week).todayAcquired) ?? 0
    }

    /// Total acquisitions (first explicit Good/Easy per lemma).
    public func fetchTotalAcquired() -> Int {
        (try? loadSnapshot(period: .week).acquiredCount) ?? 0
    }

    /// Returns words acquired within the selected period.
    public func fetchAcquired(period: StatsPeriod) -> Int {
        (try? loadSnapshot(period: period).periodAcquired) ?? 0
    }

    public func calculateRetentionRate(period: StatsPeriod) -> Double {
        (try? loadSnapshot(period: period).retentionRate) ?? 0.0
    }

    public func calculateStreak() -> Int {
        (try? loadSnapshot(period: .week).streak) ?? 0
    }

    /// Historical retention curve for the period as `(dayIndex, retention%)`.
    /// Empty when there are no interactive events; never a synthetic trend.
    public func historicalRetentionCurve(period: StatsPeriod) -> [(Double, Double)] {
        (try? loadSnapshot(period: period).curvePoints) ?? []
    }

    public func activityHeatmap(period: StatsPeriod) -> [HeatmapPoint] {
        (try? loadSnapshot(period: period).heatmap) ?? []
    }

    // MARK: - Pure calculations over already-fetched interactive events

    private func retentionRate(interactiveEvents: [ReviewEvent]) -> Double {
        let attempts = firstAttemptsPerLemmaDay(interactiveEvents)
        guard !attempts.isEmpty else { return 0.0 }
        return Double(attempts.filter { $0.grade > 2 }.count) / Double(attempts.count)
    }

    private func retentionCurve(interactiveEvents: [ReviewEvent], period: StatsPeriod) -> [(Double, Double)] {
        guard !interactiveEvents.isEmpty else { return [] }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let days = period.days
        let periodSteps = period == .year ? 12 : days
        let stepSize = period == .year ? 30 : 1

        var points: [(Double, Double)] = []
        for stepIndex in (0..<periodSteps).reversed() { // oldest to newest
            guard let evaluationDate = calendar.date(byAdding: .day, value: -(stepIndex * stepSize), to: today),
                  let windowStart = calendar.date(byAdding: .day, value: -days, to: evaluationDate),
                  let windowEnd = calendar.date(byAdding: .day, value: 1, to: evaluationDate) else { continue }
            let attempts = firstAttemptsPerLemmaDay(
                interactiveEvents.filter { $0.reviewDate >= windowStart && $0.reviewDate < windowEnd }
            )
            let retention: Double
            if attempts.isEmpty {
                retention = points.last?.1 ?? 0.0 // carry the previous real value forward
            } else {
                retention = Double(attempts.filter { $0.grade > 2 }.count) / Double(attempts.count) * 100.0
            }
            points.append((Double(periodSteps - 1 - stepIndex), retention))
        }
        return points
    }

    private func heatmap(interactiveEvents: [ReviewEvent], period: StatsPeriod) -> [HeatmapPoint] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        var dailyCounts: [Date: Int] = [:]
        for event in interactiveEvents {
            dailyCounts[calendar.startOfDay(for: event.reviewDate), default: 0] += 1
        }

        guard period == .year else {
            return stride(from: period.days - 1, through: 0, by: -1).compactMap { offset in
                calendar.date(byAdding: .day, value: -offset, to: today).map { HeatmapPoint(date: $0, count: dailyCounts[$0, default: 0]) }
            }
        }

        let thisMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: today)) ?? today
        guard var monthStart = calendar.date(byAdding: .month, value: -11, to: thisMonth) else { return [] }
        var points: [HeatmapPoint] = []
        for _ in 0..<12 {
            guard let nextMonthStart = calendar.date(byAdding: .month, value: 1, to: monthStart) else { break }
            let count = dailyCounts.filter { $0.key >= monthStart && $0.key < nextMonthStart }.values.reduce(0, +)
            points.append(HeatmapPoint(date: monthStart, count: count))
            monthStart = nextMonthStart
        }
        return points
    }

    /// Approximates true retention with the first attempt per lemma per day.
    private func firstAttemptsPerLemmaDay(_ events: [ReviewEvent]) -> [ReviewEvent] {
        let calendar = Calendar.current
        var first: [String: ReviewEvent] = [:]
        for event in events {
            let key = "\(event.lemma)|\(Int(calendar.startOfDay(for: event.reviewDate).timeIntervalSince1970))"
            if first[key] == nil { first[key] = event }
        }
        return Array(first.values)
    }

    private func activeUserID() -> String {
        UserProfile.resolveActiveProfile(modelContext: modelContext).userId
    }

    private func ignoredLemmas(userId: String) -> Set<String> {
        Set(UserProfile.resolveActiveProfile(modelContext: modelContext).ignoredWords.map { $0.lowercased() })
    }

    private func periodCutoff(_ period: StatsPeriod) -> Date {
        Calendar.current.date(byAdding: .day, value: -period.days, to: Date()) ?? Date()
    }

    private func isInteractivePerformanceSignal(_ event: ReviewEvent) -> Bool {
        ReviewEvent.isInteractiveReviewState(event.reviewState) && !ReviewEvent.isImplicitExposureState(event.reviewState)
    }

    private func streak(from reviewDates: [Date]) -> Int {
        guard !reviewDates.isEmpty else { return 0 }
        let calendar = Calendar.current
        var streak = 0
        var checkDate = calendar.startOfDay(for: Date())

        let reviewedToday = reviewDates.contains { calendar.isDate($0, inSameDayAs: Date()) }
        if !reviewedToday {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: checkDate) else {
                return 0
            }
            checkDate = yesterday
        }

        let uniqueDays = Set(reviewDates.map { calendar.startOfDay(for: $0) })
        while uniqueDays.contains(checkDate) {
            streak += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: checkDate) else { break }
            checkDate = previous
        }
        return streak
    }

}
