import AVFoundation
import XCTest
@testable import LexicalCore

@MainActor
final class PronunciationServiceTests: XCTestCase {
    private final class FakeSynthesizer: SpeechSynthesizing {
        var isSpeaking = false
        var spoken: [AVSpeechUtterance] = []
        var stops = 0

        func speak(_ utterance: AVSpeechUtterance) {
            spoken.append(utterance)
            isSpeaking = true
        }

        func stopSpeaking(at boundary: AVSpeechBoundary) -> Bool {
            stops += 1
            isSpeaking = false
            return true
        }
    }

    func testWordAndSentenceAreSeparateUtterances() {
        let synthesizer = FakeSynthesizer()
        let service = PronunciationService(synthesizer: synthesizer, locale: Locale(identifier: "en-US"))
        service.pronounce(word: " spectator ")
        synthesizer.isSpeaking = false
        service.read(sentence: "The spectator waited.")
        XCTAssertEqual(synthesizer.spoken.map(\.speechString), ["spectator", "The spectator waited."])
        XCTAssertLessThan(synthesizer.spoken[0].rate, synthesizer.spoken[1].rate, "a single word is spoken more slowly than a sentence")
    }

    func testNewUtteranceStopsSpeechInProgress() {
        let synthesizer = FakeSynthesizer()
        let service = PronunciationService(synthesizer: synthesizer, locale: Locale(identifier: "en-US"))
        service.pronounce(word: "first")
        XCTAssertTrue(synthesizer.isSpeaking)
        service.pronounce(word: "second")
        XCTAssertEqual(synthesizer.stops, 1, "previous speech is stopped before the next utterance")
        XCTAssertEqual(synthesizer.spoken.count, 2)
    }

    func testEmptyTextSpeaksNothing() {
        let synthesizer = FakeSynthesizer()
        let service = PronunciationService(synthesizer: synthesizer, locale: Locale(identifier: "en-US"))
        service.pronounce(word: "   ")
        service.read(sentence: "")
        XCTAssertTrue(synthesizer.spoken.isEmpty)
        XCTAssertEqual(synthesizer.stops, 0)
    }

    func testVoiceFollowsTheSelectedLocaleWithEnglishFallback() {
        XCTAssertEqual(PronunciationService.voiceLanguage(for: Locale(identifier: "en-GB")), "en-GB")
        XCTAssertEqual(PronunciationService.voiceLanguage(for: Locale(identifier: "en")), "en-US")
        XCTAssertEqual(PronunciationService.voiceLanguage(for: Locale(identifier: "xx-XX")), "en-US", "unsupported locales fall back")

        let synthesizer = FakeSynthesizer()
        let service = PronunciationService(synthesizer: synthesizer, locale: Locale(identifier: "en-GB"))
        service.pronounce(word: "colour")
        XCTAssertEqual(synthesizer.spoken.first?.voice?.language, PronunciationService.voiceLanguage(for: Locale(identifier: "en-GB")))
    }
}
