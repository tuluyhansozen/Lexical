import SwiftUI
import SwiftData
import LexicalCore

/// Main reading view with vocabulary highlighting and capture
struct ReaderView: View {
    let title: String
    let content: String
    let focusLemmas: [String]

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor

    @State private var tokenHighlights: [TokenHighlight] = []
    @State private var lemmaStates: [String: VocabularyState] = [:]
    @State private var isLoading = true
    @State private var selectedWord: SelectedWord?
    @State private var infoData: WordDetailData?
    @State private var infoCard: ReviewCard?
    @State private var showingReaderOptions = false
    @AppStorage(ReaderTextScale.storageKey) private var readerTextScale: Double = ReaderTextScale.default

    private let tokenizationActor = TokenizationActor()
    private let lexemePromotionService = LexemePromotionService()

    private var normalizedFocusLemmaSet: Set<String> {
        Set(
            focusLemmas
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                .filter { !$0.isEmpty }
        )
    }
    
    struct SelectedWord: Identifiable {
        let id = UUID()
        let sentence: String
    }
    
    var body: some View {
        ZStack {
            // Background
            Color.uiBackground
                .ignoresSafeArea()
            
            if isLoading {
                ProgressView("Analyzing text...")
                    .progressViewStyle(.circular)
                    .foregroundStyle(Color.uiTextSecondary)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        // Article Header
                        Text(title)
                            .font(.display(size: 28, weight: .bold))
                            .tracking(Font.cardTitleTracking)
                            .lineSpacing(8)
                            .foregroundStyle(Color.uiTextPrimary)
                            .padding(.horizontal, 20)
                            .padding(.top, 12)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("reader.title")

                        // Stats Bar
                        HStack(spacing: 8) {
                            StatBadge(
                                icon: "book.fill",
                                value: "\(countWords()) words",
                                color: .uiTextSecondary,
                                includeBorder: differentiateWithoutColor
                            )
                            StatBadge(
                                icon: "star.fill",
                                value: "\(countNewWords()) new",
                                color: .uiAccentPrimary.opacity(0.72),
                                includeBorder: differentiateWithoutColor
                            )
                            StatBadge(
                                icon: "graduationcap.fill",
                                value: "\(countLearningWords()) learning",
                                color: .uiAccentPrimary,
                                includeBorder: differentiateWithoutColor
                            )
                        }
                        .padding(.horizontal, 20)
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("\(countWords()) words, \(countNewWords()) new words, \(countLearningWords()) learning words")

                        Divider()
                            .padding(.horizontal, 20)

                        // Text Content with Highlighting
                        ReaderTextView(
                            text: content,
                            tokenHighlights: tokenHighlights,
                            textScale: readerTextScale
                        ) { word, sentence, range in
                            handleWordTap(word: word, sentence: sentence, range: range)
                        }
                        .frame(minHeight: 400)
                        .accessibilityIdentifier("reader.text")
                    }
                }
            }
        }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            #if os(iOS)
            ToolbarItem(placement: .topBarLeading) {
                Button("Close") {
                    dismiss()
                }
                .accessibilityLabel("Close reader")
                .accessibilityIdentifier("reader.closeButton")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingReaderOptions = true
                } label: {
                    Image(systemName: "textformat.size")
                }
                .accessibilityLabel("Reading options")
                .accessibilityHint("Adjusts the reader text size.")
                .accessibilityIdentifier("reader.optionsButton")
            }
            #else
            ToolbarItem {
                Button("Close") {
                    dismiss()
                }
                .accessibilityLabel("Close reader")
                .accessibilityIdentifier("reader.closeButton")
            }
            ToolbarItem {
                Button {
                    showingReaderOptions = true
                } label: {
                    Image(systemName: "textformat.size")
                }
                .accessibilityLabel("Reading options")
                .accessibilityHint("Adjusts the reader text size.")
                .accessibilityIdentifier("reader.optionsButton")
            }
            #endif
        }
        .sheet(isPresented: $showingReaderOptions) {
            ReaderOptionsSheet(textScale: $readerTextScale)
                .presentationDetents([.height(240)])
                .presentationDragIndicator(.visible)
        }
        .sheet(item: $infoData, onDismiss: {
            infoCard = nil
        }) { detail in
            WordDetailSheet(
                data: detail,
                onAddToDeck: {
                    handleCapture(lemma: detail.lemma, sentence: selectedWord?.sentence ?? "")
                    infoData = nil
                }
            )
            .presentationDetents(
                WordInfoSheetPresentation.detents(for: detail, includesPrimaryAction: true)
            )
            .presentationContentInteraction(.scrolls)
        }
        .task {
            SeedLexemeIndex.prewarm()
            await analyzeText()
        }
    }
    
    // MARK: - Analysis
    
    private func analyzeText() async {
        isLoading = true
        
        // Tokenize in background
        let tokens = await tokenizationActor.tokenize(content)
        
        // Extract unique lemmas
        let lemmas = Set(tokens.map { $0.lemma })
        
        // Resolve states on main thread
        let resolver = LemmaResolver(modelContext: modelContext)
        let rawStates = resolver.resolveStates(for: lemmas)
        let states = applyRankFiltering(to: rawStates)
        lemmaStates = states
        
        // Map tokens to highlights using their ORIGINAL RANGES
        // This fixes the lemma-to-surface mismatch bug!
        let focusSet = normalizedFocusLemmaSet
        tokenHighlights = tokens.compactMap { token in
            if !focusSet.isEmpty, !focusSet.contains(token.lemma) {
                return nil
            }
            guard states[token.lemma] != nil else { return nil }
            return TokenHighlight(range: token.range)
        }
        
        isLoading = false
    }
    
    // MARK: - Word Tap Handling
    
    private func handleWordTap(word: String, sentence: String, range: Range<String.Index>) {
        Task { @MainActor in
            let tokens = await tokenizationActor.tokenize(word)
            let lemma = tokens.first?.lemma ?? word.lowercased()

            selectedWord = SelectedWord(
                sentence: sentence
            )

            guard isHighlightedTap(lemma: lemma, range: range) else {
                return
            }

            let detailCard = makeReviewCardForDetail(lemma: lemma, originalWord: word, sentence: sentence)
            let normalizedLemma = detailCard.lemma.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            infoCard = detailCard
            infoData = WordDetailDataBuilder.build(
                for: detailCard,
                modelContext: modelContext
            )

            Task { @MainActor in
                let hydrated = await WordDetailDataBuilder.buildEnsuringSeedData(
                    for: detailCard,
                    modelContext: modelContext
                )
                guard infoData?.lemma == normalizedLemma else { return }
                infoData = hydrated
            }
        }
    }
    
    private func handleCapture(lemma: String, sentence: String) {
        let normalizedLemma = lemma.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalizedLemma.isEmpty else { return }

        let activeProfile = UserProfile.resolveActiveProfile(modelContext: modelContext)
        let fallbackDefinition = fetchDefinition(
            for: normalizedLemma,
            userId: activeProfile.userId
        )

        do {
            let lexeme = try lexemePromotionService.upsertCanonicalLexeme(
                lemma: normalizedLemma,
                userId: activeProfile.userId,
                fallbackDefinition: fallbackDefinition,
                fallbackSentence: sentence,
                modelContext: modelContext
            )
            if lexeme.sampleSentence?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true {
                lexeme.sampleSentence = sentence
            }
        } catch {
            print("ReaderView: failed canonical lexeme upsert for '\(normalizedLemma)': \(error)")
        }
        let stateKey = UserWordState.makeKey(userId: activeProfile.userId, lemma: normalizedLemma)
        let stateDescriptor = FetchDescriptor<UserWordState>(
            predicate: #Predicate { $0.userLemmaKey == stateKey }
        )
        let userState = (try? modelContext.fetch(stateDescriptor).first) ?? {
            let newState = UserWordState(userId: activeProfile.userId, lemma: normalizedLemma, status: .learning)
            modelContext.insert(newState)
            return newState
        }()

        userState.status = .learning
        if userState.nextReviewDate == nil || userState.nextReviewDate ?? .distantFuture > Date() {
            userState.nextReviewDate = Date()
        }
        userState.touch()

        do {
            try modelContext.save()
        } catch {
            print("ReaderView: failed to save captured word: \(error)")
        }

        lemmaStates[normalizedLemma] = .learning
    }

    private func isHighlightedTap(
        lemma: String,
        range: Range<String.Index>
    ) -> Bool {
        let normalizedLemma = lemma.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let state = lemmaStates[normalizedLemma], state != .known else {
            return false
        }

        guard tokenHighlights.contains(where: { $0.range.overlaps(range) }) else {
            return false
        }

        if !normalizedFocusLemmaSet.isEmpty {
            return normalizedFocusLemmaSet.contains(normalizedLemma)
        }
        return true
    }

    private func makeReviewCardForDetail(
        lemma: String,
        originalWord: String,
        sentence: String
    ) -> ReviewCard {
        let normalizedLemma = lemma.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let activeProfile = UserProfile.resolveActiveProfile(modelContext: modelContext)
        let stateKey = UserWordState.makeKey(userId: activeProfile.userId, lemma: normalizedLemma)
        let stateDescriptor = FetchDescriptor<UserWordState>(
            predicate: #Predicate { $0.userLemmaKey == stateKey }
        )
        let state = try? modelContext.fetch(stateDescriptor).first

        return ReviewCard(
            lemma: normalizedLemma,
            contextSentence: sentence,
            definition: fetchDefinition(for: normalizedLemma, userId: activeProfile.userId),
            stability: state?.stability ?? 0.0,
            difficulty: state?.difficulty ?? 0.3,
            lastReviewDate: state?.lastReviewDate,
            createdAt: state?.createdAt ?? Date(),
            status: state?.status ?? .learning
        )
    }

    private func applyRankFiltering(
        to baseStates: [String: VocabularyState]
    ) -> [String: VocabularyState] {
        guard !baseStates.isEmpty else { return baseStates }
        let profile = UserProfile.resolveActiveProfile(modelContext: modelContext)
        let ignored = Set(profile.ignoredWords.map { $0.lowercased() })
        let range = LexicalCalibrationEngine().proximalRange(for: profile.lexicalRank)

        let candidateLemmas = Array(baseStates.keys)
        let lexemeDescriptor = FetchDescriptor<LexemeDefinition>(
            predicate: #Predicate { lexeme in
                candidateLemmas.contains(lexeme.lemma)
            }
        )
        let lexemes = (try? modelContext.fetch(lexemeDescriptor)) ?? []
        var rankByLemma: [String: Int] = [:]
        rankByLemma.reserveCapacity(lexemes.count)
        for lexeme in lexemes {
            if let rank = lexeme.rank {
                rankByLemma[lexeme.lemma] = rank
            }
        }

        var filtered = baseStates
        for (lemma, state) in baseStates {
            if ignored.contains(lemma) {
                filtered[lemma] = .known
                continue
            }

            guard let rank = rankByLemma[lemma] else {
                filtered[lemma] = state
                continue
            }

            if rank < range.lowerBound {
                filtered[lemma] = .known
            } else if rank > range.upperBound {
                filtered[lemma] = .unknown
            } else {
                filtered[lemma] = state
            }
        }

        return filtered
    }

    private func fetchDefinition(for lemma: String, userId: String) -> String? {
        let descriptor = FetchDescriptor<LexemeDefinition>(
            predicate: #Predicate { $0.lemma == lemma }
        )
        if let definition = (try? modelContext.fetch(descriptor).first)?.basicMeaning,
           !definition.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return definition
        }

        let discovered = try? lexemePromotionService.discoveredLexeme(
            lemma: lemma,
            userId: userId,
            modelContext: modelContext
        )
        return discovered?.definition
    }
    
    // MARK: - Stats
    
    private func countWords() -> Int {
        content.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count
    }
    
    private func countNewWords() -> Int {
        let focusSet = normalizedFocusLemmaSet
        if focusSet.isEmpty {
            return lemmaStates.values.filter { $0 == .new }.count
        }
        return focusSet.filter { lemmaStates[$0] == .new }.count
    }
    
    private func countLearningWords() -> Int {
        let focusSet = normalizedFocusLemmaSet
        if focusSet.isEmpty {
            return lemmaStates.values.filter { $0 == .learning }.count
        }
        return focusSet.filter { lemmaStates[$0] == .learning }.count
    }
}

