import LexicalCore

extension Rating {
    var title: String {
        switch self {
        case .again: "Forgot"
        case .hard: "Hard"
        case .good: "Good"
        case .easy: "Easy"
        }
    }
}
