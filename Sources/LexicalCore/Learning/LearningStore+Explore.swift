import Foundation

/// Word families, and which of them are open to the learner.
extension LearningStore {
    /// The one family that is open without Premium. The weeks start on the day
    /// the learner started, so everyone gets each family for a full week.
    public var familyOfTheWeek: WordFamily? {
        guard let week = weeksSinceStart, !catalog.families.isEmpty else { return nil }
        return catalog.families[week % catalog.families.count]
    }

    /// The day on which the next family opens to free learners.
    public var nextFamilyDay: Date? {
        guard let startDay, let week = weeksSinceStart else { return nil }
        return calendar.date(byAdding: .day, value: (week + 1) * Limits.freeFamilyDays, to: startDay)
    }

    /// The families that are open besides the one of the week. Only Premium opens them.
    public var otherOpenFamilies: [WordFamily] {
        guard isPremium else { return [] }
        let current = familyOfTheWeek
        return catalog.families.filter { $0 != current }
    }

    private var startDay: Date? {
        profile.map { calendar.startOfDay(for: $0.createdAt) }
    }

    private var weeksSinceStart: Int? {
        guard let startDay else { return nil }
        return max(0, days(from: startDay, to: today)) / Limits.freeFamilyDays
    }
}
