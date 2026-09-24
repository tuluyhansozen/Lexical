import SwiftUI
import LexicalCore

/// Widgets are added from the Home Screen; the app can only explain how and
/// show what its widget currently displays.
struct WidgetHelpView: View {
    @State private var snapshot: WidgetSnapshot? = WidgetSnapshotStore.appGroup()?.read()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LayoutTokens.spacing24) {
                VStack(alignment: .leading, spacing: LayoutTokens.spacing8) {
                    Text("Currently showing")
                        .font(.sectionTitle)
                        .foregroundStyle(Color.uiTextPrimary)
                    if let snapshot {
                        Text(
                            snapshot.dueCard.map { String(localized: "Next up: \($0.lemma)") }
                                ?? String(localized: "All caught up — no card due")
                        )
                            .font(.ui(.body, weight: .semibold))
                            .foregroundStyle(Color.uiTextPrimary)
                        Text("\(snapshot.learnedCount)/\(snapshot.dailyGoal) words learned today · \(snapshot.dueCount) due")
                            .font(.captionText)
                            .foregroundStyle(Color.uiTextSecondary)
                        Text("Updated \(snapshot.generatedAt.formatted(date: .abbreviated, time: .shortened))")
                            .font(.captionText)
                            .foregroundStyle(Color.uiTextTertiary)
                    } else {
                        Text("The widget shows your next due card and daily progress once you have reviewed once.")
                            .font(.captionText)
                            .foregroundStyle(Color.uiTextSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(LayoutTokens.spacing20)
                .appCardSurface()

                VStack(alignment: .leading, spacing: LayoutTokens.spacing8) {
                    Text("Add the widget")
                        .font(.sectionTitle)
                        .foregroundStyle(Color.uiTextPrimary)
                    ForEach(Array(Self.steps.enumerated()), id: \.offset) { index, step in
                        Text("\(index + 1). \(step)")
                            .font(.ui(.body, weight: .regular))
                            .foregroundStyle(Color.uiTextSecondary)
                    }
                    Text("Supported size: Medium.")
                        .font(.captionText)
                        .foregroundStyle(Color.uiTextTertiary)
                        .padding(.top, LayoutTokens.spacing8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(LayoutTokens.spacing20)
                .appCardSurface()
            }
            .padding(LayoutTokens.spacing16)
        }
        .background(Color.uiBackground.ignoresSafeArea())
        .navigationTitle("Widgets")
        .accessibilityIdentifier("settings.widgetHelp")
        .onAppear { snapshot = WidgetSnapshotStore.appGroup()?.read() }
    }

    static let steps = [
        String(localized: "Touch and hold an empty area of your Home Screen."),
        String(localized: "Tap the + button in the top corner."),
        String(localized: "Search for Lexical and choose the Micro-Dose widget."),
        String(localized: "Tap Add Widget, then Done.")
    ]
}
