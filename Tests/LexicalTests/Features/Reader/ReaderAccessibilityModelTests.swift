import Foundation
import XCTest
import LexicalCore
@testable import Lexical

final class ReaderAccessibilityModelTests: XCTestCase {
    private let text = "The spectator will inspect every perspective, then rest."
    private var tokens: [ReaderToken] {
        [
            token("spectator", state: .new, isFocus: true),
            token("inspect", state: .learning, isFocus: false),
            token("perspective", state: .known, isFocus: false),
            token("rest", state: .unknown, isFocus: false)
        ]
    }

    func testAnnouncementsSayWordAndState() {
        XCTAssertEqual(ReaderAccessibilityModel.announcement(for: tokens[0]), "spectator, new focus word")
        XCTAssertEqual(ReaderAccessibilityModel.announcement(for: tokens[1]), "inspect, learning")
        XCTAssertEqual(ReaderAccessibilityModel.announcement(for: tokens[2]), "perspective, known")
        XCTAssertEqual(ReaderAccessibilityModel.announcement(for: tokens[3]), "rest, new")
    }

    func testRotorVisitsFocusAndLearningWordsOnly() {
        XCTAssertEqual(ReaderAccessibilityModel.rotorTokens(tokens).map(\.word), ["spectator", "inspect"])
    }

    func testRotorNavigationMovesFromTheCurrentSelection() {
        let rotor = ReaderAccessibilityModel.rotorTokens(tokens)
        XCTAssertEqual(ReaderAccessibilityModel.next(after: nil, forward: true, in: rotor)?.word, "spectator")
        XCTAssertEqual(ReaderAccessibilityModel.next(after: tokens[0].nsRange, forward: true, in: rotor)?.word, "inspect")
        XCTAssertNil(ReaderAccessibilityModel.next(after: tokens[1].nsRange, forward: true, in: rotor), "no wrap")
        XCTAssertEqual(ReaderAccessibilityModel.next(after: tokens[3].nsRange, forward: false, in: rotor)?.word, "inspect")
        XCTAssertEqual(ReaderAccessibilityModel.next(after: nil, forward: false, in: rotor)?.word, "inspect")
    }

    func testTokenLookupByUTF16OffsetIgnoresPunctuationAndWhitespace() {
        let inside = tokens[1].nsRange.location + 2
        XCTAssertEqual(ReaderAccessibilityModel.token(at: inside, in: tokens)?.word, "inspect")
        let comma = (text as NSString).range(of: ",").location
        XCTAssertNil(ReaderAccessibilityModel.token(at: comma, in: tokens))
        XCTAssertNil(ReaderAccessibilityModel.token(at: 3, in: tokens), "space after 'The'")
        XCTAssertEqual(
            ReaderAccessibilityModel.token(at: tokens[2].nsRange.location, in: tokens)?.word, "perspective",
            "known words stay selectable"
        )
    }

    func testEmphasisNeverReliesOnColorAloneAndSparesUntrackedWords() {
        let focus = ReaderTokenStyle.emphasis(for: tokens[0])
        XCTAssertTrue(focus.underlined && focus.mediumWeight && focus.highlightedBackground, "focus: underline + weight + background")
        let learning = ReaderTokenStyle.emphasis(for: tokens[1])
        XCTAssertTrue(learning.underlined && learning.dottedUnderline, "learning: dotted underline")
        XCTAssertFalse(learning.highlightedBackground)
        XCTAssertEqual(ReaderTokenStyle.emphasis(for: tokens[2]), .plain, "known words are plain but selectable")
        XCTAssertEqual(ReaderTokenStyle.emphasis(for: tokens[3]), .plain, "untracked words are plain, not noise")
    }

    func testReaderColorsMeetContrastInBothSchemes() {
        XCTAssertGreaterThanOrEqual(WCAGContrast.ratio(ReaderPalette.bodyTextLight, over: ReaderPalette.backgroundLight), 4.5)
        XCTAssertGreaterThanOrEqual(WCAGContrast.ratio(ReaderPalette.bodyTextDark, over: ReaderPalette.backgroundDark), 4.5)
        XCTAssertGreaterThanOrEqual(WCAGContrast.ratio(ReaderPalette.highlightLight, over: ReaderPalette.backgroundLight), 4.5)
        XCTAssertGreaterThanOrEqual(WCAGContrast.ratio(ReaderPalette.highlightDark, over: ReaderPalette.backgroundDark), 4.5)
    }

    private func token(_ word: String, state: VocabularyState, isFocus: Bool) -> ReaderToken {
        ReaderToken(
            word: word, lemma: word, nsRange: (text as NSString).range(of: word),
            sentence: text, state: state, isFocus: isFocus
        )
    }
}