// MARK: - Supporting Views

struct StatBadge: View {
    let icon: String
    let value: String
    let color: Color
    var includeBorder: Bool = false

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(color)
            Text(value)
                .font(.system(size: 11, weight: .medium))
                .fontWeight(.medium)
                .foregroundStyle(Color.uiTextPrimary.opacity(0.8))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(color.opacity(0.08))
        .overlay {
            if includeBorder {
                Capsule()
                    .stroke(color.opacity(0.45), lineWidth: 1)
            }
        }
        .clipShape(Capsule())
    }
}

// NOTE: ReaderTextView uses UIViewRepresentable (UIKit),
// so word highlighting will NOT render in Xcode Canvas preview.
// Build and run in the Simulator to see colored highlights.
#Preview {
    let config = ModelConfiguration(isStoredInMemoryOnly: true)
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

    let userProfile = UserProfile(userId: UserProfile.fallbackLocalUserID)
    container.mainContext.insert(userProfile)

    // Seed word states for 3 colors
    let wordStates: [(String, UserWordStatus)] = [
        ("serendipity", .known),     // Green
        ("nuanced", .learning),      // Orange
        ("immersion", .new)          // Red
    ]
    for (lemma, status) in wordStates {
        let state = UserWordState(
            userId: UserProfile.fallbackLocalUserID,
            lemma: lemma,
            status: status
        )
        container.mainContext.insert(state)
    }

    return NavigationStack {
        ReaderView(
            title: "The Art of Learning",
            content: """
            Learning a new language is one of the most rewarding experiences a person can undertake. \
            The journey begins with simple vocabulary and gradually expands to encompass complex grammar \
            and nuanced expressions. Many learners find that immersion is the key to rapid progress.
            
            Serendipity often plays a role in language acquisition. Unexpected encounters with native \
            speakers or stumbling upon compelling content can accelerate the learning process dramatically.
            """,
            focusLemmas: ["serendipity", "nuanced", "immersion"]
        )
    }
    .modelContainer(container)
}

