import Foundation
import Observation
import SwiftData
import LexicalCore

enum VocabularyLibrarySegment: String, CaseIterable, Identifiable {
    case learning, acquired, known, ignored

    var id: String { rawValue }

    var title: String {
        switch self {
        case .learning: return String(localized: "Learning")
        case .acquired: return String(localized: "Acquired")
        case .known: return String(localized: "Known")
        case .ignored: return String(localized: "Ignored")
        }
    }

    func matches(_ entry: VocabularyLibraryEntry) -> Bool {
        switch self {
        case .learning: return entry.status == .learning
        case .acquired: return entry.acquiredAt != nil // AcquisitionService's rule, shared with Stats and the widget
        case .known: return entry.status == .known
        case .ignored: return entry.status == .ignored
        }
    }
}

struct VocabularyLibraryEntry: Identifiable, Equatable {
    let lemma: String
    let status: UserWordStatus
    let reviewCount: Int
    let nextReviewDate: Date?
    let definition: String?
    var acquiredAt: Date?

    var id: String { lemma }
}

/// A removed entry, so Undo can put it back exactly.
struct VocabularyRemovalUndo {
    let lemma: String
    let previousStatus: UserWordStatus
    let previousNextReviewDate: Date?
    let wasIgnoredInProfile: Bool
}

@MainActor
@Observable
final class VocabularyLibraryViewModel {
    var segment: VocabularyLibrarySegment = .learning
    var searchText = ""
    private(set) var entries: [VocabularyLibraryEntry] = []

    var visibleEntries: [VocabularyLibraryEntry] {
        Self.filter(entries, segment: segment, search: searchText)
    }

    static func filter(
        _ entries: [VocabularyLibraryEntry],
        segment: VocabularyLibrarySegment,
        search: String
    ) -> [VocabularyLibraryEntry] {
        let needle = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return entries
            .filter { segment.matches($0) && (needle.isEmpty || $0.lemma.contains(needle)) }
            .sorted { $0.lemma < $1.lemma }
    }

    func load(modelContext: ModelContext) {
        let profile = UserProfile.resolveActiveProfile(modelContext: modelContext)
        let userId = profile.userId
        let states = (try? modelContext.fetch(
            FetchDescriptor<UserWordState>(predicate: #Predicate { $0.userId == userId })
        )) ?? []
        let lemmas = states.map(\.lemma)
        let definitions = (try? modelContext.fetch(
            FetchDescriptor<LexemeDefinition>(predicate: #Predicate { lemmas.contains($0.lemma) })
        )) ?? []
        let definitionByLemma = Dictionary(definitions.map { ($0.lemma, $0.basicMeaning) }, uniquingKeysWith: { first, _ in first })
        let acquisitions = (try? AcquisitionService().acquisitions(userId: userId, modelContext: modelContext)) ?? []
        let acquiredAtByLemma = Dictionary(acquisitions.map { ($0.lemma, $0.acquiredAt) }, uniquingKeysWith: { first, _ in first })
        entries = states.map { state in
            VocabularyLibraryEntry(
                lemma: state.lemma,
                status: state.status,
                reviewCount: state.reviewCount,
                nextReviewDate: state.nextReviewDate,
                definition: definitionByLemma[state.lemma] ?? nil,
                acquiredAt: acquiredAtByLemma[state.lemma]
            )
        }
    }

    /// Marks a word ignored (removed from reviews) and returns the undo record.
    @discardableResult
    func remove(lemma: String, modelContext: ModelContext) -> VocabularyRemovalUndo? {
        let profile = UserProfile.resolveActiveProfile(modelContext: modelContext)
        guard let state = userState(lemma: lemma, userId: profile.userId, modelContext: modelContext) else { return nil }
        let undo = VocabularyRemovalUndo(
            lemma: lemma,
            previousStatus: state.status,
            previousNextReviewDate: state.nextReviewDate,
            wasIgnoredInProfile: profile.ignoredWords.contains(lemma)
        )
        profile.markIgnored(lemma)
        state.status = .ignored
        state.touch()
        try? modelContext.save()
        load(modelContext: modelContext)
        return undo
    }

    func undoRemoval(_ undo: VocabularyRemovalUndo, modelContext: ModelContext) {
        let profile = UserProfile.resolveActiveProfile(modelContext: modelContext)
        if !undo.wasIgnoredInProfile {
            profile.ignoredWords.removeAll { $0 == undo.lemma }
            profile.stateUpdatedAt = Date()
        }
        if let state = userState(lemma: undo.lemma, userId: profile.userId, modelContext: modelContext) {
            state.status = undo.previousStatus
            state.nextReviewDate = undo.previousNextReviewDate
            state.touch()
        }
        try? modelContext.save()
        load(modelContext: modelContext)
    }

    /// Brings an ignored word back into learning, due now.
    func restore(lemma: String, modelContext: ModelContext) {
        let profile = UserProfile.resolveActiveProfile(modelContext: modelContext)
        profile.ignoredWords.removeAll { $0 == lemma }
        profile.stateUpdatedAt = Date()
        if let state = userState(lemma: lemma, userId: profile.userId, modelContext: modelContext) {
            state.status = .learning
            state.nextReviewDate = Date()
            state.touch()
        }
        try? modelContext.save()
        load(modelContext: modelContext)
    }

    private func userState(lemma: String, userId: String, modelContext: ModelContext) -> UserWordState? {
        let key = UserWordState.makeKey(userId: userId, lemma: lemma)
        return try? modelContext.fetch(FetchDescriptor<UserWordState>(predicate: #Predicate { $0.userLemmaKey == key })).first
    }
}
