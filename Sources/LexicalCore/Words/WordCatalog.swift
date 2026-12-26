import Foundation

/// The built-in word list, ordered from the easiest to the hardest word.
public struct WordCatalog: Sendable {
    public let words: [Word]
    /// Every word belongs to one family at most.
    public let families: [WordFamily]
    private let wordsByID: [Int: Word]
    private let familiesByWordID: [Int: WordFamily]
    private let wordsBySpelling: [String: Word]
    /// The words that an irregular form can belong to, such as "leave" for "left".
    let irregularForms: [String: [String]]

    /// - Parameter irregularWords: A word followed by its irregular forms, for each such word.
    public init(words: [Word], families: [WordFamily] = [], irregularWords: [[String]] = []) {
        self.words = words.sorted { ($0.rank, $0.id) < ($1.rank, $1.id) }
        wordsByID = Dictionary(words.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.families = families
        familiesByWordID = Dictionary(
            families.flatMap { family in family.wordIDs.map { ($0, family) } },
            uniquingKeysWith: { first, _ in first }
        )
        wordsBySpelling = Dictionary(
            self.words.flatMap { word in
                [word.text, word.alsoSpelled].compactMap { $0 }.map { ($0.lowercased(), word) }
            },
            uniquingKeysWith: { first, _ in first }
        )
        irregularForms = Dictionary(
            irregularWords.flatMap { group in group.dropFirst().map { ($0, group.prefix(1).map(\.self)) } },
            uniquingKeysWith: +
        )
    }

    /// Reads the lists that ship with the app.
    public static func builtIn() throws -> WordCatalog {
        try WordCatalog(words: read("words"), families: read("families"), irregularWords: read("irregular"))
    }

    private static func read<Entry: Decodable>(_ name: String) throws -> [Entry] {
        guard let url = Bundle(for: BundleToken.self).url(forResource: name, withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try JSONDecoder().decode([Entry].self, from: Data(contentsOf: url))
    }

    public subscript(id: Int) -> Word? {
        wordsByID[id]
    }

    /// The level of the words that are offered from this rank on.
    func level(atRank rank: Int) -> String? {
        (words.first { $0.rank >= rank } ?? words.last)?.level
    }

    /// Finds a word by its exact spelling, British or American.
    func word(spelled spelling: String) -> Word? {
        wordsBySpelling[spelling.lowercased()]
    }

    public func words(in family: WordFamily) -> [Word] {
        family.wordIDs.compactMap { wordsByID[$0] }
    }

    public func family(of word: Word) -> WordFamily? {
        familiesByWordID[word.id]
    }

    /// Words to offer next: from the given rank upwards, then easier ones.
    /// Easier words come hardest first, so they stay close to the learner's level.
    /// No two of them share a family, and none is from a family in `usedFamilies`.
    func suggestions(
        from rank: Int,
        excluding excluded: Set<Int>,
        usedFamilies: Set<WordFamily> = [],
        limit: Int
    ) -> [Word] {
        let start = position(of: rank)
        var usedFamilies = usedFamilies
        var found: [Word] = []
        for word in Array(words[start...]) + words[..<start].reversed() {
            guard found.count < limit else { break }
            guard !excluded.contains(word.id) else { continue }
            if let family = family(of: word), !usedFamilies.insert(family).inserted { continue }
            found.append(word)
        }
        return found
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
