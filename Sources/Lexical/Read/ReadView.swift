import LexicalCore
import SwiftUI

/// The learner's articles. Without Premium only the newest one opens.
struct ReadView: View {
    @Environment(LearningStore.self) private var store
    @Environment(ArticleService.self) private var service
    @State private var isOfferOpen = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if service.isWriting || service.problem != nil || store.nextArticleAt == nil {
                        NextArticleCard()
                    }
                    if let newest = store.articles.first {
                        NavigationLink(value: newest) { ArticleCard(article: newest) }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("newest-article")
                    }
                    if !service.isWriting, let date = store.nextArticleAt {
                        Text("Your next article can be written from \(date, format: .dateTime.weekday(.wide).day().month(.wide).hour().minute()).")
                            .font(.footnote)
                            .foregroundStyle(Color(.softInk))
                    }
                    if !store.isPremium, !store.articles.isEmpty {
                        SecondaryButton("Get an Article a Day with Premium") { isOfferOpen = true }
                            .accessibilityIdentifier("premium-offer")
                    }
                    if store.articles.count > 1 { earlierArticles }
                }
                .padding()
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(Color(.paper))
            .navigationTitle("Read")
            .navigationDestination(for: Article.self) { ArticleView(article: $0) }
            .sheet(isPresented: $isOfferOpen) { PremiumView() }
        }
    }

    @ViewBuilder private var earlierArticles: some View {
        Text("Earlier Articles")
            .font(.headline)
            .foregroundStyle(Color(.ink))
            .accessibilityAddTraits(.isHeader)
        LazyVStack(spacing: 0) {
            ForEach(store.articles.dropFirst()) { article in
                VStack(spacing: 0) {
                    if store.isOpen(article) {
                        NavigationLink(value: article) { ArticleRow(article: article) }
                            .accessibilityIdentifier("open-article")
                    } else {
                        Button { isOfferOpen = true } label: { ArticleRow(article: article) }
                            .accessibilityIdentifier("locked-article")
                            .accessibilityHint("Opens with Premium")
                    }
                    Divider()
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
        .background(Color(.card), in: .rect(cornerRadius: 24))
    }
}
