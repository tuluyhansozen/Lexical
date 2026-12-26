import LexicalCore
import SwiftUI

struct ArticleRow: View {
    @Environment(LearningStore.self) private var store
    let article: Article

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(article.title)
                    .font(.system(.headline, design: .serif))
                    .foregroundStyle(Color(.ink))
                if let date = store.date(of: article) {
                    Text(date, format: .dateTime.day().month(.wide))
                        .font(.subheadline)
                        .foregroundStyle(Color(.softInk))
                }
            }
            Spacer()
            Image(systemName: store.isOpen(article) ? "chevron.right" : "lock.fill")
                .foregroundStyle(Color(.softInk))
                .accessibilityHidden(true)
        }
        .multilineTextAlignment(.leading)
        .padding(.vertical, 14)
        .contentShape(.rect)
    }
}
