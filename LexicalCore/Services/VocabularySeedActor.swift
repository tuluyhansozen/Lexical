import Foundation
import SwiftData

// MARK: - Sendable seed DTOs

public struct SeedLexemeDTO: Sendable, Equatable {
    public let lemma: String
    public let seedId: Int?
    public let rank: Int?
    public let cefr: String?
    public let pos: String?
    public let ipa: String?
    public let definition: String?
    public let firstSentence: String?

    public init(
        lemma: String,
        seedId: Int? = nil,
        rank: Int? = nil,
        cefr: String? = nil,
        pos: String? = nil,
        ipa: String? = nil,
        definition: String? = nil,
        firstSentence: String? = nil
    ) {
        self.lemma = lemma
        self.seedId = seedId
        self.rank = rank
        self.cefr = cefr
        self.pos = pos
        self.ipa = ipa
        self.definition = definition
        self.firstSentence = firstSentence
    }
}

public struct SeedRootDTO: Sendable, Equatable {
    public let rootId: Int
    public let root: String
    public let basicMeaning: String
    public let wordIds: [Int]

    public init(rootId: Int, root: String, basicMeaning: String, wordIds: [Int]) {
        self.rootId = rootId
        self.root = root
        self.basicMeaning = basicMeaning
        self.wordIds = wordIds
    }
}

// MARK: - Bootstrap state

public enum SeedBootstrapState: Equatable, Sendable {
    case idle
    case preparing
    case importing(progress: Double)
    case ready
    case failed(message: String)
}

/// Main-actor observable bootstrap state so the UI can show progress instead
/// of an empty app.
@MainActor
public final class SeedBootstrapModel: ObservableObject {
    @Published public private(set) var state: SeedBootstrapState = .idle

    public init() {}

    public func update(_ state: SeedBootstrapState) {
        self.state = state
    }
}

// MARK: - Seed actor

