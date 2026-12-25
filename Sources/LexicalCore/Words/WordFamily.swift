/// Words that share a root, such as "inspect" and "spectator".
public struct WordFamily: Identifiable, Hashable, Codable, Sendable {
    public let id: Int
    /// The shared part of the words, such as "spect". It can have more than one spelling.
    public let root: String
    /// What the root means, such as "look".
    public let meaning: String
    /// From the most to the least common word.
    public let wordIDs: [Int]

    public init(id: Int, root: String, meaning: String, wordIDs: [Int]) {
        self.id = id
        self.root = root
        self.meaning = meaning
        self.wordIDs = wordIDs
    }
}
