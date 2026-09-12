import Foundation
import SwiftData

public struct GeneratedArticle: Codable, Identifiable, Sendable, Equatable {
    public var id: UUID
    public var title: String
    public var content: String
    public var targetWords: [String] // Lemmas targeted
    public var category: String
    public var generatedDate: Date
    public var difficultyScore: Double
    public var targetRank: Int?
    public var isSaved: Bool

    public init(
        id: UUID = UUID(),
        title: String,
        content: String,
        targetWords: [String],
        category: String,
        generatedDate: Date = Date(),
        difficultyScore: Double,
        targetRank: Int? = nil,
        isSaved: Bool = false
    ) {
        self.id = id
        self.title = title
        self.content = content
        self.targetWords = targetWords
        self.category = category
        self.generatedDate = generatedDate
        self.difficultyScore = difficultyScore
        self.targetRank = targetRank
        self.isSaved = isSaved
    }

    init(record: GeneratedContent) {
        self.id = UUID(uuidString: record.articleId) ?? UUID()
        self.title = record.title
        self.content = record.bodyText
        self.targetWords = record.targetWords
        self.category = record.category
        self.generatedDate = record.createdAt
        self.difficultyScore = record.difficultyScore
        self.targetRank = record.targetRank
        self.isSaved = record.isSaved
    }
}

public protocol ArticleStoring: Sendable {
    func save(_ article: GeneratedArticle) async throws
    func loadAll() async throws -> [GeneratedArticle]
    func load(id: UUID) async throws -> GeneratedArticle?
    func setSaved(_ id: UUID, isSaved: Bool) async throws
    func markViewed(_ id: UUID, viewedAt: Date) async throws
}

public enum ArticleStoreError: Error { case articleNotFound }

public actor ArticleStore: ArticleStoring {
    public static let defaultUnsavedTTL: TimeInterval = 72 * 60 * 60
    private let unsavedTTL: TimeInterval
    private let modelContainer: ModelContainer
    private let now: @Sendable () -> Date

    public init(
        unsavedTTL: TimeInterval = defaultUnsavedTTL,
        modelContainer: ModelContainer = Persistence.sharedModelContainer,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.unsavedTTL = max(60, unsavedTTL)
        self.modelContainer = modelContainer
        self.now = now
    }
    public func save(_ article: GeneratedArticle) throws {
        let context = ModelContext(modelContainer)
        let record = try upsertRecord(for: article, modelContext: context)
        record.touch()
        _ = try cleanupExpiredUnsaved(in: context, now: now())
        try context.save()
    }

    public func loadAll() throws -> [GeneratedArticle] {
        let context = ModelContext(modelContainer)
        _ = try cleanupExpiredUnsaved(in: context, now: now())
        let descriptor = FetchDescriptor<GeneratedContent>(
            sortBy: [SortDescriptor(\GeneratedContent.createdAt, order: .reverse)]
        )
        return try context.fetch(descriptor).map(GeneratedArticle.init(record:))
    }

    public func load(id: UUID) throws -> GeneratedArticle? {
        try loadAll().first { $0.id == id }
    }

    public func setSaved(_ id: UUID, isSaved: Bool = true) throws {
        let context = ModelContext(modelContainer)
        guard let row = try record(for: id.uuidString, in: context) else { throw ArticleStoreError.articleNotFound }
        row.isSaved = isSaved
        row.touch()
        try context.save()
    }

    public func markViewed(_ id: UUID, viewedAt: Date = Date()) throws {
        let context = ModelContext(modelContainer)
        guard let row = try record(for: id.uuidString, in: context) else { throw ArticleStoreError.articleNotFound }
        row.lastViewedAt = viewedAt
        row.touch(now: viewedAt)
        try context.save()
    }

    private func record(
        for articleId: String,
        in modelContext: ModelContext
    ) throws -> GeneratedContent? {
        let descriptor = FetchDescriptor<GeneratedContent>(
            predicate: #Predicate { row in
                row.articleId == articleId
            }
        )
        return try modelContext.fetch(descriptor).first
    }

    private func upsertRecord(
        for article: GeneratedArticle,
        modelContext: ModelContext
    ) throws -> GeneratedContent {
        let articleId = article.id.uuidString
        if let existing = try record(for: articleId, in: modelContext) {
            existing.title = article.title
            existing.bodyText = article.content
            existing.targetWords = article.targetWords
            existing.category = article.category
            existing.difficultyScore = article.difficultyScore
            existing.targetRank = article.targetRank
            existing.createdAt = article.generatedDate
            // A replayed server response must not undo a bookmark made locally.
            existing.isSaved = existing.isSaved || article.isSaved
            return existing
        }

        let created = GeneratedContent(
            articleId: articleId,
            title: article.title,
            bodyText: article.content,
            targetWords: article.targetWords,
            category: article.category,
            difficultyScore: article.difficultyScore,
            targetRank: article.targetRank,
            createdAt: article.generatedDate,
            isSaved: article.isSaved
        )
        modelContext.insert(created)
        return created
    }

    private func cleanupExpiredUnsaved(
        in modelContext: ModelContext,
        now: Date
    ) throws -> Int {
        let cutoff = now.addingTimeInterval(-unsavedTTL)
        var newestDescriptor = FetchDescriptor<GeneratedContent>(
            predicate: #Predicate { !$0.isSaved },
            sortBy: [SortDescriptor(\GeneratedContent.createdAt, order: .reverse), SortDescriptor(\GeneratedContent.articleId)]
        )
        newestDescriptor.fetchLimit = 1
        let protectedID = try modelContext.fetch(newestDescriptor).first?.articleId
        let descriptor = FetchDescriptor<GeneratedContent>(
            predicate: #Predicate { row in
                row.isSaved == false && row.createdAt < cutoff
            }
        )
        // Keep the last unsaved article until a replacement is durable. Without
        // a verified server quota window, time alone must not empty the feed.
        let expired = try modelContext.fetch(descriptor).filter { $0.articleId != protectedID }
        for row in expired {
            modelContext.delete(row)
        }
        if !expired.isEmpty {
            try modelContext.save()
        }
        return expired.count
    }
}
