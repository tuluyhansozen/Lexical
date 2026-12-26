@testable import LexicalCore

extension WordCatalog {
    /// Words with the texts "word1", "word2" and so on, one per rank.
    static func test(count: Int = 200, families: [WordFamily] = []) -> WordCatalog {
        WordCatalog(words: (1...count).map { .test(id: $0) }, families: families)
    }
}

extension WordFamily {
    static func test(id: Int, wordIDs: [Int]) -> WordFamily {
        WordFamily(id: id, root: "root\(id)", meaning: "Meaning \(id)", wordIDs: wordIDs)
    }
}

extension Word {
    static func test(
        id: Int = 1,
        text: String? = nil,
        alsoSpelled: String? = nil,
        level: String = "B1",
        type: Kind = .noun,
        similar: [String] = []
    ) -> Word {
        Word(
            id: id,
            text: text ?? "word\(id)",
            alsoSpelled: alsoSpelled,
            rank: id * 10,
            level: level,
            type: type,
            pronunciation: "/wɜːd/",
            meaning: "Meaning \(id)",
            examples: [
                Example(text: "A \(text ?? "word\(id)") here.", gap: 1),
                Example(text: "Another \(text ?? "word\(id)") there.", gap: 1)
            ],
            similar: similar
        )
    }
}
