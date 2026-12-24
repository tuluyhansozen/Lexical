@testable import LexicalCore

extension WordCatalog {
    /// Words with the texts "word1", "word2" and so on, one per rank.
    static func test(count: Int = 200) -> WordCatalog {
        WordCatalog(words: (1...count).map { .test(id: $0) })
    }
}

extension Word {
    static func test(id: Int = 1, text: String? = nil, alsoSpelled: String? = nil) -> Word {
        Word(
            id: id,
            text: text ?? "word\(id)",
            alsoSpelled: alsoSpelled,
            rank: id * 10,
            level: "B1",
            pronunciation: "/wɜːd/",
            meaning: "Meaning \(id)",
            examples: [Example(text: "A \(text ?? "word\(id)") here.", gap: 1)]
        )
    }
}