// MARK: - Reading Options

/// Persisted reader text scale, applied on top of Dynamic Type.
enum ReaderTextScale {
    static let storageKey = "lexical.reader.text_scale.v1"
    static let `default`: Double = 1.0
    static let range: ClosedRange<Double> = 0.8...1.4
    static let step: Double = 0.1
}

struct ReaderOptionsSheet: View {
    @Binding var textScale: Double
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutTokens.spacing16) {
            Text("Reading Options")
                .font(.sectionTitle)
                .foregroundStyle(Color.uiTextPrimary)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, LayoutTokens.spacing24)

            VStack(alignment: .leading, spacing: LayoutTokens.spacing8) {
                Text("TEXT SIZE")
                    .font(.uppercaseLabel)
                    .tracking(Font.uppercaseLabelTracking)
                    .foregroundStyle(Color.uiTextTertiary)

                HStack(spacing: LayoutTokens.spacing16) {
                    Image(systemName: "textformat.size.smaller")
                        .foregroundStyle(Color.uiTextSecondary)
                        .accessibilityHidden(true)
                    Slider(
                        value: $textScale,
                        in: ReaderTextScale.range,
                        step: ReaderTextScale.step
                    )
                    .tint(Color.uiAccentPrimary)
                    .accessibilityLabel("Reader text size")
                    .accessibilityValue("\(Int((textScale * 100).rounded())) percent")
                    .accessibilityIdentifier("reader.textScaleSlider")
                    Image(systemName: "textformat.size.larger")
                        .foregroundStyle(Color.uiTextSecondary)
                        .accessibilityHidden(true)
                }

                Text("Sample reading text")
                    .font(.system(size: 17 * textScale))
                    .foregroundStyle(Color.readerBodyText)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, LayoutTokens.spacing8)
                    .accessibilityHidden(true)
            }

            Button("Reset to Default") {
                textScale = ReaderTextScale.default
            }
            .buttonStyle(TertiaryTextButtonStyle())
            .disabled(textScale == ReaderTextScale.default)
            .accessibilityIdentifier("reader.textScaleReset")

            Spacer(minLength: 0)
        }
        .padding(.horizontal, LayoutTokens.spacing20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.uiBackground)
    }
}
