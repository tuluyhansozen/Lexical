import Foundation
import NaturalLanguage

/// Background actor for tokenizing text and extracting lemmas
public actor TokenizationActor {

    /// A tokenized word with its lemma, sentence, and both range forms.
    /// `nsRange` is the UTF-16 range TextKit/UIKit APIs expect; never derive
    /// it from `String.count`.
    public struct TokenizedWord: Sendable {
        public let originalWord: String
        public let lemma: String
        public let range: Range<String.Index>
        public let nsRange: NSRange
        public let sentenceRange: Range<String.Index>?
        public let sentence: String

        public init(
            originalWord: String,
            lemma: String,
            range: Range<String.Index>,
            nsRange: NSRange,
            sentenceRange: Range<String.Index>?,
            sentence: String
        ) {
            self.originalWord = originalWord
            self.lemma = lemma
            self.range = range
            self.nsRange = nsRange
            self.sentenceRange = sentenceRange
            self.sentence = sentence
        }
    }

    private let tokenizer = NLTokenizer(unit: .word)
    private let tagger: NLTagger

    /// Common stop words to filter out
    private let stopWords: Set<String> = [
        "the", "a", "an", "and", "or", "but", "in", "on", "at", "to", "for",
        "of", "with", "by", "from", "is", "are", "was", "were", "be", "been",
        "being", "have", "has", "had", "do", "does", "did", "will", "would",
        "could", "should", "may", "might", "must", "shall", "can", "this",
        "that", "these", "those", "i", "you", "he", "she", "it", "we", "they",
        "my", "your", "his", "her", "its", "our", "their", "what", "which",
        "who", "whom", "when", "where", "why", "how", "all", "each", "every",
        "both", "few", "more", "most", "other", "some", "such", "no", "nor",
        "not", "only", "own", "same", "so", "than", "too", "very", "just",
        "as", "if", "then", "else", "there", "here", "about", "into", "through",
        "during", "before", "after", "above", "below", "between", "under", "again"
    ]

    public init() {
        self.tagger = NLTagger(tagSchemes: [.lemma, .lexicalClass])
    }

    /// Tokenize text and extract lemmas
    /// - Parameter text: The input text to tokenize
    /// - Returns: Array of TokenizedWord with lemmas and ranges
    public func tokenize(_ text: String) async -> [TokenizedWord] {
        var results: [TokenizedWord] = []

        tokenizer.string = text
        tagger.string = text

        // Get sentence boundaries for context extraction
        let sentenceTokenizer = NLTokenizer(unit: .sentence)
        sentenceTokenizer.string = text
        var sentenceBoundaries: [Range<String.Index>] = []
        sentenceTokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            sentenceBoundaries.append(range)
            return true
        }

        // Tokenize words
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            let word = String(text[range]).lowercased()

            // Skip stop words and short words
            guard word.count > 1, !self.stopWords.contains(word) else {
                return true
            }

            // Skip numbers and punctuation-only tokens
            guard word.rangeOfCharacter(from: .letters) != nil else {
                return true
            }

            // Get lemma from tagger
            let (lemmaTag, _) = tagger.tag(at: range.lowerBound, unit: .word, scheme: .lemma)
            let lemma = lemmaTag?.rawValue.lowercased() ?? word

            // Find containing sentence
            let sentenceRange = sentenceBoundaries.first { $0.contains(range.lowerBound) }

            results.append(TokenizedWord(
                originalWord: String(text[range]),
                lemma: lemma,
                range: range,
                nsRange: NSRange(range, in: text),
                sentenceRange: sentenceRange,
                sentence: sentenceRange.map { String(text[$0]).trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
            ))

            return true
        }

        return results
    }
}
