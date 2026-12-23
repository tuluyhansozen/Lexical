import Foundation
import SwiftData
import LexicalCore

enum Loadable<Value> {
    case idle, loading, loaded(Value), failed(String)
}

@MainActor
class ArticlesViewModel: ObservableObject {
    @Published private(set) var loadState: Loadable<[GeneratedArticle]> = .idle
    var articles: [GeneratedArticle] {
        if case .loaded(let articles) = loadState { return articles }
        return []
    }
    @Published var isGenerating: Bool = false
    @Published var lastGenerationError: ArticleGenerationError?
    @Published var lastGenerationErrorMessage: String?

    private let articleStore: any ArticleStoring
    private var loadRevision: UInt64 = 0
    private let accessService: ArticleGenerationAccessService?
    let accountSession: AccountSession
    let isServiceConfigured: Bool
    private let requestJournal = ArticleGenerationRequestJournal()

    init(
        configuration: ArticleServiceConfiguration? = try? .production(),
        articleStore: any ArticleStoring = ArticleStore()
    ) {
        self.articleStore = articleStore
        let store = KeychainBackendSessionStore()
        let api = configuration.map { HTTPArticleBackendAPI(configuration: $0) }
        isServiceConfigured = configuration != nil
        accessService = api.map { ArticleGenerationAccessService(api: $0, sessionStore: store) }
        accountSession = AccountSession(sessionStore: store, api: api, accessService: accessService)
    }

    func loadArticles() async {
        loadRevision &+= 1
        let revision = loadRevision
        loadState = .loading
        do {
            let loaded = try await articleStore.loadAll()
            guard revision == loadRevision else { return }
            try Task.checkCancellation()
            loadState = .loaded(loaded)
        } catch is CancellationError {
            if revision == loadRevision { loadState = .idle }
        } catch {
            if revision == loadRevision {
                loadState = .failed(String(
                    localized: "Your articles could not be loaded. Retry to read the content stored on this device."
                ))
            }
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
        lastGenerationError = nil
        lastGenerationErrorMessage = nil
        defer { isGenerating = false }

        if let accessService {
            var attemptedRequest: PendingArticleRequest?
            do {
                await accountSession.refreshCredentialState()
                guard case .signedIn(let accountID) = accountSession.state else { throw ArticleGenerationError.signInRequired }
                let payload = ArticleGenerationRequestPayload(
                    topics: profile.selectedTags,
                    targetWords: targetWords,
                    reinforcementWords: reinforcementWords,
                    stretchWords: stretchWords,
                    lexicalRank: adaptiveContext?.lexicalRank ?? 2500,
                    articleStylePreference: articleStylePreference,
                    transactionJWS: await SubscriptionEntitlementService.shared
                        .currentVerifiedTransactionJWS()
                )
                let pendingRequest = try requestJournal.request(accountID: accountID, payload: payload)
                attemptedRequest = pendingRequest
                let result = try await accessService.generateArticle(
                    accountID: accountID,
                    payload: pendingRequest.payload,
                    idempotencyKey: pendingRequest.idempotencyKey
                )
                let article = GeneratedArticle(
                    id: result.articleId,
                    title: result.title,
                    content: result.bodyText,
                    targetWords: result.targetWords,
                    category: pendingRequest.payload.topics.first ?? "General",
                    difficultyScore: 0.5
                )
                try await articleStore.save(article)
                try requestJournal.finish(pendingRequest)
                await loadArticles()
                return article
            } catch let error as ArticleGenerationError {
                if let attemptedRequest {
                    do {
                        try requestJournal.recordFailure(error, for: attemptedRequest)
                    } catch {
                        lastGenerationError = .serviceUnavailable
                        lastGenerationErrorMessage = String(localized: "Request recovery could not be saved. Please retry.")
                        return nil
                    }
                }
                if error == .signInRequired || error == .quotaExhausted {
                    await accountSession.refreshCredentialState()
                }
                lastGenerationError = error
                lastGenerationErrorMessage = error.errorDescription
                return nil
            } catch {
                lastGenerationError = .serviceUnavailable
                lastGenerationErrorMessage =
                    ArticleGenerationError.serviceUnavailable.errorDescription
                return nil
            }
        }

        lastGenerationError = .misconfigured("no article service endpoint")
        lastGenerationErrorMessage =
            ArticleGenerationError.misconfigured("no article service endpoint")
                .errorDescription
        return nil
    }
}
