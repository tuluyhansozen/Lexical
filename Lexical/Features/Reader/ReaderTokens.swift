import Foundation
import LexicalCore

/// A selectable lexical word in the article. `nsRange` is the UTF-16 range
/// that `UITextView`/TextKit APIs use.
struct ReaderToken: Equatable, Sendable {
    let word: String
    let lemma: String
    let nsRange: NSRange
    let sentence: String
    var state: VocabularyState
    var isFocus: Bool
}

enum ReaderTextRange {
    /// `NSAttributedString` length is UTF-16 units, never `String.count`.
    static func utf16Length(_ text: String) -> Int {
        (text as NSString).length
    }
}

/// Visual emphasis. Every token is selectable; only vocabulary the app is
/// tracking gets emphasis: focus words (solid underline, tinted background)
/// and words being learned (dotted underline). Colour is never the only cue.
enum ReaderTokenStyle {
    struct Emphasis: Equatable {
        static let plain = Emphasis(
            usesHighlightColor: false, mediumWeight: false, underlined: false,
            dottedUnderline: false, highlightedBackground: false
        )

        let usesHighlightColor: Bool
        let mediumWeight: Bool
        let underlined: Bool
        let dottedUnderline: Bool
        let highlightedBackground: Bool
    }

    static func emphasis(for token: ReaderToken) -> Emphasis {
        switch (token.isFocus, token.state) {
        case (_, .learning):
            return Emphasis(
                usesHighlightColor: true, mediumWeight: true, underlined: true,
                dottedUnderline: true, highlightedBackground: token.isFocus
            )
        case (true, .new), (true, .unknown):
            return Emphasis(
                usesHighlightColor: true, mediumWeight: true, underlined: true,
                dottedUnderline: false, highlightedBackground: true
            )
        case (true, .known):
            return Emphasis(
                usesHighlightColor: false, mediumWeight: false, underlined: false,
                dottedUnderline: false, highlightedBackground: true
            )
        case (false, .new), (false, .unknown), (false, .known):
            return .plain
        }
    }
}

/// Non-coordinate access to words: the VoiceOver rotor walks these tokens by
/// moving the native text selection, and the custom action opens the word
/// under that selection.
enum ReaderAccessibilityModel {
    static func announcement(for token: ReaderToken) -> String {
        let state: String
        switch token.state {
        case .new, .unknown: state = String(localized: "new")
        case .learning: state = String(localized: "learning")
        case .known: state = String(localized: "known")
        }
        return token.isFocus
            ? String(localized: "\(token.word), \(state) focus word")
            : String(localized: "\(token.word), \(state)")
    }

    /// The emphasised vocabulary (focus and learning words), in text order.
    static func rotorTokens(_ tokens: [ReaderToken]) -> [ReaderToken] {
        tokens
            .filter { ReaderTokenStyle.emphasis(for: $0) != .plain }
            .sorted { $0.nsRange.location < $1.nsRange.location }
    }

    static func next(after selection: NSRange?, forward: Bool, in tokens: [ReaderToken]) -> ReaderToken? {
        guard let selection else { return forward ? tokens.first : tokens.last }
        if forward {
            return tokens.first { $0.nsRange.location > selection.location }
        }
        return tokens.last { $0.nsRange.location < selection.location }
    }

    static func token(at utf16Offset: Int, in tokens: [ReaderToken]) -> ReaderToken? {
        tokens.first { NSLocationInRange(utf16Offset, $0.nsRange) }
    }
}
