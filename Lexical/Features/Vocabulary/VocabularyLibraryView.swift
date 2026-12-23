import SwiftUI
import SwiftData
import LexicalCore

/// Searchable library of the learner's words with details, review now,
/// remove (confirm + undo), and restore for ignored words.
struct VocabularyLibraryView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppRouter.self) private var router
    @State private var model = VocabularyLibraryViewModel()
    @State private var detail: WordDetailData?
    @State private var pendingRemoval: VocabularyLibraryEntry?
    @State private var removalUndo: VocabularyRemovalUndo?
    @State private var undoToastTask: Task<Void, Never>?

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.uiBackground.ignoresSafeArea()

            VStack(spacing: LayoutTokens.spacing16) {
                Picker("Filter", selection: $model.segment) {
                    ForEach(VocabularyLibrarySegment.allCases) { segment in
                        Text(segment.title).tag(segment)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("library.segment")
                .padding(.horizontal, LayoutTokens.spacing16)

                if model.visibleEntries.isEmpty {
                    ContentUnavailableView {
                        Label("No \(model.segment.title.lowercased()) words", systemImage: "text.book.closed")
                    } description: {
                        Text(model.searchText.isEmpty
                             ? "Words appear here as you read and review."
                             : "Nothing matches “\(model.searchText)”." as LocalizedStringKey)
                    }
                    .accessibilityIdentifier("library.empty")
                } else {
                    List(model.visibleEntries) { entry in
                        row(for: entry)
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .accessibilityIdentifier("library.list")
                }
            }

            if let removalUndo {
                undoToast(for: removalUndo)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .navigationTitle("Acquired Words")
        .searchable(text: $model.searchText, prompt: "Search words")
        .onAppear { model.load(modelContext: modelContext) }
        .sheet(item: $detail) { data in
            WordDetailSheet(data: data)
                .presentationDetents(WordInfoSheetPresentation.detents(for: data))
                .presentationContentInteraction(.scrolls)
        }
        .alert(
            "Remove \(pendingRemoval?.lemma ?? "")?",
            isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } })
        ) {
            Button("Remove", role: .destructive) {
                guard let entry = pendingRemoval else { return }
                pendingRemoval = nil
                showUndo(model.remove(lemma: entry.lemma, modelContext: modelContext))
            }
            Button("Cancel", role: .cancel) { pendingRemoval = nil }
        } message: {
            Text("It stops appearing in reviews. You can undo right after, or restore it later from Ignored.")
        }
    }

    private func row(for entry: VocabularyLibraryEntry) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: LayoutTokens.spacing8) {
                Text(entry.lemma)
                    .font(.ui(.body, weight: .semibold))
                    .foregroundStyle(Color.uiTextPrimary)
                Spacer(minLength: 0)
                Text(entry.status.title)
                    .font(.captionText)
                    .foregroundStyle(Color.uiTextSecondary)
            }
            if let definition = entry.definition, !definition.isEmpty {
                Text(definition)
                    .font(.captionText)
                    .foregroundStyle(Color.uiTextSecondary)
                    .lineLimit(2)
            }
            HStack(spacing: LayoutTokens.spacing8) {
                Button("Details") { openDetail(entry) }
                    .accessibilityIdentifier("library.details.\(entry.lemma)")
                if entry.status == .ignored {
                    Button("Restore") { model.restore(lemma: entry.lemma, modelContext: modelContext) }
                        .accessibilityIdentifier("library.restore.\(entry.lemma)")
                } else {
                    Button("Review now") {
                        router.navigate(to: .promptCard(lemma: entry.lemma, definition: entry.definition))
                    }
                    .accessibilityIdentifier("library.review.\(entry.lemma)")
                    Button("Remove", role: .destructive) { pendingRemoval = entry }
                        .accessibilityIdentifier("library.remove.\(entry.lemma)")
                }
            }
            .buttonStyle(.borderless)
            .tint(Color.uiAccentPrimary)
            .font(.captionText)
            .frame(minHeight: AppButtonTokens.minimumHitTarget)
        }
        .padding(.vertical, LayoutTokens.spacing8)
        .listRowBackground(Color.clear)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("library.entry.\(entry.lemma)")
    }

    private func undoToast(for undo: VocabularyRemovalUndo) -> some View {
        HStack(spacing: LayoutTokens.spacing16) {
            Text("Removed \(undo.lemma)")
                .font(.ui(.body, weight: .medium))
                .foregroundStyle(Color.uiTextPrimary)
            Spacer(minLength: 0)
            Button("Undo") {
                undoToastTask?.cancel()
                removalUndo = nil
                model.undoRemoval(undo, modelContext: modelContext)
            }
            .buttonStyle(.appSecondaryOutline)
            .accessibilityIdentifier("library.undoRemove")
        }
        .padding(LayoutTokens.spacing16)
        .appCardSurface()
        .padding(LayoutTokens.spacing16)
        .accessibilityIdentifier("library.removedToast")
    }

    private func showUndo(_ undo: VocabularyRemovalUndo?) {
        guard let undo else { return }
        withAnimation(.easeInOut(duration: MotionTokens.standard)) { removalUndo = undo }
        undoToastTask?.cancel()
        undoToastTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: MotionTokens.standard)) { removalUndo = nil }
        }
    }

    private func openDetail(_ entry: VocabularyLibraryEntry) {
        let card = ReviewCard(
            lemma: entry.lemma,
            contextSentence: ReviewCard.placeholderPrompt(for: entry.lemma),
            definition: entry.definition,
            stability: 0,
            difficulty: 0.3,
            lastReviewDate: nil,
            createdAt: Date(),
            status: entry.status
        )
        detail = WordDetailDataBuilder.build(for: card, modelContext: modelContext)
    }
}
