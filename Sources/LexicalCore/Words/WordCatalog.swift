import Foundation

/// The built-in word list, ordered from the most to the least common word.
public struct WordCatalog: Sendable {
    public let words: [Word]
    private let wordsByID: [Int: Word]

    public init(words: [Word]) {
        self.words = words.sorted { ($0.rank, $0.id) < ($1.rank, $1.id) }
        wordsByID = Dictionary(words.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// Reads the list that ships with the app.
    public static func builtIn() throws -> WordCatalog {
        guard let url = Bundle(for: BundleToken.self).url(forResource: "words", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try WordCatalog(words: JSONDecoder().decode([Word].self, from: Data(contentsOf: url)))
    }

    public subscript(id: Int) -> Word? {
        wordsByID[id]
    }

    /// Words to offer next: from the given rank upwards, then easier ones.
    /// Easier words come hardest first, so they stay close to the learner's level.
    func suggestions(from rank: Int, excluding excluded: Set<Int>, limit: Int) -> [Word] {
        guard limit > 0 else { return [] }
        let start = position(of: rank)
        let ordered = Array(words[start...]) + words[..<start].reversed()
        return Array(ordered.lazy.filter { !excluded.contains($0.id) }.prefix(limit))
    }

    /// The rank found by moving a number of words up or down the list.
    func rank(from rank: Int, movedBy steps: Int) -> Int {
        guard !words.isEmpty else { return rank }
        let target = min(max(position(of: rank) + steps, 0), words.count - 1)
        return words[target].rank
    }

    private func position(of rank: Int) -> Int {
        words.firstIndex { $0.rank >= rank } ?? words.endIndex
    }
}

private final class BundleToken {}
