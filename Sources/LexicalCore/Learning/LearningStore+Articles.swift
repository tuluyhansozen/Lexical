import Foundation

/// The articles that the server writes for the learner.
extension LearningStore {
    /// Without Premium only the newest article is open.
    public func isOpen(_ article: Article) -> Bool {
        isPremium || article.id == articles.first?.id
    }

    /// How many more words the learner must add before their first article.
    public var wordsUntilFirstArticle: Int {
        max(0, Limits.fewestArticleWords - learningEntries.count)
    }

    /// The words that the next article uses: those with the nearest reviews,
    /// because reading them again helps most.
    public var wordsForNextArticle: [Word] {
        learningEntries
            .sorted { ($0.dueAt ?? .distantFuture, $0.wordID) < ($1.dueAt ?? .distantFuture, $1.wordID) }
            .compactMap { catalog[$0.wordID] }
            .prefix(Limits.mostArticleWords)
            .map(\.self)
    }

    /// What the next articles are about. Empty until the learner chooses.
    public var interests: Set<Interest> {
        Set((profile?.interestValues ?? []).compactMap(Interest.init(rawValue:)))
    }

    /// The level that the next article is written at.
    public var articleLevel: String {
        let rank = levelRank ?? 0
        return Limits.articleLevels.first { rank <= $0.highestRank }?.level ?? "C2"
    }

    /// When the next article can be written, or nil if that is now.
    public var nextArticleAt: Date? {
        guard let newest = savedArticles.first else { return nil }
        let next = isPremium ? newest.nextWithPremium : newest.nextWithoutPremium
        return next > now() ? next : nil
    }

    /// Saves an article from the server. One that is already saved only gets
    /// its new times.
    public func save(_ article: Article, nextWithoutPremium: Date, nextWithPremium: Date) throws {
        let content = try JSONEncoder().encode(article)
        try save {
            if let saved = saved(article) {
                saved.nextWithoutPremium = nextWithoutPremium
                saved.nextWithPremium = nextWithPremium
                return
            }
            let new = SavedArticle(
                articleID: article.id,
                content: content,
                receivedAt: now(),
                nextWithoutPremium: nextWithoutPremium,
                nextWithPremium: nextWithPremium
            )
            context.insert(new)
            savedArticles.insert(new, at: 0)
            articles.insert(article, at: 0)
        }
    }

    public func date(of article: Article) -> Date? {
        saved(article)?.receivedAt
    }

    // MARK: - Recall check

    /// The learner's words in the article that they still have in their list.
    public func wordsToCheck(after article: Article) -> [Word] {
        article.words.compactMap { catalog[$0.id] }.filter { status(of: $0)?.isAdded == true }
    }

    public func isChecked(_ article: Article) -> Bool {
        saved(article)?.checkedAt != nil
    }

    public func finishCheck(of article: Article) throws {
        guard let saved = saved(article), saved.checkedAt == nil else { return }
        try save { saved.checkedAt = now() }
    }

    /// Whether an answer after reading counts as a review. It doesn't on a day
    /// on which the word was already practised or reviewed.
    public func countsAfterReading(_ word: Word) -> Bool {
        guard let entry = entries[word.id] else { return false }
        return entry.status.isAdded && entry.memory != nil && gapDays(of: entry) > 0
    }

    private func saved(_ article: Article) -> SavedArticle? {
        savedArticles.first { $0.articleID == article.id }
    }

    private var learningEntries: [WordEntry] {
        entries.values.filter { $0.status == .learning }
    }
}
