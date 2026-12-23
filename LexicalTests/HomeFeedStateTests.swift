import Foundation
import XCTest
import LexicalCore
@testable import Lexical

@MainActor
final class HomeFeedStateTests: XCTestCase {
    func testLoadingNeverBecomesEmptyAndFailureCanRetry() async {
        let store = ControlledArticleStore()
        let model = ArticlesViewModel(configuration: nil, articleStore: store)
        if case .idle = model.loadState {} else { XCTFail("Starts idle, not empty") }
        let first = Task { await model.loadArticles() }
        await store.waitForLoad()
        if case .loading = model.loadState {} else { XCTFail("Pending load needs a placeholder") }
        await store.failLoad()
        await first.value
        if case .failed = model.loadState {} else { XCTFail("Failure must not look empty") }

        let retry = Task { await model.loadArticles() }
        await store.waitForLoad()
        if case .loading = model.loadState {} else { XCTFail("Retry returns to loading") }
        await store.finishLoad([])
        await retry.value
        if case .loaded(let articles) = model.loadState {
            XCTAssertTrue(articles.isEmpty)
        } else { XCTFail("Only a successful empty result shows the empty CTA") }
    }
}

actor ControlledArticleStore: ArticleStoring {
    private var pending: CheckedContinuation<[GeneratedArticle], Error>?
    private var waiters: [CheckedContinuation<Void, Never>] = []
    func loadAll() async throws -> [GeneratedArticle] {
        try await withCheckedThrowingContinuation { continuation in
            pending = continuation
            waiters.forEach { $0.resume() }
            waiters.removeAll()
        }
    }
    func waitForLoad() async {
        if pending != nil { return }
        await withCheckedContinuation { waiters.append($0) }
    }
    func finishLoad(_ articles: [GeneratedArticle]) { pending?.resume(returning: articles); pending = nil }
    func failLoad() { pending?.resume(throwing: CocoaError(.fileReadCorruptFile)); pending = nil }
    func save(_ article: GeneratedArticle) async throws {}
    func load(id: UUID) async throws -> GeneratedArticle? { nil }
    func setSaved(_ id: UUID, isSaved: Bool) async throws {}
    func markViewed(_ id: UUID, viewedAt: Date) async throws {}
}
