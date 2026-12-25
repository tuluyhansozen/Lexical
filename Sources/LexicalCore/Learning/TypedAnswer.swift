/// Marks the spelling when the learner types a word from its meaning.
public enum TypedAnswer: Equatable, Sendable {
    case correct, oneLetterOff, wrong

    /// Short words are excluded, because one letter often makes another word.
    private static let shortestWordWithSlip = 4

    public init(_ typed: String, for word: Word) {
        let answer = typed.filter { !$0.isWhitespace }.lowercased()
        let spellings = [word.text, word.alsoSpelled].compactMap { $0?.lowercased() }

        if spellings.contains(answer) {
            self = .correct
        } else if spellings.contains(where: { Self.isOneSlip(answer, from: $0) }) {
            self = .oneLetterOff
        } else {
            self = .wrong
        }
    }

    /// How a review counts the answer.
    public var rating: Rating {
        switch self {
        case .correct: .good
        case .oneLetterOff: .hard
        case .wrong: .again
        }
    }

    /// One letter missing, added or changed, or two neighbours swapped.
    private static func isOneSlip(_ answer: String, from spelling: String) -> Bool {
        guard spelling.count >= shortestWordWithSlip else { return false }
        let typed = Array(answer)
        let correct = Array(spelling)
        let start = zip(typed, correct).prefix { $0 == $1 }.count
        let typedRest = typed[start...]
        let correctRest = correct[start...]

        return switch typedRest.count - correctRest.count {
        case 0:
            typedRest.dropFirst() == correctRest.dropFirst()
                || Array(typedRest.prefix(2).reversed()) + typedRest.dropFirst(2) == Array(correctRest)
        case 1:
            typedRest.dropFirst() == correctRest
        case -1:
            typedRest == correctRest.dropFirst()
        default:
            false
        }
    }
}
