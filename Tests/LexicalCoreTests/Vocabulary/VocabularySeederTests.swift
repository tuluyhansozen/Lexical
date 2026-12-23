import Foundation
import LexicalCore
import SwiftData
import XCTest

final class VocabularySeederTests: XCTestCase {
    func testPreparePayloadDecodesOffMainActor() async throws {
        let payload = try await Task.detached(priority: .utility) { () -> VocabularySeeder.SeedPayload in
            XCTAssertFalse(Thread.isMainThread, "preparation must not run on the main thread")
            return try VocabularySeeder.preparePayload(
                seedData: Self.seedJSON,
                rootsData: Self.rootsJSON
            )
        }.value

        XCTAssertEqual(payload.lexemes.count, 2, "rank 0...200 entries are excluded")
        XCTAssertEqual(payload.lexemes.first?.lemma, "resilient")
        XCTAssertEqual(payload.roots.count, 1)
        XCTAssertFalse(payload.hash.isEmpty)
    }

    func testUpsertIsSerializedThroughSeedActorAndIdempotent() async throws {
        let container = try makeInMemoryContainer()
        let seedActor = VocabularySeedActor(modelContainer: container)
        let payload = try VocabularySeeder.preparePayload(
            seedData: Self.seedJSON,
            rootsData: Self.rootsJSON
        )

        let first = try await seedActor.upsert(
            lexemes: payload.lexemes,
            roots: payload.roots,
            excludedRanks: 0...200
        )
        XCTAssertEqual(first.lexemesInserted, 2)
        XCTAssertEqual(first.rootsInserted, 1)

        let second = try await seedActor.upsert(
            lexemes: payload.lexemes,
            roots: payload.roots,
            excludedRanks: 0...200
        )
        XCTAssertEqual(second.lexemesInserted, 0)
        XCTAssertEqual(second.lexemesUpdated, 0)
        XCTAssertEqual(second.rootsInserted, 0)

        let context = ModelContext(container)
        XCTAssertEqual(
            try context.fetchCount(FetchDescriptor<LexemeDefinition>()), 2
        )
        XCTAssertEqual(
            try context.fetchCount(FetchDescriptor<MorphologicalRoot>()), 1
        )
    }

    func testExistingUserStateIsUntouchedByCorpusUpsert() async throws {
        let container = try makeInMemoryContainer()
        let context = ModelContext(container)
        let state = UserWordState(
            userId: "seed.user",
            lemma: "resilient",
            status: .learning,
            stability: 12.5,
            nextReviewDate: Date(timeIntervalSince1970: 1_800_000_000),
            reviewCount: 4
        )
        context.insert(state)
        try context.save()

        let payload = try VocabularySeeder.preparePayload(
            seedData: Self.seedJSON,
            rootsData: Self.rootsJSON
        )
        _ = try await VocabularySeedActor(modelContainer: container).upsert(
            lexemes: payload.lexemes,
            roots: payload.roots,
            excludedRanks: 0...200
        )

        let key = UserWordState.makeKey(userId: "seed.user", lemma: "resilient")
        let reloaded = try XCTUnwrap(
            try ModelContext(container).fetch(
                FetchDescriptor<UserWordState>(
                    predicate: #Predicate { $0.userLemmaKey == key }
                )
            ).first
        )
        XCTAssertEqual(reloaded.stability, 12.5)
        XCTAssertEqual(reloaded.reviewCount, 4)
        XCTAssertEqual(reloaded.status, .learning)
    }

    func testLargeSeedDoesNotStallTheMainActorHeartbeat() async throws {
        let container = try makeInMemoryContainer()
        let seedActor = VocabularySeedActor(modelContainer: container)
        let lexemes = (0..<5_000).map { index in
            SeedLexemeDTO(
                lemma: "word\(index)",
                seedId: index,
                rank: 300 + index,
                definition: "definition \(index)",
                firstSentence: "Sentence for word\(index)."
            )
        }

        let monitor = HeartbeatMonitor()
        let heartbeat = Task { @MainActor in
            var lastBeat = ContinuousClock.now
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(5))
                let now = ContinuousClock.now
                monitor.record(gap: lastBeat.duration(to: now))
                lastBeat = now
            }
        }

        _ = try await seedActor.upsert(lexemes: lexemes, roots: [])
        heartbeat.cancel()

        let context = ModelContext(container)
        XCTAssertEqual(
            try context.fetchCount(FetchDescriptor<LexemeDefinition>()), 5_000
        )
        XCTAssertLessThan(
            monitor.maxGap,
            .milliseconds(100),
            "a 5,000-entry seed must not block the main actor for over 100 ms"
        )
    }

    private final class HeartbeatMonitor: @unchecked Sendable {
        private let lock = NSLock()
        private var _maxGap: Duration = .zero

        var maxGap: Duration {
            lock.lock()
            defer { lock.unlock() }
            return _maxGap
        }

        func record(gap: Duration) {
            lock.lock()
            defer { lock.unlock() }
            if gap > _maxGap {
                _maxGap = gap
            }
        }
    }

    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema(LexicalSchemaV6.models)
        let configuration = ModelConfiguration(
            isStoredInMemoryOnly: true,
            cloudKitDatabase: .none
        )
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    private static let seedJSON = Data("""
    [
      {"id": 1, "lemma": "The", "rank": 5, "definition": "excluded by rank"},
      {"id": 2, "lemma": "Resilient", "rank": 900,
       "cefr": "B2", "pos": "adjective", "ipa": "rɪˈzɪliənt",
       "definition": "Able to recover quickly.",
       "sentences": [{"text": "She stayed resilient through hard times."}]},
      {"id": 3, "lemma": "spectator", "rank": 1200,
       "definition": "A person who watches an event."}
    ]
    """.utf8)

    private static let rootsJSON = Data("""
    [
      {"root_id": 1, "root": "spect", "basic_meaning": "to look",
       "word_ids": [3]}
    ]
    """.utf8)
}
