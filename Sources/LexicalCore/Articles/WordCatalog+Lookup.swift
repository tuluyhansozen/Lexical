extension WordCatalog {
    /// The entry for a word as it is written in a text, such as "study" for
    /// "studies". Nil if the list doesn't have it.
    public func word(writtenAs form: String) -> Word? {
        let form = form.lowercased().replacing("’", with: "'").replacing(/'s?$/, with: "")
        if let word = word(spelled: form) { return word }
        if let word = irregularForms[form]?.lazy.compactMap(word(spelled:)).first { return word }
        if Self.notForms.contains(form) { return nil }

        for (ending, replacements) in Self.endings where form.hasSuffix(ending) {
            for replacement in replacements {
                let base = form.dropLast(ending.count) + replacement
                guard base.count >= Self.shortestBase else { continue }
                if let word = word(spelled: String(base)) { return word }
                // "stopped" comes from "stop".
                if base.last == base.dropLast().last, let word = word(spelled: String(base.dropLast())) { return word }
            }
        }
        return nil
    }

    /// Endings and what a dictionary has in their place, the likeliest first.
    private static let endings: [(ending: String, replacements: [String])] = [
        ("ies", ["y", "ie"]),
        ("ves", ["f", "fe", "ve"]),
        ("es", ["e", ""]),
        ("s", [""]),
        ("ied", ["y", "ie"]),
        ("ed", ["e", ""]),
        ("ying", ["ie", "y"]),
        ("ing", ["e", ""])
    ]

    /// Words that only look like forms of another word in the list.
    private static let notForms: Set = [
        "besides", "catering", "clothes", "evening", "feed", "hundred", "news", "sometimes", "tired", "tiring", "wares"
    ]

    /// Keeps "his" from being found under "hi".
    private static let shortestBase = 3
}
