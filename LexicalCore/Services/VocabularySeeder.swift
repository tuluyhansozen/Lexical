import Foundation
import SwiftData
import CryptoKit

/// Bootstraps the canonical corpus. Parsing and hashing run off the main
/// actor; the upsert is serialized through `VocabularySeedActor`, and the UI
/// observes `bootstrap` for progress instead of showing an empty app.
public final class VocabularySeeder: Sendable {
    public static let shared = VocabularySeeder()
    private static let seedHashKey = "lexical.seed_data.hash"
    private static let excludedRankRange = 0...200

    @MainActor public static let bootstrap = SeedBootstrapModel()

    private init() {}

    public func seed(modelContainer: ModelContainer) async {
        await Self.bootstrap.update(.preparing)

        do {
            // Decode and normalize into Sendable DTOs off the main actor.
            let payload = try await Task.detached(priority: .utility) {
                try Self.preparePayload()
            }.value

            let defaults = UserDefaults(suiteName: Persistence.appGroupIdentifier) ?? .standard
            let previousHash = defaults.string(forKey: Self.seedHashKey)

            let seedActor = VocabularySeedActor(modelContainer: modelContainer)
            if previousHash == payload.hash,
               try await corpusLooksComplete(seedActor: seedActor) {
                await Self.bootstrap.update(.ready)
                return
            }

            let summary = try await seedActor.upsert(
                lexemes: payload.lexemes,
                roots: payload.roots,
                excludedRanks: Self.excludedRankRange
            ) { progress in
                Task { @MainActor in
                    Self.bootstrap.update(.importing(progress: progress))
                }
            }

            defaults.set(payload.hash, forKey: Self.seedHashKey)
            await Self.bootstrap.update(.ready)
            print(
                "VocabularySeeder: Seed sync complete. " +
                "lexeme(inserted=\(summary.lexemesInserted), updated=\(summary.lexemesUpdated), " +
                "deletedExcluded=\(summary.lexemesDeleted)) " +
                "roots(inserted=\(summary.rootsInserted), updated=\(summary.rootsUpdated))."
            )
        } catch {
            await Self.bootstrap.update(
                .failed(message: String(localized: "Vocabulary data could not be prepared.", bundle: .lexicalCore))
            )
            print("VocabularySeeder Error: \(error)")
        }
    }

    private func corpusLooksComplete(
        seedActor: VocabularySeedActor
    ) async throws -> Bool {
        try await seedActor.corpusLooksComplete(
            excludedRanks: Self.excludedRankRange
        )
    }

    // MARK: - Preparation (runs off the main actor)

    public struct SeedPayload: Sendable {
        public let lexemes: [SeedLexemeDTO]
        public let roots: [SeedRootDTO]
        public let hash: String
    }

    /// Decodes the bundled seed files into DTOs. Exposed for tests; safe to
    /// call from any executor.
    public static func preparePayload() throws -> SeedPayload {
        let (items, hash) = try loadSeedItems()
        let roots = try loadRootItems()
        return SeedPayload(
            lexemes: items
                .filter { !shouldExclude(rank: $0.rank) }
                .map(makeDTO(from:)),
            roots: roots.map {
                SeedRootDTO(
                    rootId: $0.root_id,
                    root: $0.root,
                    basicMeaning: $0.basic_meaning,
                    wordIds: $0.word_ids
                )
            },
            hash: hash
        )
    }

    public static func preparePayload(
        seedData: Data,
        rootsData: Data
    ) throws -> SeedPayload {
        let items = try decodeSeedItems(from: seedData)
        let roots = try JSONDecoder().decode([RootSeedItem].self, from: rootsData)
        return SeedPayload(
            lexemes: items
                .filter { !shouldExclude(rank: $0.rank) }
                .map(makeDTO(from:)),
            roots: roots.map {
                SeedRootDTO(
                    rootId: $0.root_id,
                    root: $0.root,
                    basicMeaning: $0.basic_meaning,
                    wordIds: $0.word_ids
                )
            },
            hash: hash(seedData)
        )
    }

    private static func makeDTO(from seed: SeedItem) -> SeedLexemeDTO {
        let safeSentences = ContentSafetyService.sanitizeSentences(
            seed.sentences?.compactMap(\.text) ?? [],
            maxCount: 3
        )
        return SeedLexemeDTO(
            lemma: seed.lemma.lowercased(),
            seedId: seed.id,
            rank: seed.rank,
            cefr: seed.cefr,
            pos: seed.pos,
            ipa: seed.ipa,
            definition: normalizedString(seed.definition),
            firstSentence: normalizedString(safeSentences.first)
        )
    }

    private static func loadSeedItems() throws -> (items: [SeedItem], hash: String) {
        guard let url = resourceURL(name: "seed_data") else {
            throw SeedError.missingSeedFile
        }
        let data = try Data(contentsOf: url)
        return (try decodeSeedItems(from: data), hash(data))
    }

    private static func decodeSeedItems(from data: Data) throws -> [SeedItem] {
        let decoder = JSONDecoder()
        if let items = try? decoder.decode([SeedItem].self, from: data) {
            return items
        }
        let container = try decoder.decode(SeedContainer.self, from: data)
        if let entries = container.entries {
            return entries
        }
        if let entries = container.words {
            return entries
        }
        throw SeedError.invalidSeedFormat
    }

    private static func loadRootItems() throws -> [RootSeedItem] {
        guard let url = resourceURL(name: "roots") else {
            throw SeedError.missingRootsFile
        }
        return try JSONDecoder().decode(
            [RootSeedItem].self,
            from: try Data(contentsOf: url)
        )
    }

    private static func resourceURL(name: String) -> URL? {
        let mainBundle = Bundle.main
        var candidateBundles: [Bundle] = [mainBundle, Bundle(for: BundleToken.self)]

        if let resourceBundleURL = mainBundle.url(
            forResource: "Lexical_Lexical",
            withExtension: "bundle"
        ), let resourceBundle = Bundle(url: resourceBundleURL) {
            candidateBundles.insert(resourceBundle, at: 0)
        }

        for bundle in candidateBundles {
            if let url = bundle.url(
                forResource: name, withExtension: "json", subdirectory: "Seeds"
            ) ?? bundle.url(forResource: name, withExtension: "json") {
                return url
            }
        }
        return nil
    }

    private static func hash(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func normalizedString(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    private static func shouldExclude(rank: Int?) -> Bool {
        guard let rank else { return false }
        return excludedRankRange.contains(rank)
    }
}

private final class BundleToken {}

// MARK: - JSON Schema Helpers

private struct SeedItem: Codable {
    let id: Int?
    let lemma: String
    let rank: Int?
    let cefr: String?
    let pos: String?
    let ipa: String?
    let definition: String?
    let sentences: [SeedSentence]?
}

private struct SeedSentence: Codable {
    let text: String
}

private struct SeedContainer: Codable {
    let entries: [SeedItem]?
    let words: [SeedItem]?
}

private struct RootSeedItem: Codable {
    let root_id: Int
    let root: String
    let basic_meaning: String
    let word_ids: [Int]
}

private enum SeedError: Error {
    case missingSeedFile
    case missingRootsFile
    case invalidSeedFormat
}
