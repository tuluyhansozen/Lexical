import Foundation
import SwiftData

/// Erases everything the learner produced on this device. Seed vocabulary
/// (lexemes, roots) is app content, not user data, and stays.
public enum LearningDataEraser {
    public static func eraseAll(in context: ModelContext) throws {
        try delete(UserWordState.self, in: context)
        try delete(ReviewEvent.self, in: context)
        try delete(DiscoveredLexeme.self, in: context)
        try delete(GeneratedContent.self, in: context)
        try delete(UsageLedger.self, in: context)
        try delete(InterestProfile.self, in: context)
        try delete(UserProfile.self, in: context)
        try context.save()
    }

    private static func delete<Model: PersistentModel>(_ type: Model.Type, in context: ModelContext) throws {
        for row in try context.fetch(FetchDescriptor<Model>()) {
            context.delete(row)
        }
    }
}
