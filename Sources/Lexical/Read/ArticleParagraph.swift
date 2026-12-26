import LexicalCore
import SwiftUI

/// A paragraph in which every word can be tapped.
struct ArticleParagraph: View {
    let text: String
    let article: Article
    let onTap: (String) -> Void

    var body: some View {
        let words = wordRanges
        Text(linkedText(words))
            .font(.system(.title3, design: .serif))
            .lineSpacing(6)
            .tint(Color(.ink))
            .environment(\.openURL, OpenURLAction { url in
                if let index = Int(url.absoluteString.dropFirst(Self.linkStart.count)), words.indices.contains(index) {
                    onTap(String(text[words[index]]))
                }
                return .handled
            })
    }

    /// Links are the only way to make parts of a text tappable, so each word
    /// links to its own number.
    private static let linkStart = "word:"

    private var wordRanges: [Range<String.Index>] {
        var ranges: [Range<String.Index>] = []
        text.enumerateSubstrings(in: text.startIndex..., options: [.byWords, .substringNotRequired]) { _, range, _, _ in
            ranges.append(range)
        }
        return ranges
    }

    private func linkedText(_ words: [Range<String.Index>]) -> AttributedString {
        var linked = AttributedString()
        var position = text.startIndex
        for (index, range) in words.enumerated() {
            linked += AttributedString(text[position..<range.lowerBound])
            var word = AttributedString(text[range])
            word.link = URL(string: "\(Self.linkStart)\(index)")
            if article.learningWordID(for: String(text[range])) != nil {
                word.font = .system(.title3, design: .serif, weight: .semibold)
                word.foregroundColor = Color(.accent)
                word.underlineStyle = .single
            } else {
                word.foregroundColor = Color(.ink)
            }
            linked += word
            position = range.upperBound
        }
        return linked + AttributedString(text[position...])
    }
}
