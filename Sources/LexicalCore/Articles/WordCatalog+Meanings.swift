extension WordCatalog {
    /// The word itself and others of the same kind that are about as hard, to
    /// choose the right meaning from. Similar words and those of its own family
    /// are left out, because their meanings are too close.
    public func meaningChoices(for word: Word, count: Int = 3) -> [Word] {
        let others = words
            .filter { $0.id != word.id && $0.type == word.type }
            .filter { !word.similar.contains($0.text) && !$0.similar.contains(word.text) }
            .filter { family(of: $0) == nil || family(of: $0) != family(of: word) }
            .sorted { (abs($0.rank - word.rank), $0.id) < (abs($1.rank - word.rank), $1.id) }
        return [word] + others.prefix(count - 1)
    }
}
