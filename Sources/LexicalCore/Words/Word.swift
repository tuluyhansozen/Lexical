/// One entry of the built-in word list.
public struct Word: Identifiable, Hashable, Decodable, Sendable {
    /// What kind of word it is in its meaning and examples.
    public enum Kind: String, Decodable, Sendable {
        case noun, verb, adjective, adverb, conjunction
    }

    /// Stored with the learner's progress, so an ID is never reused or changed.
    public let id: Int
    /// In American spelling, like the examples.
    public let text: String
    /// Another correct spelling, mostly the British one.
    public let alsoSpelled: String?
    /// Position in order of difficulty: by level, then from common to rare.
    /// The numbers leave room for words that are added later.
    public let rank: Int
    /// CEFR level, from B1 to C2.
    public let level: String
    public let type: Kind
    /// How an American says it, in phonetic symbols.
    public let pronunciation: String
    public let meaning: String
    public let examples: [Example]
    /// Words with nearly the same meaning, which also fit in an example.
    public let similar: [String]

    /// Whether the learner typed one of the `similar` words.
    public func isSimilar(to typed: String) -> Bool {
        similar.contains(typed.filter { !$0.isWhitespace }.lowercased())
    }
}
