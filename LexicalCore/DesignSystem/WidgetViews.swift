import SwiftUI
import WidgetKit
import AppIntents

// Shared between the widget extension and app previews.
public struct MicroDoseEntry: Equatable, TimelineEntry {
    public let date: Date
    public let dueCard: WidgetDueCard?
    public let learnedCount: Int
    public let totalGoal: Int

    public init(
        date: Date,
        dueCard: WidgetDueCard?,
        learnedCount: Int,
        totalGoal: Int
    ) {
        self.date = date
        self.dueCard = dueCard
        self.learnedCount = learnedCount
        self.totalGoal = totalGoal
    }

    public init(snapshot: WidgetSnapshot, date: Date = Date()) {
        self.init(
            date: date,
            dueCard: snapshot.dueCard,
            learnedCount: snapshot.learnedCount,
            totalGoal: snapshot.dailyGoal
        )
    }
}

public struct MicroDoseWidgetView: View {
    public var entry: MicroDoseEntry

    public init(entry: MicroDoseEntry) {
        self.entry = entry
    }

    // Medium Widget Layout
    public var body: some View {
        HStack(spacing: 0) {
            // Left: Progress
            VStack(alignment: .leading) {
                Text("Daily Dose", bundle: .lexicalCore)
                    .font(.caption)
                    .fontWeight(.bold)
                    .foregroundStyle(.secondary)

                Spacer()

                Text("\(entry.learnedCount)/\(entry.totalGoal)", bundle: .lexicalCore)
                    .font(.title)
                    .fontWeight(.bold)
                    .foregroundStyle(Color.uiAccentPrimary)

                Text("Words Learned", bundle: .lexicalCore)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.uiAccentPrimary.opacity(0.1))

            // Right: Next word, or the caught-up state. A grade control is
            // rendered only when a real due lemma exists.
            Group {
                if let dueCard = entry.dueCard {
                    dueCardView(dueCard)
                } else {
                    allCaughtUpView
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.uiSurface)
        }
    }

    private func dueCardView(_ dueCard: WidgetDueCard) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("NEXT UP", bundle: .lexicalCore)
                    .font(.caption2)
                    .fontWeight(.bold)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(intent: GradeCardIntent(lemma: dueCard.lemma, grade: 3)) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title2)
                        .foregroundStyle(Color.uiAccentPrimary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Mark \(dueCard.lemma) as recalled", bundle: .lexicalCore))
            }

            Spacer()

            Text(dueCard.lemma)
                .font(.headline)
                .fontWeight(.bold)
                .foregroundStyle(Color.uiTextPrimary)

            Text(dueCard.definition)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
    }

    private var allCaughtUpView: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("ALL CAUGHT UP", bundle: .lexicalCore)
                .font(.caption2)
                .fontWeight(.bold)
                .foregroundStyle(.secondary)

            Spacer()

            Text("No reviews due", bundle: .lexicalCore)
                .font(.headline)
                .fontWeight(.bold)
                .foregroundStyle(Color.uiTextPrimary)

            Link(destination: URL(string: "lexical://review")!) {
                Text("Open Practice", bundle: .lexicalCore)
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(Color.uiAccentPrimary)
            }
        }
    }
}
