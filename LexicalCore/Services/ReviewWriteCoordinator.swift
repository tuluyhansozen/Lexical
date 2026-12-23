import Foundation
import SwiftData

enum ReviewWriteCoordinatorError: LocalizedError {
    case invalidGrade(Int)
    case emptyLemma

    public var errorDescription: String? {
        switch self {
        case .invalidGrade(let grade):
            return "Grade must be between 1 and 4. Received \(grade)."
        case .emptyLemma:
            return "Lemma must not be empty."
        }
    }
}

private struct ExplicitTransition {
    let stability: Double
    let difficulty: Double
    let retrievability: Double
    let intervalDays: Double
}

/// The single write authority for review state. An app-process model actor:
/// its dedicated context serializes the fetch/mutate/save critical section,
/// and every mutation is idempotent by `ReviewEvent.eventId`. Widget and
/// extension processes never open the store; their actions arrive as
/// `PendingReviewCommand`s consumed here.
public actor ReviewWriteCoordinator: ModelActor {
    public nonisolated let modelContainer: ModelContainer
    public nonisolated let modelExecutor: any ModelExecutor

    /// The app-process instance. Production paths route through this so one
    /// serial context owns all review writes.
    public static let shared = ReviewWriteCoordinator(
        modelContainer: Persistence.sharedModelContainer
    )

    private static let implicitExposureReviewState = ReviewEvent.implicitExposureState

    private let promotionEngine: any RankPromotionEvaluating
    private let featureGateService: FeatureGateService
    private let fsrsPersonalizationService: FSRSPersonalizationService
    private let calendar: Calendar

    public init(
        modelContainer: ModelContainer,
        promotionEngine: any RankPromotionEvaluating = RankPromotionEngine(),
        featureGateService: FeatureGateService = .init(),
        fsrsPersonalizationService: FSRSPersonalizationService = .init(),
        calendar: Calendar = .current
    ) {
        self.modelContainer = modelContainer
        self.modelExecutor = DefaultSerialModelExecutor(
            modelContext: ModelContext(modelContainer)
        )
        self.promotionEngine = promotionEngine
        self.featureGateService = featureGateService
        self.fsrsPersonalizationService = fsrsPersonalizationService
        self.calendar = calendar
    }

    // MARK: - Explicit reviews

    @discardableResult
    public func recordExplicitReview(
        eventID: String = UUID().uuidString,
        grade: Int,
        lemma: String,
        durationMs: Int,
        now: Date = Date()
    ) async throws -> RankPromotionDecision? {
        guard let rating = FSRSRating(rawValue: grade) else {
            throw ReviewWriteCoordinatorError.invalidGrade(grade)
        }

        let normalizedLemma = normalizeLemma(lemma)
        guard !normalizedLemma.isEmpty else {
            throw ReviewWriteCoordinatorError.emptyLemma
        }

        // Idempotency: a persisted event ID means this action already
        // applied its one FSRS transition; retries return without mutating.
        if try eventExists(eventID) {
            return nil
        }

        let profile = UserProfile.resolveActiveProfile(modelContext: modelContext)
        let userId = profile.userId
        let state = try resolveState(
            userId: userId,
            lemma: normalizedLemma,
            modelContext: modelContext
        )
        let requestRetention = featureGateService.fsrsRequestRetention(for: profile)
        let personalizedWeights = try fsrsPersonalizationService.personalizedWeights(
            for: profile,
            modelContext: modelContext,
            now: now
        )
        // No suspension points from here to save: the actor's critical
        // section stays atomic under reentrancy.
        let transition = explicitTransition(
            rating: rating,
            state: state,
            now: now,
            requestRetention: requestRetention,
            weights: personalizedWeights
        )

        do {
            let explicitEvent = ReviewEvent(
                eventId: eventID,
                userId: userId,
                lemma: normalizedLemma,
                grade: grade,
                reviewDate: now,
                durationMs: max(durationMs, 0),
                scheduledDays: transition.intervalDays,
                reviewState: ReviewEvent.reviewState(for: grade),
                deviceId: nil,
                sourceReviewLogId: nil
            )
            modelContext.insert(explicitEvent)
            applyExplicitTransition(
                transition,
                to: state,
                rating: rating,
                reviewDate: now
            )
            let decision = try promotionEngine.evaluateAndMutate(
                modelContext: modelContext,
                userId: userId,
                now: now
            )
            try modelContext.save()
            CloudSyncStateStore.shared.markReviewEventDirty(
                id: eventID,
                wordStateKey: state.userLemmaKey
            )
            if decision != nil {
                CloudSyncStateStore.shared.markProfileDirty(userId: userId)
            }
            noteAcquisitionIfFirst(userId: userId, lemma: normalizedLemma, rating: rating, at: now)
            return decision
        } catch {
            modelContext.rollback()
            throw error
        }
    }

    /// Keeps the O(1) acquisition summary current without a full rescan.
    private func noteAcquisitionIfFirst(userId: String, lemma: String, rating: FSRSRating, at date: Date) {
        guard rating.graduatesSession else { return }
        let descriptor = FetchDescriptor<ReviewEvent>(
            predicate: #Predicate { $0.userId == userId && $0.lemma == lemma }
        )
        let qualifying = ((try? modelContext.fetch(descriptor)) ?? []).filter(AcquisitionService.qualifies)
        guard qualifying.count == 1 else { return }
        AcquisitionSummaryCache.shared.noteAcquisition(userId: userId, at: date)
    }

    // MARK: - Implicit exposure

    @discardableResult
    public func recordImplicitExposure(
        eventID: String = UUID().uuidString,
        lemma: String,
        now: Date = Date()
    ) throws -> Bool {
        let normalizedLemma = normalizeLemma(lemma)
        guard !normalizedLemma.isEmpty else {
            throw ReviewWriteCoordinatorError.emptyLemma
        }

        if try eventExists(eventID) {
            return false
        }

        let profile = UserProfile.resolveActiveProfile(modelContext: modelContext)
        let userId = profile.userId
        let implicitReviewState = Self.implicitExposureReviewState

        let predicate = #Predicate<ReviewEvent> { event in
            event.userId == userId &&
            event.lemma == normalizedLemma &&
            event.reviewState == implicitReviewState
        }
        let sortBy = [SortDescriptor(\ReviewEvent.reviewDate, order: .reverse)]
        let descriptor = FetchDescriptor<ReviewEvent>(predicate: predicate, sortBy: sortBy)
        let existingExposures = try modelContext.fetch(descriptor)

        let alreadyRecordedToday = existingExposures.contains { event in
            calendar.isDate(event.reviewDate, inSameDayAs: now)
        }
        if alreadyRecordedToday {
            return false
        }

        do {
            let exposureEvent = ReviewEvent(
                eventId: eventID,
                userId: userId,
                lemma: normalizedLemma,
                grade: 3,
                reviewDate: now,
                durationMs: 250,
                scheduledDays: 0.2,
                reviewState: Self.implicitExposureReviewState,
                deviceId: nil,
                sourceReviewLogId: nil
            )
            modelContext.insert(exposureEvent)
            try modelContext.save()
            CloudSyncStateStore.shared.markReviewEventDirty(
                id: eventID,
                wordStateKey: UserWordState.makeKey(
                    userId: userId, lemma: normalizedLemma
                )
            )
            return true
        } catch {
            modelContext.rollback()
            throw error
        }
    }

    // MARK: - Session attempts

    public func recordSessionAttempt(
        eventID: String = UUID().uuidString,
        grade: Int,
        lemma: String,
        durationMs: Int,
        scheduledDays: Double,
        now: Date = Date()
    ) throws {
        guard (1...4).contains(grade) else {
            throw ReviewWriteCoordinatorError.invalidGrade(grade)
        }

        let normalizedLemma = normalizeLemma(lemma)
        guard !normalizedLemma.isEmpty else {
            throw ReviewWriteCoordinatorError.emptyLemma
        }

        if try eventExists(eventID) {
            return
        }

        let profile = UserProfile.resolveActiveProfile(modelContext: modelContext)

        do {
            let event = ReviewEvent(
                eventId: eventID,
                userId: profile.userId,
                lemma: normalizedLemma,
                grade: grade,
                reviewDate: now,
                durationMs: max(durationMs, 0),
                scheduledDays: max(0.0, scheduledDays),
                reviewState: ReviewEvent.sessionReviewState(for: grade),
                deviceId: nil,
                sourceReviewLogId: nil
            )
            modelContext.insert(event)
            try modelContext.save()
            CloudSyncStateStore.shared.markReviewEventDirty(
                id: eventID,
                wordStateKey: UserWordState.makeKey(
                    userId: profile.userId, lemma: normalizedLemma
                )
            )
        } catch {
            modelContext.rollback()
            throw error
        }
    }

    // MARK: - Shared-instance conveniences

    @discardableResult
    public static func submitExplicitReview(
        eventID: String = UUID().uuidString,
        grade: Int,
        lemma: String,
        durationMs: Int = 0
    ) async throws -> RankPromotionDecision? {
        try await shared.recordExplicitReview(
            eventID: eventID,
            grade: grade,
            lemma: lemma,
            durationMs: durationMs
        )
    }

    @discardableResult
    public static func submitImplicitExposure(
        lemma: String
    ) async throws -> Bool {
        try await shared.recordImplicitExposure(lemma: lemma)
    }

    // MARK: - Internals

    private func eventExists(_ eventID: String) throws -> Bool {
        var descriptor = FetchDescriptor<ReviewEvent>(
            predicate: #Predicate { $0.eventId == eventID }
        )
        descriptor.fetchLimit = 1
        return try !modelContext.fetch(descriptor).isEmpty
    }

    private func normalizeLemma(_ lemma: String) -> String {
        lemma
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }

    private func resolveState(
        userId: String,
        lemma: String,
        modelContext: ModelContext
    ) throws -> UserWordState {
        let key = UserWordState.makeKey(userId: userId, lemma: lemma)
        let descriptor = FetchDescriptor<UserWordState>(
            predicate: #Predicate { state in
                state.userLemmaKey == key
            }
        )

        if let existing = try modelContext.fetch(descriptor).first {
            return existing
        }

        let state = UserWordState(userId: userId, lemma: lemma)
        modelContext.insert(state)
        return state
    }

    private func explicitTransition(
        rating: FSRSRating,
        state: UserWordState,
        now: Date,
        requestRetention: Double,
        weights: [Double]?
    ) -> ExplicitTransition {
        let baseDate = state.lastReviewDate ?? state.createdAt
        let daysElapsed = max(0.1, now.timeIntervalSince(baseDate) / 86_400.0)

        let fsrsState = FSRSV4Engine.transition(
            state: FSRSMemoryState(
                stability: state.stability,
                difficulty: state.difficulty,
                reviewCount: state.reviewCount
            ),
            rating: rating,
            daysElapsed: daysElapsed,
            weights: weights
        )

        let intervalDays = max(
            FSRSV4Engine.interval(
                stability: fsrsState.stability,
                requestRetention: max(0.8, min(0.98, requestRetention))
            ),
            0.1
        )

        return ExplicitTransition(
            stability: fsrsState.stability,
            difficulty: fsrsState.difficulty,
            retrievability: fsrsState.retrievability,
            intervalDays: intervalDays
        )
    }

    private func applyExplicitTransition(
        _ transition: ExplicitTransition,
        to state: UserWordState,
        rating: FSRSRating,
        reviewDate: Date
    ) {
        state.stability = transition.stability
        state.difficulty = transition.difficulty
        state.retrievability = transition.retrievability
        state.lastReviewDate = reviewDate
        state.nextReviewDate = reviewDate.addingTimeInterval(transition.intervalDays * 86_400.0)
        state.reviewCount += 1

        if rating == .again {
            state.lapseCount += 1
        }

        state.status = statusFor(stability: state.stability, reviewCount: state.reviewCount)
        state.touch()
    }

    private func statusFor(stability: Double, reviewCount: Int) -> UserWordStatus {
        if stability >= 90.0 {
            return .known
        }
        if reviewCount > 0 {
            return .learning
        }
        return .new
    }
}
