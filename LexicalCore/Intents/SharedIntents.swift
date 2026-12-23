import AppIntents
import Foundation

// Intents in this file may execute inside the widget extension. None of them
// open the SwiftData store; they read the app-written widget snapshot and
// stage work for the app through app-group file queues.

// MARK: - App Entity Conformance

public struct VocabularyItemEntity: AppEntity {
    public static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Vocabulary Item")
    public static var defaultQuery = VocabularyItemQuery()

    public var id: String
    public var lemma: String

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(lemma)")
    }

    public init(id: String, lemma: String) {
        self.id = id
        self.lemma = lemma
    }

    init(card: WidgetDueCard) {
        self.init(id: card.lemma, lemma: card.lemma)
    }
}

public struct VocabularyItemQuery: EntityQuery {
    public init() {}

    public func entities(for identifiers: [String]) async throws -> [VocabularyItemEntity] {
        let requested = Set(identifiers)
        return dueCards().filter { requested.contains($0.lemma) }.map(VocabularyItemEntity.init(card:))
    }

    /// Bounded by `WidgetSnapshot.maxDueCards`.
    public func suggestedEntities() async throws -> [VocabularyItemEntity] {
        dueCards().map(VocabularyItemEntity.init(card:))
    }

    private func dueCards() -> [WidgetDueCard] {
        WidgetSnapshotStore.appGroup()?.read()?.dueCards ?? []
    }
}

// MARK: - Intents

public struct StartReviewIntent: AppIntent {
    public static var title: LocalizedStringResource = "Start Review Session"
    public static var description = IntentDescription("Opens the app and starts a review session.")
    public static var openAppWhenRun: Bool = true

    public init() {}

    // Staged before the app opens so cold and warm launches both consume it.
    public func perform() async throws -> some IntentResult {
        try PendingRouteStore.appGroup()?.stage(.reviewSession)
        return .result()
    }
}

public struct GetDueCountIntent: AppIntent {
    public static var title: LocalizedStringResource = "Check Due Reviews"
    public static var description = IntentDescription("Checks how many cards are due for review.")

    public init() {}

    public func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        let count = WidgetSnapshotStore.appGroup()?.read()?.dueCount ?? 0
        return .result(
            value: count,
            dialog: IntentDialog(LocalizedStringResource("You have \(count) cards due for review.", bundle: .lexicalCore))
        )
    }
}

public struct GradeCardIntent: AppIntent {
    public static var title: LocalizedStringResource = "Grade Card"
    public static var description = IntentDescription("Grades a specific card from a widget.")
    public static var openAppWhenRun: Bool = true

    @Parameter(title: "Lemma")
    public var lemma: String?

    @Parameter(title: "Grade")
    public var grade: Int?

    public init() {}

    public init(lemma: String, grade: Int) {
        self.lemma = lemma
        self.grade = grade
    }

    // Stages one idempotent command; the app validates the current due state
    // and writes it through ReviewWriteCoordinator. Placeholder text and
    // caught-up widgets never match the snapshot, so they are never graded.
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let lemma = lemma?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !lemma.isEmpty, let grade, (1...4).contains(grade) else {
            return .result(dialog: IntentDialog(LocalizedStringResource("This card can't be graded.", bundle: .lexicalCore)))
        }
        guard let snapshot = WidgetSnapshotStore.appGroup()?.read(),
              snapshot.dueCards.contains(where: { $0.lemma == lemma }) else {
            return .result(dialog: IntentDialog(
                LocalizedStringResource("\(lemma) is no longer due. Open Lexical to review.", bundle: .lexicalCore)
            ))
        }

        // Same widget state + same lemma → same ID, so a double tap before the
        // app refreshes the snapshot cannot apply two FSRS transitions.
        let command = PendingReviewCommand(
            id: "widget-\(lemma)-\(Int(snapshot.generatedAt.timeIntervalSince1970))",
            lemma: lemma,
            grade: grade,
            createdAt: Date()
        )
        try PendingReviewCommandStore.appGroup()?.stage(command)
        return .result(dialog: IntentDialog(
            LocalizedStringResource("Marked \(lemma) as recalled. Lexical will save it.", bundle: .lexicalCore)
        ))
    }
}
