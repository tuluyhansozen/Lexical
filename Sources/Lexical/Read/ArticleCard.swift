import LexicalCore
import SwiftUI

/// The newest article, with its first lines.
struct ArticleCard: View {
    let article: Article

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(article.title)
                .font(.serifTitle)
                .foregroundStyle(Color(.ink))
            Text(article.paragraphs.first ?? "")
                .font(.system(.body, design: .serif))
                .foregroundStyle(Color(.softInk))
                .lineLimit(3)
            Label("Read", systemImage: "book")
                .font(.headline)
                .foregroundStyle(Color(.accent))
        }
        .multilineTextAlignment(.leading)
        .cardSurface()
        .contentShape(.rect(cornerRadius: 24))
        .accessibilityElement(children: .combine)
    }
}
