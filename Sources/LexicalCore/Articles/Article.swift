import Foundation

/// An article that the server wrote for this learner.
public struct Article: Identifiable, Hashable, Codable, Sendable {
    /// A word that the learner was learning when the article was written.
    public struct LearningWord: Hashable, Codable, Sendable {
        /// The word's ID in the word list.
        public let id: Int
        /// Every way the word is written in the article, such as "studies".
        public let forms: [String]

        public init(id: Int, forms: [String]) {
            self.id = id
            self.forms = forms
        }
    }

    public let id: UUID
    public let title: String
    public let paragraphs: [String]
    public let words: [LearningWord]

    public init(id: UUID, title: String, paragraphs: [String], words: [LearningWord]) {
        self.id = id
        self.title = title
        self.paragraphs = paragraphs
        self.words = words
    }

    /// The ID of the learner's word that is written this way in the article.
    public func learningWordID(for form: String) -> Int? {
        words.first { word in word.forms.contains { Self.isSame($0, form) } }?.id
    }

    /// The first sentence that uses one of the learner's words, for the recall
    /// check at the end.
    public func example(ofWordWithID id: Int) -> Example? {
        guard let forms = words.first(where: { $0.id == id })?.forms else { return nil }
        for paragraph in paragraphs {
            for sentence in Self.sentences(in: paragraph) {
                let tokens = sentence.split(separator: " ", omittingEmptySubsequences: false)
                for gap in tokens.indices {
                    let example = Example(text: sentence, gap: gap)
                    if forms.contains(where: { Self.isSame($0, example.parts.word) }) { return example }
                }
            }
        }
        return nil
    }

    private static func sentences(in paragraph: String) -> [String] {
        var sentences: [String] = []
        paragraph.enumerateSubstrings(in: paragraph.startIndex..., options: .bySentences) { sentence, _, _, _ in
            guard let sentence else { return }
            sentences.append(sentence.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return sentences
    }

    /// The server lists forms with a straight apostrophe.
    private static func isSame(_ form: String, _ other: String) -> Bool {
        form.replacing("’", with: "'").lowercased() == other.replacing("’", with: "'").lowercased()
    }
}
