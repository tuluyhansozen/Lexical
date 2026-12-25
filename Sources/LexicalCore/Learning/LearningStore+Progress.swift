import Foundation

/// The learner's word list and results.
extension LearningStore {
    public func status(of word: Word) -> WordStatus? {
        entries[word.id]?.status
    }

    public func nextReview(of word: Word) -> Date? {
        entries[word.id]?.dueAt
    }

    public func words(with status: WordStatus) -> [Word] {
        alphabetical(entries.values.filter { $0.status == status })
    }

    /// Searches everything the learner has decided about, whatever its status.
    public func words(matching search: String) -> [Word] {
        alphabetical(entries.values.filter { entry in
            catalog[entry.wordID]?.text.localizedStandardContains(search) ?? false
        })
    }

    public func count(of status: WordStatus) -> Int {
        entries.values.count(where: { $0.status == status })
    }

    /// Reviews on each of the last `dayCount` days, oldest first.
    public func reviewHistory(dayCount: Int) -> [DayCount] {
        let firstDay = day(after: 1 - dayCount)
        let recent = reviews.reversed().prefix { $0.reviewedAt >= firstDay }
        let reviewsByDay = Dictionary(grouping: recent) { calendar.startOfDay(for: $0.reviewedAt) }
        return (0..<dayCount).reversed().map { daysAgo in
            let day = day(after: -daysAgo)
            return DayCount(day: day, count: reviewsByDay[day]?.count ?? 0)
        }
    }

    /// Words due on each of the next `dayCount` days, starting tomorrow.
    /// Words that did not fit today are due tomorrow.
    public func upcomingReviews(dayCount: Int) -> [DayCount] {
        let dueDays = entries.values.compactMap(\.dueAt)
        let tomorrow = day(after: 1)
        let waiting = dueDays.count(where: { $0 < tomorrow }) - todaysReviews.count
        return (0..<dayCount).map { offset in
            let start = day(after: offset + 1)
            let end = day(after: offset + 2)
            let due = dueDays.count(where: { $0 >= start && $0 < end })
            return DayCount(day: start, count: due + (offset == 0 ? waiting : 0))
        }
    }

    public var dueTomorrow: Int {
        upcomingReviews(dayCount: 1).first?.count ?? 0
    }

    /// The share of reviews after 30 days or more in which the word was still
    /// remembered. Nil until there is such a review.
    public var longTermRecall: Double? {
        let longGaps = reviews.filter { $0.gapDays >= Limits.knownGapDays }
        guard !longGaps.isEmpty else { return nil }
        let recalled = longGaps.count(where: { $0.ratingValue != Rating.again.rawValue })
        return Double(recalled) / Double(longGaps.count)
    }

    private func alphabetical(_ entries: [WordEntry]) -> [Word] {
        entries
            .compactMap { catalog[$0.wordID] }
            .sorted { $0.text.localizedStandardCompare($1.text) == .orderedAscending }
    }
}
