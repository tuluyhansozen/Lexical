import WidgetKit
import SwiftUI
import LexicalCore

// The widget process never opens the SwiftData store. It renders the
// immutable snapshot the app writes into the app-group container.
struct MicroDoseProvider: TimelineProvider {
    private static let placeholderEntry = MicroDoseEntry(
        date: Date(),
        dueCard: WidgetDueCard(
            lemma: "Ineffable",
            definition: "Too great to be expressed in words."
        ),
        learnedCount: 3,
        totalGoal: 5
    )

    func placeholder(in context: Context) -> MicroDoseEntry {
        Self.placeholderEntry
    }

    func getSnapshot(in context: Context, completion: @escaping (MicroDoseEntry) -> Void) {
        if context.isPreview {
            completion(Self.placeholderEntry)
            return
        }
        completion(currentEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MicroDoseEntry>) -> Void) {
        let timeline = Timeline(
            entries: [currentEntry()],
            policy: .after(Date().addingTimeInterval(3600))
        )
        completion(timeline)
    }

    private func currentEntry() -> MicroDoseEntry {
        guard let snapshot = WidgetSnapshotStore.appGroup()?.read() else {
            return MicroDoseEntry(
                date: Date(),
                dueCard: nil,
                learnedCount: 0,
                totalGoal: WidgetSnapshotService.fallbackDailyGoal
            )
        }
        return MicroDoseEntry(snapshot: snapshot, date: Date())
    }
}

struct MicroDoseWidgetEntryView: View {
    var entry: MicroDoseProvider.Entry

    var body: some View {
        MicroDoseWidgetView(entry: entry)
            .containerBackground(for: .widget) {
                Color.uiSurface
            }
    }
}

struct MicroDoseWidget: Widget {
    static let kind = WidgetConstants.microDoseKind

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: MicroDoseProvider()) { entry in
            MicroDoseWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Micro-Dose")
        .description("Track your daily progress and see up-next reviews.")
        .supportedFamilies([.systemMedium])
    }
}
