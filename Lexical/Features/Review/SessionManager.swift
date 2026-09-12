import Foundation
import SwiftData
import SwiftUI
import LexicalCore

enum ReviewSessionMode: Equatable {
    case dueOnly
    case fallbackPractice
}

/// What `removeCurrentCardFromDeck` needs to put a card back exactly as it was.
struct ReviewRemovalUndoToken {
    let card: ReviewCard
    let queueIndex: Int
    let previousStatus: UserWordStatus
    let previousNextReviewDate: Date?
    let wasIgnoredInProfile: Bool
}

/// Manages the active review session queue and Brain Boost logic.
@MainActor
class SessionManager: ObservableObject {
    private static let fallbackPracticeLimit = 10
    /// Minimum device-local delay before a card needing reinforcement may reappear.
    static let reinforcementDelay: TimeInterval = 60

    @Published var queue: [ReviewCard] = []
    @Published var currentIndex: Int = 0
    @Published var isSessionComplete: Bool = false
    @Published var hadDueCardsAtSessionStart: Bool = false
    @Published var initialQueueCount: Int = 0
    @Published var sessionMode: ReviewSessionMode = .dueOnly
    @Published var canStartFallbackPractice: Bool = false
    @Published var isPremiumUser: Bool = false
    @Published private(set) var isSubmittingGrade: Bool = false

    private let modelContext: ModelContext
    private let now: () -> Date
    /// Session-only reinforcement gate keyed by lemma. Never written to
    /// ReviewEvent, UserWordState, CloudKit, or the FSRS due date.
    private var sessionNotBeforeByLemma: [String: Date] = [:]
    private let fsrsEngine: FSRSV4Engine
    private let reviewCoordinator: ReviewWriteCoordinator
    private let featureGateService: FeatureGateService
    private let fsrsPersonalizationService: FSRSPersonalizationService
    private var requestRetentionTarget: Double = 0.9
    private var sessionFSRSWeights: [Double]?

    // Track streaks for Brain Boost (consecutive successes in this session).
    @Published var sessionStreaks: [String: Int] = [:]

    /// Unique initially scheduled cards that have left the queue (graduated or removed).
    var completedCount: Int {
        max(0, initialQueueCount - queue.count)
    }

    /// Cards still in the queue that have been attempted and await reinforcement.
    var reinforcementRemainingCount: Int {
        queue.filter { sessionNotBeforeByLemma[$0.lemma] != nil }.count
    }

    func sessionNotBefore(for lemma: String) -> Date? {
        sessionNotBeforeByLemma[lemma]
    }

    init(modelContext: ModelContext, now: @escaping () -> Date = { Date() }) {
        self.modelContext = modelContext
        self.now = now
        self.fsrsEngine = FSRSV4Engine()
        self.featureGateService = FeatureGateService()
        self.fsrsPersonalizationService = FSRSPersonalizationService()
        // One write authority: the app's shared coordinator serializes every
        // review write. Tests inject their own containers.
        self.reviewCoordinator = modelContext.container === Persistence.sharedModelContainer
            ? .shared
            : ReviewWriteCoordinator(modelContainer: modelContext.container)
    }

    /// Start a new session in due-only or fallback-practice mode.
    func startSession(mode: ReviewSessionMode = .dueOnly) {
        do {
            let activeProfile = UserProfile.resolveActiveProfile(modelContext: modelContext)
            let activeTier = featureGateService.activeTier(modelContext: modelContext)
            let isPremiumTier = activeTier == .premium
            isPremiumUser = isPremiumTier
            requestRetentionTarget = featureGateService.fsrsRequestRetention(for: activeProfile)
            sessionFSRSWeights = try? fsrsPersonalizationService.personalizedWeights(
                for: activeProfile,
                modelContext: modelContext
            )
            let selectedCards: [ReviewCard]
            switch mode {
            case .dueOnly:
                let dueCards = try dueCardsFromUserState(userId: activeProfile.userId)
                selectedCards = dueCards
                hadDueCardsAtSessionStart = !dueCards.isEmpty
                if dueCards.isEmpty, isPremiumTier {
                    canStartFallbackPractice = !(try fallbackPracticeCardsFromUserState(
                        userId: activeProfile.userId,
                        limit: 1
                    )).isEmpty
                } else {
                    canStartFallbackPractice = false
                }
            case .fallbackPractice:
                if isPremiumTier {
                    selectedCards = try fallbackPracticeCardsFromUserState(
                        userId: activeProfile.userId,
                        limit: Self.fallbackPracticeLimit
                    )
                } else {
                    selectedCards = []
                }
                hadDueCardsAtSessionStart = false
                canStartFallbackPractice = false
            }

            sessionMode = mode
            queue = selectedCards
            initialQueueCount = selectedCards.count
            sessionStreaks = [:]
            sessionNotBeforeByLemma = [:]

            self.currentIndex = 0
            self.isSessionComplete = queue.isEmpty
            self.isSubmittingGrade = false
            print("🧠 Session started (\(mode)) with \(queue.count) items")
        } catch {
            print("SessionManager: failed to fetch session items: \(error)")
            self.queue = []
            self.currentIndex = 0
            self.isSessionComplete = true
            self.hadDueCardsAtSessionStart = false
            self.initialQueueCount = 0
            self.sessionMode = mode
            self.canStartFallbackPractice = false
            self.isPremiumUser = false
            self.sessionStreaks = [:]
            self.sessionNotBeforeByLemma = [:]
            self.isSubmittingGrade = false
        }
    }

