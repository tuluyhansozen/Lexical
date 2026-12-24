import LexicalCore

extension WordStatus {
    var title: String {
        switch self {
        case .learning: "Learning"
        case .known: "Known"
        case .alreadyKnown: "Already known"
        case .skipped: "Skipped"
        }
    }

    var explanation: String {
        switch self {
        case .learning: "Words you add appear here."
        case .known: "A word moves here once you remember it after 30 days or more."
        case .alreadyKnown: "Words you knew before appear here. Each comes back once, a week later, as a check."
        case .skipped: "Words you skip or remove appear here. They won't be offered again."
        }
    }
}
