import Foundation
import LexicalCore

/// Lightweight review payload decoupled from legacy `VocabularyItem` storage.
struct ReviewCard: Identifiable, Equatable {
    let lemma: String
    var contextSentence: String
    var definition: String?

    var stability: Double
    var difficulty: Double
    var lastReviewDate: Date?
    var createdAt: Date
    var status: UserWordStatus

    var id: String { lemma }

    /// Prompt shown when a word has no real example sentence. It is a
    /// prompt, not an example: details must never present it as one.
    static func placeholderPrompt(for lemma: String) -> String {
        String(localized: "Use '\(lemma)' in a sentence.")
    }

    /// Matches the prompt in the current language by splitting it around a
    /// sentinel lemma, so detection follows the translation.
    static func isPlaceholderPrompt(_ sentence: String) -> Bool {
        let trimmed = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = placeholderPrompt(for: "\u{1}").components(separatedBy: "\u{1}")
        guard parts.count == 2 else { return false }
        return trimmed.hasPrefix(parts[0]) && trimmed.hasSuffix(parts[1])
    }
}
