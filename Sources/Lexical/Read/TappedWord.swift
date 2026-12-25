import LexicalCore

/// A word in an article that the learner has tapped.
enum TappedWord: Identifiable {
    /// The learner is learning it, so they try to remember its meaning first.
    case learning(Word)
    /// It is in the word list and can be added.
    case listed(Word)
    /// Only the iPhone's dictionary can explain it.
    case unlisted(String)

    var id: String {
        switch self {
        case .learning(let word), .listed(let word): word.text
        case .unlisted(let text): text
        }
    }
}
