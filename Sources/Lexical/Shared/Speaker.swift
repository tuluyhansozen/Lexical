import AVFoundation
import Observation

/// Reads words aloud, always in an English voice.
@Observable
final class Speaker {
    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private let voice = AVSpeechSynthesisVoice(language: "en-US")
    @ObservationIgnored private let isMuted: Bool

    init(isMuted: Bool) {
        self.isMuted = isMuted
    }

    /// For words read without being asked: the silent switch turns it off.
    func speakAutomatically(_ text: String) {
        speak(text, category: .ambient, options: [])
    }

    /// For a tap on the speaker button, which plays in silent mode too.
    func speakOnRequest(_ text: String) {
        speak(text, category: .playback, options: .mixWithOthers)
    }

    private func speak(
        _ text: String,
        category: AVAudioSession.Category,
        options: AVAudioSession.CategoryOptions
    ) {
        guard !isMuted else { return }
        // If the category can't be set, the word is still read with the old one.
        try? AVAudioSession.sharedInstance().setCategory(category, options: options)
        synthesizer.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        synthesizer.speak(utterance)
    }
}
