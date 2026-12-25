import NaturalLanguage

extension WordCatalog {
    /// The entry for a word as it stands in a text, such as "studies" for
    /// "study". Nil if the list doesn't have it.
    ///
    /// The text around the word tells what it is: "leaves" can come from
    /// "leaf" or from "leave".
    public func word(at range: Range<String.Index>, in text: String) -> Word? {
        let written = text[range].lowercased()
        if let word = word(spelled: written) { return word }

        let tagger = NLTagger(tagSchemes: [.lemma])
        tagger.string = text
        tagger.setLanguage(.english, range: text.startIndex..<text.endIndex)
        let base = tagger.tag(at: range.lowerBound, unit: .word, scheme: .lemma).0
        return base.flatMap { word(spelled: $0.rawValue.lowercased()) }
    }

    private func word(spelled spelling: String) -> Word? {
        words.first { $0.text.lowercased() == spelling || $0.alsoSpelled?.lowercased() == spelling }
    }
}