    func startFallbackPracticeSession() {
        guard featureGateService.activeTier(modelContext: modelContext) == .premium else {
            return
        }
        startSession(mode: .fallbackPractice)
    }

    /// Current active card. Nil once the session has finished, even if
    /// deferred cards remain in the queue with their delays unexpired.
    var currentCard: ReviewCard? {
        guard !isSessionComplete, currentIndex < queue.count else { return nil }
        return queue[currentIndex]
    }

    /// Marks the current card ignored and returns what `undoRemoval` needs.
    @discardableResult
    func removeCurrentCardFromDeck() -> ReviewRemovalUndoToken? {
        guard let current = currentCard else { return nil }

        let normalizedLemma = current.lemma.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalizedLemma.isEmpty else { return nil }

        let activeProfile = UserProfile.resolveActiveProfile(modelContext: modelContext)
        let wasIgnored = activeProfile.ignoredWords.contains(normalizedLemma)
        activeProfile.markIgnored(normalizedLemma)

        let state = userState(for: normalizedLemma, userId: activeProfile.userId) ?? {
            let created = UserWordState(
                userId: activeProfile.userId,
                lemma: normalizedLemma,
                status: .ignored
            )
            modelContext.insert(created)
            return created
        }()
        let token = ReviewRemovalUndoToken(
            card: current,
            queueIndex: currentIndex,
            previousStatus: state.status,
            previousNextReviewDate: state.nextReviewDate,
            wasIgnoredInProfile: wasIgnored
        )

        state.status = .ignored
        state.touch()

        do {
            try modelContext.save()
        } catch {
            print("SessionManager: failed to remove '\(normalizedLemma)' from deck: \(error)")
        }

        if currentIndex < queue.count {
            queue.remove(at: currentIndex)
        }
        sessionStreaks.removeValue(forKey: normalizedLemma)
        sessionNotBeforeByLemma.removeValue(forKey: normalizedLemma)
        advanceToNextEligibleCard()
        return token
    }

    /// Restores the previous status and due date and puts the card back.
    func undoRemoval(_ token: ReviewRemovalUndoToken) {
        let activeProfile = UserProfile.resolveActiveProfile(modelContext: modelContext)
        if !token.wasIgnoredInProfile {
            activeProfile.ignoredWords.removeAll { $0 == token.card.lemma }
            activeProfile.stateUpdatedAt = Date()
        }
        if let state = userState(for: token.card.lemma, userId: activeProfile.userId) {
            state.status = token.previousStatus
            state.nextReviewDate = token.previousNextReviewDate
            state.touch()
        }
        do {
            try modelContext.save()
        } catch {
            print("SessionManager: failed to undo removal of '\(token.card.lemma)': \(error)")
        }

        let index = min(token.queueIndex, queue.count)
        queue.insert(token.card, at: index)
        currentIndex = index
        isSessionComplete = false
    }

