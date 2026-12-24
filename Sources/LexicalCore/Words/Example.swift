/// A sentence that uses a word, with the place where the word stands.
public struct Example: Hashable, Codable, Sendable {
    public let text: String
    /// Index of the word among the sentence's space-separated parts.
    public let gap: Int

    public init(text: String, gap: Int) {
        self.text = text
        self.gap = gap
    }

    /// The sentence split around the word, so a screen can hide or highlight it.
    /// Punctuation next to the word stays with the surrounding text.
    public var parts: (before: String, word: String, after: String) {
        let tokens = text.split(separator: " ", omittingEmptySubsequences: false)
        guard tokens.indices.contains(gap) else { return (text, "", "") }

        let token = tokens[gap]
        let isWordCharacter: (Character) -> Bool = { $0.isLetter || $0.isNumber }
        guard let first = token.firstIndex(where: isWordCharacter),
              let last = token.lastIndex(where: isWordCharacter)
        else { return (text, "", "") }

        let word = token[first...last]
        return (
            before: String(text[..<word.startIndex]),
            word: String(word),
            after: String(text[word.endIndex...])
        )
    }
}
