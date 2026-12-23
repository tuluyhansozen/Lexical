import Foundation
import SwiftData
import XCTest
import LexicalCore
@testable import Lexical

@MainActor
final class VocabularyLibraryViewModelTests: XCTestCase {
    private let entries = [
        VocabularyLibraryEntry(
            lemma: "spectator", status: .learning, reviewCount: 2, nextReviewDate: nil, definition: "watcher", acquiredAt: .now
        ),
        VocabularyLibraryEntry(lemma: "orbit", status: .learning, reviewCount: 0, nextReviewDate: nil, definition: nil),
        VocabularyLibraryEntry(lemma: "ember", status: .known, reviewCount: 9, nextReviewDate: nil, definition: nil, acquiredAt: .now),
        VocabularyLibraryEntry(lemma: "aurora", status: .ignored, reviewCount: 1, nextReviewDate: nil, definition: nil),
        VocabularyLibraryEntry(lemma: "nuance", status: .new, reviewCount: 0, nextReviewDate: nil, definition: nil)
    ]

    func testSegmentsFilterByStatusAndAcquisition() {
        XCTAssertEqual(VocabularyLibraryViewModel.filter(entries, segment: .learning, search: "").map(\.lemma), ["orbit", "spectator"])
        XCTAssertEqual(VocabularyLibraryViewModel.filter(entries, segment: .acquired, search: "").map(\.lemma), ["ember", "spectator"],
                       "acquired = has a first explicit Good/Easy review")
        XCTAssertEqual(VocabularyLibraryViewModel.filter(entries, segment: .known, search: "").map(\.lemma), ["ember"])
        XCTAssertEqual(VocabularyLibraryViewModel.filter(entries, segment: .ignored, search: "").map(\.lemma), ["aurora"])
    }

    func testSearchNarrowsWithinTheSegment() {
        XCTAssertEqual(VocabularyLibraryViewModel.filter(entries, segment: .learning, search: " SPEC ").map(\.lemma), ["spectator"])
        XCTAssertTrue(VocabularyLibraryViewModel.filter(entries, segment: .known, search: "spec").isEmpty)
    }

    func testRemoveUndoAndRestoreRoundTripThroughTheStore() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let profile = UserProfile.resolveActiveProfile(modelContext: context)
        let due = Date(timeIntervalSince1970: 1_720_000_000)
        context.insert(UserWordState(userId: profile.userId, lemma: "spectator", status: .learning, nextReviewDate: due, reviewCount: 1))
        context.insert(LexemeDefinition(lemma: "spectator", basicMeaning: "A watcher."))
        try context.save()

        let model = VocabularyLibraryViewModel()
        model.load(modelContext: context)
        XCTAssertEqual(model.entries.first?.definition, "A watcher.")

        let undo = try XCTUnwrap(model.remove(lemma: "spectator", modelContext: context))
        XCTAssertEqual(model.entries.first?.status, .ignored)
        XCTAssertTrue(profile.ignoredWords.contains("spectator"))

        model.undoRemoval(undo, modelContext: context)
        XCTAssertEqual(model.entries.first?.status, .learning)
        XCTAssertEqual(model.entries.first?.nextReviewDate, due)
        XCTAssertFalse(profile.ignoredWords.contains("spectator"))

        _ = model.remove(lemma: "spectator", modelContext: context)
        model.restore(lemma: "spectator", modelContext: context)
        XCTAssertEqual(model.entries.first?.status, .learning)
        XCTAssertFalse(profile.ignoredWords.contains("spectator"))
        XCTAssertNotNil(model.entries.first?.nextReviewDate, "restored words become due")
    }

    private func makeContainer() throws -> ModelContainer {
        try ModelContainer(
            for: Schema(LexicalSchemaV6.models),
            migrationPlan: LexicalMigrationPlan.self,
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)]
        )
    }
}