    private func userState(for lemma: String, userId: String) -> UserWordState? {
        let key = UserWordState.makeKey(userId: userId, lemma: lemma)
        let descriptor = FetchDescriptor<UserWordState>(predicate: #Predicate { $0.userLemmaKey == key })
        return try? modelContext.fetch(descriptor).first
    }

    func submitGrade(_ grade: Int) {
        guard !isSubmittingGrade else { return }
        guard let card = currentCard else { return }
        isSubmittingGrade = true
        let cardKey = card.lemma

        Task { @MainActor in
            defer { isSubmittingGrade = false }
            if sessionMode == .fallbackPractice {
                await submitFallbackPracticeGrade(
                    grade,
                    card: card,
                    cardKey: cardKey
                )
                return
            }

            let rating = FSRSRating(rawValue: grade) ?? .good
            if !rating.graduatesSession {
                let projectedIntervalDays = await projectedIntervalDays(for: card, grade: grade)
                do {
                    try await reviewCoordinator.recordSessionAttempt(
                        grade: grade,
                        lemma: card.lemma,
                        durationMs: 0,
                        scheduledDays: projectedIntervalDays
                    )
                    print("📝 Logged review for '\(card.lemma)': Grade \(grade)")
                } catch {
                    print("SessionManager: failed to log Brain Boost attempt: \(error)")
                }

                // Again/Hard: recalled for FSRS math, but not a session success.
                print("🧠 Brain Boost: Re-queueing '\(card.lemma)' (Grade \(grade))")
                sessionStreaks[cardKey] = 0
                reinsertCurrentCard(offset: 3)
            } else if rating == .good {
                // Good: the two-success policy needs a second success later.
                let currentStreak = (sessionStreaks[cardKey] ?? 0) + 1
                sessionStreaks[cardKey] = currentStreak

                if currentStreak < 2 {
                    let projectedIntervalDays = await projectedIntervalDays(for: card, grade: grade)
                    do {
                        try await reviewCoordinator.recordSessionAttempt(
                            grade: grade,
                            lemma: card.lemma,
                            durationMs: 0,
                            scheduledDays: projectedIntervalDays
                        )
                        print("📝 Logged review for '\(card.lemma)': Grade \(grade)")
                    } catch {
                        print("SessionManager: failed to log Brain Boost attempt: \(error)")
                    }

                    print("🧠 Good! Streak \(currentStreak)/2. Re-queueing '\(card.lemma)'")
                    reinsertCurrentCard(offset: 5)
                } else {
                    print("✅ Graduated '\(card.lemma)'")
                    do {
                        _ = try await reviewCoordinator.recordExplicitReview(
                            grade: grade,
                            lemma: card.lemma,
                            durationMs: 0
                        )
                        advanceQueue()
                    } catch {
                        print("SessionManager: coordinator explicit write failed: \(error)")
                    }
                }
            } else {
                // EASY (4)
                print("✅ Graduated '\(card.lemma)' (Easy)")
                do {
                    _ = try await reviewCoordinator.recordExplicitReview(
                        grade: grade,
                        lemma: card.lemma,
                        durationMs: 0
                    )
                    advanceQueue()
                } catch {
                    print("SessionManager: coordinator explicit write failed: \(error)")
                }
            }
        }
    }

    private func sortedFallbackStates(
        _ states: [UserWordState]
    ) -> [UserWordState] {
        states.sorted { lhs, rhs in
            let lhsDate = lhs.nextReviewDate ?? Date.distantFuture
            let rhsDate = rhs.nextReviewDate ?? Date.distantFuture
            if lhsDate != rhsDate { return lhsDate < rhsDate }
            if lhs.stability != rhs.stability { return lhs.stability < rhs.stability }
            return lhs.lemma < rhs.lemma
        }
    }

    private func fallbackPracticeCardsFromUserState(
        userId: String,
        limit: Int = 10
    ) throws -> [ReviewCard] {
        guard limit > 0 else { return [] }
        let now = Date()
        let allStates = try modelContext.fetch(FetchDescriptor<UserWordState>())
        let primaryStates = allStates.filter { state in
            state.userId == userId &&
            state.status != .ignored &&
            (state.status == .learning || state.status == .new) &&
            (state.nextReviewDate ?? Date.distantFuture) > now
        }

        let chosenStates: [UserWordState]
        if primaryStates.isEmpty {
            chosenStates = knownBackupCardsFromUserState(
                allStates: allStates,
                userId: userId
            )
        } else {
            chosenStates = sortedFallbackStates(primaryStates)
        }

        guard !chosenStates.isEmpty else { return [] }

        let lexemeByLemma = try fetchLexemeMap()
        return chosenStates.prefix(limit).map { state in
            makeCard(from: state, lexemeByLemma: lexemeByLemma)
        }
    }

    private func knownBackupCardsFromUserState(
        allStates: [UserWordState],
        userId: String
    ) -> [UserWordState] {
        let now = Date()
        let knownStates = allStates.filter { state in
            state.userId == userId &&
            state.status == .known &&
            (state.nextReviewDate ?? Date.distantFuture) > now
        }
        return sortedFallbackStates(knownStates)
    }

    private func submitFallbackPracticeGrade(
        _ grade: Int,
        card: ReviewCard,
        cardKey: String
    ) async {
        let rating = FSRSRating(rawValue: grade) ?? .good
        if !rating.graduatesSession {
            let projectedIntervalDays = await projectedIntervalDays(for: card, grade: grade)
            do {
                try await reviewCoordinator.recordSessionAttempt(
                    grade: grade,
                    lemma: card.lemma,
                    durationMs: 0,
                    scheduledDays: projectedIntervalDays
                )
                print("📝 Logged fallback practice review for '\(card.lemma)': Grade \(grade)")
            } catch {
                print("SessionManager: failed to log fallback practice attempt: \(error)")
            }

            sessionStreaks[cardKey] = 0
            reinsertCurrentCard(offset: 3)
            return
        }

        if rating == .good {
            let currentStreak = (sessionStreaks[cardKey] ?? 0) + 1
            sessionStreaks[cardKey] = currentStreak

            if currentStreak < 2 {
                reinsertCurrentCard(offset: 5)
                return
            }

            advanceQueue()
            return
        }

        advanceQueue()
    }

    /// Move the current card behind `offset` other cards and gate it behind
    /// the device-local reinforcement delay (Brain Boost).
    private func reinsertCurrentCard(offset: Int) {
        guard currentIndex < queue.count else { return }
        let card = queue.remove(at: currentIndex)
        sessionNotBeforeByLemma[card.lemma] = now().addingTimeInterval(Self.reinforcementDelay)
        queue.insert(card, at: min(currentIndex + offset, queue.count))
        advanceToNextEligibleCard()
    }

    /// Advance to the next card in the queue.
    private func advanceQueue() {
        if currentIndex < queue.count {
            let graduated = queue.remove(at: currentIndex)
            sessionNotBeforeByLemma.removeValue(forKey: graduated.lemma)
        }
        advanceToNextEligibleCard()
    }

    /// Selects the first card whose reinforcement delay has passed. When every
    /// remaining card is still inside its delay, the session finishes and the
    /// FSRS-derived due dates stay untouched; the sole card never repeats
    /// immediately.
    private func advanceToNextEligibleCard() {
        let current = now()
        if let index = queue.indices.first(where: { (sessionNotBeforeByLemma[queue[$0].lemma] ?? .distantPast) <= current }) {
            currentIndex = index
            isSessionComplete = false
        } else {
            currentIndex = 0
            isSessionComplete = true
        }
    }

    private func projectedIntervalDays(for card: ReviewCard, grade: Int) async -> Double {
        let transition = await fsrsEngine.nextState(
            state: FSRSMemoryState(
                stability: card.stability,
                difficulty: card.difficulty,
                reviewCount: card.lastReviewDate == nil ? 0 : 1
            ),
            rating: FSRSRating(rawValue: grade) ?? .good,
            daysElapsed: max(0, Date().timeIntervalSince(card.lastReviewDate ?? card.createdAt) / 86400),
            weights: sessionFSRSWeights
        )
        return await fsrsEngine.nextInterval(
            stability: max(transition.stability, 0.1),
            requestRetention: requestRetentionTarget
        )
    }

    private func dueCardsFromUserState(userId: String) throws -> [ReviewCard] {
        let now = Date()
        let allStates = try modelContext.fetch(FetchDescriptor<UserWordState>())
        let dueStates = allStates
            .filter { state in
                state.userId == userId &&
                state.status != .ignored &&
                (state.nextReviewDate ?? now) <= now
            }
            .sorted { ($0.nextReviewDate ?? Date.distantPast) < ($1.nextReviewDate ?? Date.distantPast) }

        guard !dueStates.isEmpty else { return [] }

        let lexemeByLemma = try fetchLexemeMap()
        return dueStates.map { state in
            makeCard(from: state, lexemeByLemma: lexemeByLemma)
        }
    }

    private func fetchLexemeMap() throws -> [String: LexemeDefinition] {
        let lexemes = try modelContext.fetch(FetchDescriptor<LexemeDefinition>())
        var lexemeByLemma: [String: LexemeDefinition] = [:]
        lexemeByLemma.reserveCapacity(lexemes.count)
        for lexeme in lexemes {
            lexemeByLemma[lexeme.lemma] = lexeme
        }
        return lexemeByLemma
    }

    private func makeCard(
        from state: UserWordState,
        lexemeByLemma: [String: LexemeDefinition]
    ) -> ReviewCard {
        let lexeme = lexemeByLemma[state.lemma]
        return ReviewCard(
            lemma: state.lemma,
            contextSentence: lexeme?.sampleSentence ?? ReviewCard.placeholderPrompt(for: state.lemma),
            definition: lexeme?.basicMeaning,
            stability: state.stability,
            difficulty: state.difficulty,
            lastReviewDate: state.lastReviewDate,
            createdAt: state.createdAt,
            status: state.status
        )
    }

}
