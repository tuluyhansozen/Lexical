import AVFoundation
import Foundation

/// The slice of `AVSpeechSynthesizer` the app uses, so speech is testable.
public protocol SpeechSynthesizing: AnyObject {
    var isSpeaking: Bool { get }
    func speak(_ utterance: AVSpeechUtterance)
    @discardableResult
    func stopSpeaking(at boundary: AVSpeechBoundary) -> Bool
}

extension AVSpeechSynthesizer: SpeechSynthesizing {}

/// Speaks a word or an example sentence with the learner's locale, stopping
/// whatever was playing first so utterances never overlap.
@MainActor
public final class PronunciationService: ObservableObject {
    public static let wordRate: Float = 0.42
    public static let sentenceRate: Float = 0.5

    private let synthesizer: any SpeechSynthesizing
    private let voice: AVSpeechSynthesisVoice?

    public init(synthesizer: any SpeechSynthesizing = AVSpeechSynthesizer(), locale: Locale = .current) {
        self.synthesizer = synthesizer
        self.voice = AVSpeechSynthesisVoice(language: Self.voiceLanguage(for: locale))
    }

    public func pronounce(word: String) {
        speak(word, rate: Self.wordRate)
    }

    public func read(sentence: String) {
        speak(sentence, rate: Self.sentenceRate)
    }

    public func stop() {
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
    }

    /// The installed voice language matching the locale (region first, then
    /// language), with US English as the fallback for unsupported locales.
    public static func voiceLanguage(for locale: Locale) -> String {
        let installed = Set(AVSpeechSynthesisVoice.speechVoices().map(\.language))
        let language = locale.language.languageCode?.identifier ?? "en"
        if let region = locale.region?.identifier, installed.contains("\(language)-\(region)") {
            return "\(language)-\(region)"
        }
        if let regional = installed.first(where: { $0.hasPrefix("\(language)-") }), language != "en" {
            return regional
        }
        return "en-US"
    }

    private func speak(_ text: String, rate: Float) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        stop()
        let utterance = AVSpeechUtterance(string: trimmed)
        utterance.voice = voice
        utterance.rate = rate
        synthesizer.speak(utterance)
    }
}
