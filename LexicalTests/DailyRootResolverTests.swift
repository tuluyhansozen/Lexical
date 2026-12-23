import Foundation
import XCTest
import LexicalCore
@testable import Lexical

@MainActor
final class DailyRootResolverTests: XCTestCase {
    private let resolver = DailyRootResolver()

    func testOnlyRealRootMembersBecomeSatellites() {
        let root = MorphologicalRoot(rootId: 1, root: "spec", basicMeaning: "seeing", wordIds: [1, 2])
        let lexemes = [
            LexemeDefinition(lemma: "spectator", seedId: 1, rank: 1_000),
            LexemeDefinition(lemma: "spectacle", seedId: 2, rank: 1_100),
            LexemeDefinition(lemma: "orbit", seedId: 3, rank: 1_000),
            LexemeDefinition(lemma: "ember", seedId: 4, rank: 1_000),
            LexemeDefinition(lemma: "aurora", seedId: 5, rank: 1_000),
            LexemeDefinition(lemma: "nuance", seedId: 6, rank: 1_000),
            LexemeDefinition(lemma: "durable", seedId: 7, rank: 1_000)
        ]
        let profile = UserProfile(userId: "explore.user", lexicalRank: 1_000)

        let resolution = resolver.resolve(
            roots: [root], lexemes: lexemes, userStates: [], profile: profile, highlightedLemma: nil
        )

        XCTAssertEqual(resolution?.centerLemma, "spec")
        XCTAssertEqual(resolution?.satellites.map(\.lemma).sorted(), ["spectacle", "spectator"], "no unrelated backfill")
    }

    func testMissingDataYieldsNoResolution() {
        let profile = UserProfile(userId: "explore.user", lexicalRank: 1_000)
        XCTAssertNil(resolver.resolve(roots: [], lexemes: [], userStates: [], profile: profile, highlightedLemma: nil))

        let orphanRoot = MorphologicalRoot(rootId: 9, root: "orphan", basicMeaning: "no members", wordIds: [99])
        let orphan = resolver.resolve(roots: [orphanRoot], lexemes: [], userStates: [], profile: profile, highlightedLemma: nil)
        XCTAssertEqual(orphan?.satellites.count, 0, "an incomplete family renders empty slots as absent, not as fake words")
    }

    func testIgnoredWordsAndTheCenterAreExcluded() {
        let root = MorphologicalRoot(rootId: 1, root: "spec", basicMeaning: "seeing", wordIds: [1, 2, 3])
        let lexemes = [
            LexemeDefinition(lemma: "spec", seedId: 1, rank: 900),
            LexemeDefinition(lemma: "spectator", seedId: 2, rank: 1_000),
            LexemeDefinition(lemma: "spectacle", seedId: 3, rank: 1_100)
        ]
        let profile = UserProfile(userId: "explore.user", lexicalRank: 1_000)
        profile.markIgnored("spectacle")

        let resolution = resolver.resolve(
            roots: [root], lexemes: lexemes, userStates: [], profile: profile, highlightedLemma: nil
        )
        XCTAssertEqual(resolution?.satellites.map(\.lemma), ["spectator"])
    }

    func testDaySelectionChangesAtLocalMidnightNotUTC() throws {
        let roots = [
            MorphologicalRoot(rootId: 1, root: "spec", basicMeaning: "seeing"),
            MorphologicalRoot(rootId: 2, root: "port", basicMeaning: "carrying")
        ]
        let profile = UserProfile(userId: "explore.user", lexicalRank: 1_000)
        // 2026-03-01T10:00Z is 23:00 in Auckland (UTC+13) and 02:00 in Los Angeles.
        let tenZ = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-03-01T10:00:00Z"))
        let twelveZ = tenZ.addingTimeInterval(2 * 60 * 60)

        func root(at date: Date, zone: String) -> String? {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: zone)!
            return resolver.resolve(
                roots: roots, lexemes: [], userStates: [], profile: profile,
                highlightedLemma: nil, date: date, calendar: calendar
            )?.centerLemma
        }

        XCTAssertNotEqual(root(at: tenZ, zone: "Pacific/Auckland"), root(at: twelveZ, zone: "Pacific/Auckland"),
                          "local midnight passed in Auckland")
        XCTAssertEqual(root(at: tenZ, zone: "America/Los_Angeles"), root(at: twelveZ, zone: "America/Los_Angeles"),
                       "same local day in Los Angeles")
    }
}
