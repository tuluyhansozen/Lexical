import Foundation
import Observation
import SwiftUI
import LexicalCore

enum AppPresentation: Equatable, Identifiable {
    case article(id: UUID)
    case prompt(lemma: String, definition: String?)

    var id: String {
        switch self {
        case .article(let id): return "article:\(id.uuidString)"
        case .prompt(let lemma, let definition): return "prompt:\(lemma):\(definition ?? "")"
        }
    }
}

/// The only object that mutates tab selection and modal presentation. Every
/// entry path (deep link, notification, widget, intent) ends here.
@MainActor
@Observable
final class AppRouter {
    var selectedTab = 0
    private(set) var reviewStartSignal: UInt64 = 0
    var presentation: AppPresentation?
    var routeError: String?
    private let pendingRoutes: PendingRouteStore?

    init(pendingRoutes: PendingRouteStore? = .appGroup()) {
        self.pendingRoutes = pendingRoutes
    }

    /// Claims everything staged by notifications, widgets, and intents and
    /// navigates to the newest. Older routes are superseded; nothing replays
    /// after a relaunch because claiming removes the files.
    func consumePendingRoutes() {
        guard let pendingRoutes else { return }
        let staged = pendingRoutes.claimAll()
        guard let latest = staged.last else { return }
        navigate(to: latest.route)
        for route in staged { pendingRoutes.complete(route.id) }
    }

    func navigate(to route: AppRoute) {
        routeError = nil
        switch route {
        case .readingTab:
            selectedTab = 0
            presentation = nil
        case .article(let id):
            selectedTab = 0
            presentation = .article(id: id)
        case .reviewSession:
            selectedTab = 2
            presentation = nil
            reviewStartSignal &+= 1
        case .promptCard(let lemma, let definition):
            selectedTab = 2
            presentation = .prompt(lemma: lemma, definition: definition)
        }
    }

    func handle(url: URL) {
        guard url.scheme?.lowercased() == "lexical" else { return }
        // A live link is the user's newest intent; stale staged routes must
        // not surface after it.
        pendingRoutes?.discardAll()
        do {
            navigate(to: try AppRoute(url: url))
        } catch { routeError = String(localized: "This link cannot be opened. Return to Reading to choose an available article.") }
    }
}

@MainActor
@Observable
final class ArticleDestinationModel {
    private(set) var state: Loadable<GeneratedArticle> = .idle
    private let articleStore: any ArticleStoring
    private var revision: UInt64 = 0

    init(articleStore: any ArticleStoring = ArticleStore()) { self.articleStore = articleStore }

    func load(id: UUID) async {
        revision &+= 1
        let current = revision
        state = .loading
        do {
            let article = try await articleStore.load(id: id)
            guard current == revision else { return }
            try Task.checkCancellation()
            guard let article else {
                state = .failed(String(
                    localized: "This article is no longer stored on this device. Return to Reading to choose another article."
                ))
                return
            }
            state = .loaded(article)
        } catch is CancellationError {
            if current == revision { state = .idle }
        } catch {
            if current == revision { state = .failed(String(localized: "This article could not be loaded. Retry or return to Reading.")) }
        }
    }
}

struct ArticleDestinationView: View {
    let articleID: UUID
    @State private var model = ArticleDestinationModel()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            switch model.state {
            case .idle, .loading:
                ProgressView("Loading article…")
            case .loaded(let article):
                ReaderView(title: article.title, content: article.content, focusLemmas: article.targetWords)
                    .task(id: article.id) { await recordExposure(article) }
            case .failed(let message):
                ContentUnavailableView {
                    Label("Article unavailable", systemImage: "book.closed")
                } description: {
                    Text(message)
                } actions: {
                    Button("Retry") { Task { await model.load(id: articleID) } }
                    Button("Return to Reading") { dismiss() }
                }
                .accessibilityIdentifier("reading.articleUnavailable")
            }
        }
        .task(id: articleID) { await model.load(id: articleID) }
    }

    private func recordExposure(_ article: GeneratedArticle) async {
        do {
            try await ArticleStore().markViewed(article.id)
            let lemmas = Set(article.targetWords.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
            for lemma in lemmas where !lemma.isEmpty {
                try Task.checkCancellation()
                _ = try await ReviewWriteCoordinator.submitImplicitExposure(lemma: lemma)
            }
        } catch {
            // An optional exposure write must not prevent reading stored content.
            // Never log the user's article text or target vocabulary.
            print("ArticleDestination: reading exposure could not be recorded")
        }
    }
}
