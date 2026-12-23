import Foundation

public enum RecallAnswerResult: Equatable, Sendable {
    case correct
    case close
    case incorrect
    case empty
}

/// Judges a typed recall answer against the lemma and its configured
/// synonyms. Case, surrounding whitespace, punctuation, and diacritics are
/// ignored; a single-character typo on a word of four or more letters is
/// "close" rather than wrong.
public enum RecallAnswerEvaluator {
    static let minimumLengthForTypoTolerance = 4

    public static func evaluate(_ input: String, accepting accepted: [String]) -> RecallAnswerResult {
        let answer = normalize(input)
        guard !answer.isEmpty else { return .empty }
        let targets = accepted.map(normalize).filter { !$0.isEmpty }
        if targets.contains(answer) { return .correct }
        let close = targets.contains { target in
            target.count >= minimumLengthForTypoTolerance
                && answer.count >= minimumLengthForTypoTolerance
                && editDistance(answer, target) == 1
        }
        return close ? .close : .incorrect
    }

    static func normalize(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: nil)
            .lowercased()
            .filter { $0.isLetter || $0.isNumber || $0 == " " }
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: " ").joined(separator: " ")
    }

    /// Levenshtein distance over Characters; inputs are short words.
    static func editDistance(_ lhs: String, _ rhs: String) -> Int {
        let source = Array(lhs), target = Array(rhs)
        if source.isEmpty { return target.count }
        if target.isEmpty { return source.count }
        var previous = Array(0...target.count)
        for (row, sourceChar) in source.enumerated() {
            var current = [row + 1]
            for (column, targetChar) in target.enumerated() {
                let substitution = previous[column] + (sourceChar == targetChar ? 0 : 1)
                current.append(min(previous[column + 1] + 1, current[column] + 1, substitution))
            }
            previous = current
        }
        return previous[target.count]
    }
}
