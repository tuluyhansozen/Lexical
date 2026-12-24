/// How well the learner recalled a word.
public enum Rating: Int, CaseIterable, Codable, Sendable {
    case again = 1, hard, good, easy
}
