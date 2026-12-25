/// One entry of the built-in word list.
public struct Word: Identifiable, Hashable, Decodable, Sendable {
    /// Stored with the learner's progress, so an ID is never reused or changed.
    public let id: Int
    public let text: String
    /// The British or American spelling, if it differs from `text`.
    public let alsoSpelled: String?
    /// Position in English by frequency: 1 is the most common word.
    public let rank: Int
    /// CEFR level, from A2 to C2.
    public let level: String
    public let pronunciation: String
    public let meaning: String
    public let examples: [Example]
}
