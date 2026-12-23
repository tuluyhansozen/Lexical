import Foundation
import XCTest
import LexicalCore
@testable import Lexical

final class ReaderTextRangeTests: XCTestCase {
    private let tokenizer = TokenizationActor()

    func testTokenRangesRoundTripThroughUTF16ForEveryScriptShape() async throws {
        let samples: [(text: String, target: String)] = [
            ("The spectator watched quietly.", "spectator"),
            ("Le café ferme tôt ce soir.", "café"),
            ("🎉🎉 The spectator cheered.", "spectator"),
            ("They don't inspect the gate.", "inspect"),
            ("The re\u{301}sume\u{301} lists perspective.", "perspective"),
            ("Family 👨‍👩‍👧‍👦 gatherings need patience.", "patience")
        ]
        for sample in samples {
            let tokens = await tokenizer.tokenize(sample.text)
            let token = try XCTUnwrap(tokens.first { $0.originalWord == sample.target }, sample.text)
            let nsText = sample.text as NSString
            XCTAssertEqual(nsText.substring(with: token.nsRange), sample.target, sample.text)
            XCTAssertEqual(Range(token.nsRange, in: sample.text), token.range, sample.text)
            XCTAssertEqual(NSRange(token.range, in: sample.text), token.nsRange, sample.text)
            XCTAssertEqual(String(sample.text[token.range]), sample.target, sample.text)
        }
    }

    func testUTF16LengthIsNotCharacterCount() {
        let text = "🎉 spectator"
        XCTAssertEqual(text.count, 11)
        XCTAssertEqual(ReaderTextRange.utf16Length(text), 12)
        XCTAssertEqual(ReaderTextRange.utf16Length(text), (text as NSString).length)
    }

    func testTokenCarriesItsSentence() async throws {
        let text = "First sentence here. The spectator waited! Last one."
        let tokens = await tokenizer.tokenize(text)
        let token = try XCTUnwrap(tokens.first { $0.originalWord == "spectator" })
        XCTAssertEqual(token.sentence, "The spectator waited!")
    }
}
