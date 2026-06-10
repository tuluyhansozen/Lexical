import Foundation
import SwiftData
import LexicalCore

@MainActor
class ArticlesViewModel: ObservableObject {
    @Published var articles: [GeneratedArticle] = []
    @Published var isGenerating: Bool = false
    @Published var lastGenerationErrorMessage: String?

    private let articleStore = ArticleStore()
    private let generator: ArticleGenerator

    init() {
        let provider = ArticleLLMProviderFactory.makeDefaultProvider()
        self.generator = ArticleGenerator(store: articleStore, llmProvider: provider)
        loadArticles()
    }

    func loadArticles() {
        Task {
            let loaded = await articleStore.loadAll()
            self.articles = loaded
        }
    }

    @discardableResult
    func generateNewArticle(
        profile: InterestProfile,
        targetWords: [String],
        reinforcementWords: [String] = [],
        stretchWords: [String] = [],
        adaptiveContext: AdaptivePromptContext? = nil,
        userId: String? = nil,
        articleStylePreference: String? = nil
    ) async -> GeneratedArticle? {
        guard !isGenerating else { return nil }
        isGenerating = true
        lastGenerationErrorMessage = nil

        do {
            let article = try await generator.generateArticle(
                profile: profile,
                targetWords: targetWords,
                reinforcementWords: reinforcementWords,
                stretchWords: stretchWords,
                adaptiveContext: adaptiveContext,
                userId: userId,
                articleStylePreference: articleStylePreference
            )
            self.articles.insert(article, at: 0)
            isGenerating = false
            return article
        } catch {
            print("Failed to generate article: \(error)")
            lastGenerationErrorMessage = "We couldn't generate a new article right now. Please try again in a moment."
            isGenerating = false
            return nil
        }
    }
}