/// Serializes corpus upserts on a dedicated background SwiftData context.
/// Decoding happens before entry (Sendable DTOs); this actor only batches
/// fetch/upsert/save work, never touching user learning state.
public actor VocabularySeedActor: ModelActor {
    public nonisolated let modelContainer: ModelContainer
    public nonisolated let modelExecutor: any ModelExecutor

    private static let batchSize = 500

    public init(modelContainer: ModelContainer) {
        self.modelContainer = modelContainer
        self.modelExecutor = DefaultSerialModelExecutor(
            modelContext: ModelContext(modelContainer)
        )
    }

    /// Fast-path check: canonical corpus and roots present and no lexeme in
    /// the excluded rank window remains.
    public func corpusLooksComplete(
        excludedRanks: ClosedRange<Int>
    ) throws -> Bool {
        var lexemeCountDescriptor = FetchDescriptor<LexemeDefinition>()
        lexemeCountDescriptor.fetchLimit = 1
        guard try modelContext.fetchCount(lexemeCountDescriptor) > 0 else {
            return false
        }

        var rootCountDescriptor = FetchDescriptor<MorphologicalRoot>()
        rootCountDescriptor.fetchLimit = 1
        guard try modelContext.fetchCount(rootCountDescriptor) > 0 else {
            return false
        }

        let lower = excludedRanks.lowerBound
        let upper = excludedRanks.upperBound
        var excludedDescriptor = FetchDescriptor<LexemeDefinition>(
            predicate: #Predicate<LexemeDefinition> { lexeme in
                (lexeme.rank ?? -1) >= lower && (lexeme.rank ?? -1) <= upper
            }
        )
        excludedDescriptor.fetchLimit = 1
        return try modelContext.fetchCount(excludedDescriptor) == 0
    }

    public struct UpsertSummary: Sendable {
        public var lexemesInserted = 0
        public var lexemesUpdated = 0
        public var lexemesDeleted = 0
        public var rootsInserted = 0
        public var rootsUpdated = 0
    }

    /// Batch-upserts the canonical corpus. `excludedRanks` entries are
    /// removed. Progress is reported in [0, 1].
    @discardableResult
    public func upsert(
        lexemes: [SeedLexemeDTO],
        roots: [SeedRootDTO],
        excludedRanks: ClosedRange<Int>? = nil,
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> UpsertSummary {
        var summary = UpsertSummary()

        if let excludedRanks {
            let existingLexemes = try modelContext.fetch(
                FetchDescriptor<LexemeDefinition>()
            )
            for lexeme in existingLexemes {
                if let rank = lexeme.rank, excludedRanks.contains(rank) {
                    modelContext.delete(lexeme)
                    summary.lexemesDeleted += 1
                }
            }
        }

        let allExisting = try modelContext.fetch(
            FetchDescriptor<LexemeDefinition>()
        )
        var lexemeByLemma: [String: LexemeDefinition] = [:]
        lexemeByLemma.reserveCapacity(allExisting.count)
        for lexeme in allExisting where !lexeme.isDeleted {
            lexemeByLemma[lexeme.lemma] = lexeme
        }

        let existingRoots = try modelContext.fetch(
            FetchDescriptor<MorphologicalRoot>()
        )
        var rootsById: [Int: MorphologicalRoot] = [:]
        rootsById.reserveCapacity(existingRoots.count)
        for root in existingRoots {
            rootsById[root.rootId] = root
        }

        let totalUnits = max(1, lexemes.count + roots.count)
        var processedUnits = 0

        for batch in stride(from: 0, to: lexemes.count, by: Self.batchSize) {
            let slice = lexemes[batch..<min(batch + Self.batchSize, lexemes.count)]
            for seed in slice {
                upsertLexeme(seed, into: &lexemeByLemma, summary: &summary)
            }
            try modelContext.save()
            processedUnits += slice.count
            onProgress?(Double(processedUnits) / Double(totalUnits))
            // Yield between batches so the executor never starves peers.
            await Task.yield()
        }

        for root in roots {
            upsertRoot(root, into: &rootsById, summary: &summary)
        }
        try modelContext.save()
        processedUnits += roots.count
        onProgress?(Double(processedUnits) / Double(totalUnits))

        return summary
    }

    private func upsertLexeme(
        _ seed: SeedLexemeDTO,
        into lexemeByLemma: inout [String: LexemeDefinition],
        summary: inout UpsertSummary
    ) {
        let lemma = seed.lemma.lowercased()

        if let existing = lexemeByLemma[lemma] {
            var didUpdate = false
            if existing.seedId != seed.seedId {
                existing.seedId = seed.seedId
                didUpdate = true
            }
            if existing.rank != seed.rank {
                existing.rank = seed.rank
                didUpdate = true
            }
            if existing.cefrLevel != seed.cefr {
                existing.cefrLevel = seed.cefr
                didUpdate = true
            }
            if existing.partOfSpeech != seed.pos {
                existing.partOfSpeech = seed.pos
                didUpdate = true
            }
            if existing.ipa != seed.ipa {
                existing.ipa = seed.ipa
                didUpdate = true
            }
            if existing.basicMeaning != seed.definition {
                existing.basicMeaning = seed.definition
                didUpdate = true
            }
            if existing.sampleSentence != seed.firstSentence {
                existing.sampleSentence = seed.firstSentence
                didUpdate = true
            }
            if didUpdate {
                existing.sourceUpdatedAt = Date()
                summary.lexemesUpdated += 1
            }
        } else {
            let lexeme = LexemeDefinition(
                lemma: lemma,
                seedId: seed.seedId,
                rank: seed.rank,
                cefrLevel: seed.cefr,
                partOfSpeech: seed.pos,
                ipa: seed.ipa,
                basicMeaning: seed.definition,
                sampleSentence: seed.firstSentence
            )
            modelContext.insert(lexeme)
            lexemeByLemma[lemma] = lexeme
            summary.lexemesInserted += 1
        }
    }

    private func upsertRoot(
        _ root: SeedRootDTO,
        into rootsById: inout [Int: MorphologicalRoot],
        summary: inout UpsertSummary
    ) {
        if let existing = rootsById[root.rootId] {
            var didUpdate = false
            if existing.root != root.root {
                existing.root = root.root
                didUpdate = true
            }
            if existing.basicMeaning != root.basicMeaning {
                existing.basicMeaning = root.basicMeaning
                didUpdate = true
            }
            if existing.wordIds != root.wordIds {
                existing.wordIds = root.wordIds
                didUpdate = true
            }
            if didUpdate {
                summary.rootsUpdated += 1
            }
            return
        }

        let model = MorphologicalRoot(
            rootId: root.rootId,
            root: root.root,
            basicMeaning: root.basicMeaning,
            wordIds: root.wordIds
        )
        modelContext.insert(model)
        rootsById[root.rootId] = model
        summary.rootsInserted += 1
    }
}
