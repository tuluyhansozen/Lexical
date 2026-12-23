import SwiftUI
import SwiftData
import LexicalCore

/// Prompt-mode single card flow used by notification deep links.
struct SingleCardPromptView: View {
    let lemma: String
    let presetDefinition: String?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var card: ReviewCard?
    @State private var revealAnswer = false
    @State private var isLoading = true
    @State private var completionText: String?
    @State private var infoData: WordDetailData?
    @State private var infoCard: ReviewCard?
    @State private var promptInput: String = ""
    @State private var answerResult: RecallAnswerResult?
    @State private var acceptedAnswers: [String] = []
    @State private var loadedAt = Date()
    @State private var isConfirmingRemoval = false
    @State private var removalUndo: ReviewRemovalUndoToken?
    @FocusState private var isAnswerFieldFocused: Bool

    private let spec = RecallFigmaSpec()

    var body: some View {
        GeometryReader { geometry in
            let scale = spec.scale(for: min(geometry.size.width, AdaptiveLayout.readableWidth))

            ZStack {
                spec.backgroundColor(for: colorScheme).ignoresSafeArea()

                if let completionText {
                    completionView(message: completionText, scale: scale)
                } else if let removalUndo {
                    removedView(token: removalUndo, scale: scale)
                } else if isLoading {
                    ProgressView("Loading card...")
                } else if let card {
                    ScrollView {
                        VStack(spacing: 0) {
                            RecallHeaderView(
                                spec: spec,
                                colorScheme: colorScheme,
                                scale: scale,
                                title: String(localized: "Prompt Card"),
                                subtitle: String(localized: "Single-card recall check")
                            )
                            .accessibilityIdentifier("prompt.title")
                            .padding(.top, spec.headerTopPadding * scale)
                            .padding(.bottom, spec.headerBottomPadding * scale)
                            .padding(.horizontal, spec.horizontalPadding * scale)

                            RecallProgressTrackView(
                                spec: spec,
                                colorScheme: colorScheme,
                                value: revealAnswer ? 1 : 0,
                                total: 1
                            )
                            .padding(.horizontal, spec.horizontalPadding * scale)
                            .padding(.bottom, spec.contentTopSpacing * scale)

                            Spacer(minLength: 8 * scale)

                            FlashcardView(
                                spec: spec,
                                colorScheme: colorScheme,
                                scale: scale,
                                item: card,
                                onFlip: {
                                    revealAnswer = true
                                },
                                isFlipped: Binding(
                                    get: { revealAnswer },
                                    set: { if $0 { revealAnswer = true } }
                                )
                            )
                            .frame(maxHeight: AdaptiveLayout.recallCardMaxHeight)
                            .padding(.horizontal, spec.horizontalPadding * scale)

                            if !revealAnswer {
                                promptInputRow(scale: scale)
                                    .padding(.horizontal, spec.horizontalPadding * scale)
                                    .padding(.top, 12 * scale)
                            }

                            Spacer(minLength: 16 * scale)

                            answerActions(card: card, scale: scale)
                                .opacity(revealAnswer ? 1 : 0)
                                .disabled(!revealAnswer)
                                .accessibilityHidden(!revealAnswer)
                            Spacer(minLength: 8 * scale)
                        }
                        .adaptiveWidth()
                        .frame(minHeight: geometry.size.height)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                } else {
                    VStack(spacing: 12) {
                        Text("Unable to load card.")
                            .font(.headline)
                        Button("Close") {
                            dismiss()
                        }
                    }
                }
            }
        }
        .task {
            SeedLexemeIndex.prewarm()
            loadOrCreateCard()
        }
        .sheet(item: $infoData, onDismiss: {
            infoCard = nil
        }) { detail in
            WordDetailSheet(data: detail)
                .presentationDetents(WordInfoSheetPresentation.detents(for: detail))
                .presentationContentInteraction(.scrolls)
        }
        .alert("Remove this word?", isPresented: $isConfirmingRemoval) {
            Button("Remove", role: .destructive) {
                if let card { removeFromDeck(card) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("It leaves your deck and stops appearing in reviews. You can undo right after.")
        }
    }

    private func removedView(token: ReviewRemovalUndoToken, scale: CGFloat) -> some View {
        VStack(spacing: 16 * scale) {
            RecallCardSurface(spec: spec, colorScheme: colorScheme, scale: scale) {
                VStack(alignment: .leading, spacing: 12 * scale) {
                    Text("Removed")
                        .scaledSystemFont(size: 30 * scale, weight: .semibold, design: .rounded)
                        .foregroundStyle(spec.titleColor(for: colorScheme))
                    Text("\(token.card.lemma) will not appear in reviews.")
                        .scaledSystemFont(size: 16 * scale, weight: .regular)
                        .foregroundStyle(spec.subtitleColor(for: colorScheme))
                }
            }
            .accessibilityIdentifier("prompt.removedCard")

            Button("Undo") { undoRemoval(token) }
                .buttonStyle(.appSecondaryOutline)
                .accessibilityIdentifier("prompt.undoButton")

            RecallPrimaryActionButton(title: String(localized: "Done")) { dismiss() }
                .accessibilityIdentifier("prompt.doneButton")
        }
        .padding(.horizontal, spec.horizontalPadding * scale)
    }

    private func completionView(message: String, scale: CGFloat) -> some View {
        VStack(spacing: 16 * scale) {
            RecallCardSurface(spec: spec, colorScheme: colorScheme, scale: scale) {
                VStack(alignment: .leading, spacing: 12 * scale) {
                    Text("Saved")
                        .scaledSystemFont(size: 30 * scale, weight: .semibold, design: .rounded)
                        .foregroundStyle(spec.titleColor(for: colorScheme))
                    Text(message)
                        .scaledSystemFont(size: 16 * scale, weight: .regular)
                        .foregroundStyle(spec.subtitleColor(for: colorScheme))
                }
            }

            RecallPrimaryActionButton(
                title: String(localized: "Done")
            ) {
                dismiss()
            }
            .accessibilityIdentifier("prompt.doneButton")
        }
        .padding(.horizontal, spec.horizontalPadding * scale)
    }

    private func answerActions(card: ReviewCard, scale: CGFloat) -> some View {
        VStack(spacing: 24 * scale) {
            // Contextual Actions
            AdaptiveHStack(spacing: 12 * scale) {
                Button {
                    infoCard = card
                    infoData = WordDetailDataBuilder.build(
                        for: card,
                        modelContext: modelContext
                    )
                    let lemma = card.lemma.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

                    Task { @MainActor in
                        let hydrated = await WordDetailDataBuilder.buildEnsuringSeedData(
                            for: card,
                            modelContext: modelContext
                        )
                        guard infoData?.lemma == lemma else { return }
                        infoData = hydrated
                    }
                } label: {
                    Text("Info")
                        .scaledSystemFont(size: 13 * scale, weight: .medium)
                        .foregroundStyle(spec.titleColor(for: colorScheme))
                        .frame(maxWidth: .infinity, minHeight: spec.figmaActionButtonHeight * scale)
                        .background(spec.figmaInfoButtonBackground)
                        .clipShape(RoundedRectangle(cornerRadius: spec.figmaActionButtonRadius * scale, style: .continuous))
                }
                .accessibilityIdentifier("prompt.infoButton")
                .accessibilityLabel("Word info")

                Button {
                    isConfirmingRemoval = true
                } label: {
                    Text("Remove")
                        .scaledSystemFont(size: 13 * scale, weight: .medium)
                        .foregroundStyle(spec.figmaRemoveButtonText)
                        .frame(maxWidth: .infinity, minHeight: spec.figmaActionButtonHeight * scale)
                        .background(spec.figmaRemoveButtonBackground)
                        .clipShape(RoundedRectangle(cornerRadius: spec.figmaActionButtonRadius * scale, style: .continuous))
                }
                .accessibilityIdentifier("prompt.removeButton")
            }
            .buttonStyle(.plain)

            // Grading Toolbar
            AdaptiveHStack(spacing: 16 * scale) {
                RecallGradeActionButton(
                    spec: spec,
                    colorScheme: colorScheme,
                    scale: scale,
                    grade: 1,
                    title: RecallFigmaSpec.gradeTitle(1)
                ) { submit(1) }
                .accessibilityIdentifier("prompt.gradeAgain")

                RecallGradeActionButton(
                    spec: spec,
                    colorScheme: colorScheme,
                    scale: scale,
                    grade: 2,
                    title: RecallFigmaSpec.gradeTitle(2)
                ) { submit(2) }
                .accessibilityIdentifier("prompt.gradeHard")

                RecallGradeActionButton(
                    spec: spec,
                    colorScheme: colorScheme,
                    scale: scale,
                    grade: 3,
                    title: RecallFigmaSpec.gradeTitle(3)
                ) { submit(3) }
                .accessibilityIdentifier("prompt.gradeGood")

                RecallGradeActionButton(
                    spec: spec,
                    colorScheme: colorScheme,
                    scale: scale,
                    grade: 4,
                    title: RecallFigmaSpec.gradeTitle(4)
                ) { submit(4) }
                .accessibilityIdentifier("prompt.gradeEasy")
            }
            .padding(.horizontal, 8 * scale)
        }
        .padding(.horizontal, spec.horizontalPadding * scale)
    }

    private func promptInputRow(scale: CGFloat) -> some View {
        VStack(spacing: 10 * scale) {
            TextField("Type your answer", text: $promptInput)
#if os(iOS)
                .textInputAutocapitalization(.never)
#endif
                .autocorrectionDisabled(true)
                .focused($isAnswerFieldFocused)
                .submitLabel(.done)
                .onSubmit { checkAnswer() }
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(Color.uiSurfaceElevated)
                .clipShape(RoundedRectangle(cornerRadius: LayoutTokens.controlRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: LayoutTokens.controlRadius, style: .continuous)
                        .stroke(Color.uiControlBorder, lineWidth: 1)
                )
                .accessibilityIdentifier("prompt.input")

            if let answerResult {
                Text(Self.feedback(for: answerResult))
                    .scaledSystemFont(size: 14 * scale, weight: .medium)
                    .foregroundStyle(answerResult == .correct ? Color.uiAccentPrimary : spec.subtitleColor(for: colorScheme))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("prompt.answerFeedback")
            }

            AdaptiveHStack(spacing: 10 * scale) {
                Button("Check") { checkAnswer() }
                    .buttonStyle(.appPrimaryFilled)
                    .accessibilityIdentifier("prompt.checkButton")

                // Revealing is a separate choice from checking.
                Button("Reveal answer") {
                    withAnimation(MotionTokens.animation(spec.revealDuration, reduceMotion: reduceMotion)) { revealAnswer = true }
                }
                .buttonStyle(.appSecondaryOutline)
                .accessibilityIdentifier("prompt.revealButton")
            }
        }
    }

    private func checkAnswer() {
        isAnswerFieldFocused = false
        let result = RecallAnswerEvaluator.evaluate(promptInput, accepting: acceptedAnswers)
        answerResult = result
        AccessibilityNotification.Announcement(Self.feedback(for: result)).post()
    }

    static func feedback(for result: RecallAnswerResult) -> String {
        switch result {
        case .empty: return String(localized: "Type an answer first.")
        case .incorrect: return String(localized: "Not quite. Try again or reveal the answer.")
        case .close: return String(localized: "Close — check the spelling.")
        case .correct: return String(localized: "Correct!")
        }
    }

    @MainActor
    private func loadOrCreateCard() {
        isLoading = true
        defer { isLoading = false }

        let normalizedLemma = lemma.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalizedLemma.isEmpty else { return }

        let activeProfile = UserProfile.resolveActiveProfile(modelContext: modelContext)
        let stateKey = UserWordState.makeKey(userId: activeProfile.userId, lemma: normalizedLemma)

        let lexemeDescriptor = FetchDescriptor<LexemeDefinition>(
            predicate: #Predicate { $0.lemma == normalizedLemma }
        )
        var lexeme = try? modelContext.fetch(lexemeDescriptor).first

        if lexeme == nil, let presetDefinition, !presetDefinition.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            // A prompt placeholder is not an example sentence; leave it nil.
            let createdLexeme = LexemeDefinition(
                lemma: normalizedLemma,
                basicMeaning: presetDefinition
            )
            modelContext.insert(createdLexeme)
            lexeme = createdLexeme
        }

        let stateDescriptor = FetchDescriptor<UserWordState>(
            predicate: #Predicate { $0.userLemmaKey == stateKey }
        )

        let state = (try? modelContext.fetch(stateDescriptor).first) ?? {
            let created = UserWordState(
                userId: activeProfile.userId,
                lemma: normalizedLemma,
                status: .learning,
                nextReviewDate: Date()
            )
            modelContext.insert(created)
            created.touch()
            return created
        }()

        do {
            try modelContext.save()
        } catch {
            print("SingleCardPromptView: failed to save card bootstrap: \(error)")
        }

        let loaded = ReviewCard(
            lemma: normalizedLemma,
            contextSentence: lexeme?.sampleSentence ?? ReviewCard.placeholderPrompt(for: normalizedLemma),
            definition: presetDefinition ?? lexeme?.basicMeaning,
            stability: state.stability,
            difficulty: state.difficulty,
            lastReviewDate: state.lastReviewDate,
            createdAt: state.createdAt,
            status: state.status
        )
        card = loaded
        acceptedAnswers = [normalizedLemma] + WordDetailDataBuilder.build(for: loaded, modelContext: modelContext).synonyms
        loadedAt = Date()
    }

    private func submit(_ grade: Int) {
        guard let card else { return }
        let durationMs = Int(Date().timeIntervalSince(loadedAt) * 1000)

        Task { @MainActor in
            do {
                _ = try await ReviewWriteCoordinator.submitExplicitReview(
                    grade: grade,
                    lemma: card.lemma,
                    durationMs: durationMs
                )

                if let refreshed = fetchCardSnapshot(for: card.lemma) {
                    self.card = refreshed
                }
                dismiss()
            } catch {
                print("SingleCardPromptView: failed to submit grade: \(error)")
            }
        }
    }

    @MainActor
    private func removeFromDeck(_ card: ReviewCard) {
        let activeProfile = UserProfile.resolveActiveProfile(modelContext: modelContext)
        let wasIgnored = activeProfile.ignoredWords.contains(card.lemma)
        activeProfile.markIgnored(card.lemma)

        let key = UserWordState.makeKey(userId: activeProfile.userId, lemma: card.lemma)
        let descriptor = FetchDescriptor<UserWordState>(
            predicate: #Predicate { $0.userLemmaKey == key }
        )
        let state = (try? modelContext.fetch(descriptor).first) ?? {
            let created = UserWordState(userId: activeProfile.userId, lemma: card.lemma, status: .ignored)
            modelContext.insert(created)
            return created
        }()
        let token = ReviewRemovalUndoToken(
            card: card,
            queueIndex: 0,
            previousStatus: state.status,
            previousNextReviewDate: state.nextReviewDate,
            wasIgnoredInProfile: wasIgnored
        )

        state.status = .ignored
        state.touch()

        do {
            try modelContext.save()
            removalUndo = token
        } catch {
            print("SingleCardPromptView: failed to ignore card: \(error)")
        }
    }

    @MainActor
    private func undoRemoval(_ token: ReviewRemovalUndoToken) {
        let activeProfile = UserProfile.resolveActiveProfile(modelContext: modelContext)
        if !token.wasIgnoredInProfile {
            activeProfile.ignoredWords.removeAll { $0 == token.card.lemma }
            activeProfile.touch()
        }
        let key = UserWordState.makeKey(userId: activeProfile.userId, lemma: token.card.lemma)
        let descriptor = FetchDescriptor<UserWordState>(predicate: #Predicate { $0.userLemmaKey == key })
        if let state = try? modelContext.fetch(descriptor).first {
            state.status = token.previousStatus
            state.nextReviewDate = token.previousNextReviewDate
            state.touch()
        }
        do {
            try modelContext.save()
        } catch {
            print("SingleCardPromptView: failed to undo removal: \(error)")
        }
        removalUndo = nil
    }

    @MainActor
    private func fetchCardSnapshot(for lemma: String) -> ReviewCard? {
        let normalizedLemma = lemma.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let activeProfile = UserProfile.resolveActiveProfile(modelContext: modelContext)
        let key = UserWordState.makeKey(userId: activeProfile.userId, lemma: normalizedLemma)

        let descriptor = FetchDescriptor<UserWordState>(
            predicate: #Predicate { $0.userLemmaKey == key }
        )
        guard let state = try? modelContext.fetch(descriptor).first else { return nil }

        let lexemeDescriptor = FetchDescriptor<LexemeDefinition>(
            predicate: #Predicate { $0.lemma == normalizedLemma }
        )
        let lexeme = try? modelContext.fetch(lexemeDescriptor).first

        return ReviewCard(
            lemma: normalizedLemma,
            contextSentence: lexeme?.sampleSentence ?? ReviewCard.placeholderPrompt(for: normalizedLemma),
            definition: lexeme?.basicMeaning,
            stability: state.stability,
            difficulty: state.difficulty,
            lastReviewDate: state.lastReviewDate,
            createdAt: state.createdAt,
            status: state.status
        )
    }
}

#Preview {
    let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    let container = try! ModelContainer(
        for: UserProfile.self,
             UserWordState.self,
             ReviewEvent.self,
             UsageLedger.self,
             LexemeDefinition.self,
             InterestProfile.self,
             GeneratedContent.self,
             MorphologicalRoot.self,
             DiscoveredLexeme.self,
        configurations: config
    )

    let profile = InterestProfile()
    container.mainContext.insert(profile)

    let userProfile = UserProfile(userId: UserProfile.fallbackLocalUserID)
    container.mainContext.insert(userProfile)

    // Mock UI Data for Canvas
    let lemma = "ephemeral"
    let lexeme = LexemeDefinition(lemma: lemma)
    lexeme.basicMeaning = "lasting for a very short time"
    lexeme.sampleSentence = "The autumn colors were beautiful but so ephemeral."
    container.mainContext.insert(lexeme)

    let state = UserWordState(userId: userProfile.userId, lemma: lemma)
    state.status = .learning
    state.nextReviewDate = Date().addingTimeInterval(-86400) // Due yesterday
    container.mainContext.insert(state)

    return SingleCardPromptView(
        lemma: lemma,
        presetDefinition: "lasting for a very short time"
    )
    .modelContainer(container)
}
