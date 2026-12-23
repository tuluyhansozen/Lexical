import AVFoundation
import SwiftData
import SwiftUI
import LexicalCore

struct WordDetailData: Identifiable, Equatable {
    let lemma: String
    let partOfSpeech: String?
    let definition: String?
    let synonyms: [String]
    let sentences: [String]
    var ipa: String? = nil
    /// False for explanatory entries (a morphological root) that are not cards.
    var allowsAddToDeck = true

    var id: String { lemma }
}

enum WordDetailDataBuilder {
    @MainActor
    static func build(
        for card: ReviewCard,
        modelContext: ModelContext,
        seedLookup: (String) -> SeedLexemeIndex.Snapshot? = SeedLexemeIndex.lookup
    ) -> WordDetailData {
        let normalizedLemma = card.lemma.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let lexeme = fetchLexeme(lemma: normalizedLemma, modelContext: modelContext)
        let defaults = UserDefaults(suiteName: Persistence.appGroupIdentifier) ?? .standard
        let activeUserId = defaults.string(forKey: UserProfile.activeUserDefaultsKey) ?? UserProfile.fallbackLocalUserID
        let discovered = fetchDiscovered(
            lemma: normalizedLemma,
            userId: activeUserId,
            modelContext: modelContext
        )
        let seed = seedLookup(normalizedLemma)

        let definition = firstNonEmpty(
            card.definition,
            lexeme?.basicMeaning,
            discovered?.definition,
            seed?.definition
        )

        var sentenceSet = Set<String>()
        var sentences: [String] = []

        let discoveredSentences = discovered?.exampleSentences ?? []
        let seededSentences = seed?.sentences ?? []
        let candidates = [card.contextSentence, lexeme?.sampleSentence].compactMap { $0 }
            + discoveredSentences
            + seededSentences

        for candidate in candidates {
            guard let normalized = normalizedSentence(candidate), !ReviewCard.isPlaceholderPrompt(normalized) else { continue }
            if sentenceSet.insert(normalized.lowercased()).inserted {
                sentences.append(normalized)
            }
        }

        let synonyms = sanitizeSynonyms((discovered?.synonyms ?? []) + (seed?.synonyms ?? []))

        return WordDetailData(
            lemma: normalizedLemma,
            partOfSpeech: normalizedPartOfSpeech(firstNonEmpty(lexeme?.partOfSpeech, discovered?.partOfSpeech)),
            definition: definition,
            synonyms: synonyms,
            sentences: sentences,
            ipa: firstNonEmpty(lexeme?.ipa, seed?.ipa)
        )
    }

    @MainActor
    static func buildEnsuringSeedData(
        for card: ReviewCard,
        modelContext: ModelContext,
        seedLookup: @escaping (String) -> SeedLexemeIndex.Snapshot? = SeedLexemeIndex.lookup,
        ensureSeedLoaded: @escaping () async -> Void = SeedLexemeIndex.ensureLoaded
    ) async -> WordDetailData {
        let initial = build(
            for: card,
            modelContext: modelContext,
            seedLookup: seedLookup
        )
        guard shouldHydrateFromSeed(initial) else {
            return initial
        }

        await ensureSeedLoaded()
        return build(
            for: card,
            modelContext: modelContext,
            seedLookup: seedLookup
        )
    }

    private static func fetchLexeme(
        lemma: String,
        modelContext: ModelContext
    ) -> LexemeDefinition? {
        let descriptor = FetchDescriptor<LexemeDefinition>(
            predicate: #Predicate { $0.lemma == lemma }
        )
        return try? modelContext.fetch(descriptor).first
    }

    private static func fetchDiscovered(
        lemma: String,
        userId: String,
        modelContext: ModelContext
    ) -> DiscoveredLexeme? {
        let key = DiscoveredLexeme.makeKey(userId: userId, lemma: lemma)
        let descriptor = FetchDescriptor<DiscoveredLexeme>(
            predicate: #Predicate { $0.userLemmaKey == key }
        )
        return try? modelContext.fetch(descriptor).first
    }

    private static func firstNonEmpty(_ values: String?...) -> String? {
        for value in values {
            let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !trimmed.isEmpty {
                return trimmed
            }
        }
        return nil
    }

    private static func normalizedSentence(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty, ContentSafetyService.isSafeText(trimmed) else { return nil }
        return trimmed
    }

    private static func normalizedPartOfSpeech(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty else { return nil }
        return trimmed.lowercased()
    }

    private static func sanitizeSynonyms(_ raw: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        result.reserveCapacity(raw.count)

        for value in raw {
            let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !normalized.isEmpty, ContentSafetyService.isSafeText(normalized) else { continue }
            let key = normalized.lowercased()
            guard seen.insert(key).inserted else { continue }
            result.append(normalized)
        }
        return result
    }

    private static func shouldHydrateFromSeed(_ data: WordDetailData) -> Bool {
        let definitionMissing = (data.definition?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        let synonymsMissing = data.synonyms.isEmpty
        let examplesMissing = data.sentences.isEmpty
        return definitionMissing || synonymsMissing || examplesMissing
    }
}

enum SeedLexemeIndex {
    struct Snapshot {
        let ipa: String?
        let definition: String?
        let synonyms: [String]
        let sentences: [String]
    }

    private struct Entry: Decodable {
        let lemma: String
        let ipa: String?
        let definition: String?
        let synonym: [String]?
        let sentences: [Sentence]?
    }

    private struct Sentence: Decodable {
        let text: String
    }

    private static let cache = SeedLexemeIndexCache()

    static func lookup(lemma: String) -> Snapshot? {
        cache.lookup(lemma: lemma)
    }

    static func prewarm() {
        cache.startLoadingIfNeeded()
    }

    static func ensureLoaded() async {
        await cache.ensureLoaded()
    }

    fileprivate static func loadFromDisk() -> [String: Snapshot] {
        guard let url = seedURL() else { return [:] }
        guard let data = try? Data(contentsOf: url) else { return [:] }
        guard let entries = try? JSONDecoder().decode([Entry].self, from: data) else { return [:] }

        var map: [String: Snapshot] = [:]
        map.reserveCapacity(entries.count)

        for entry in entries {
            let lemma = entry.lemma.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !lemma.isEmpty else { continue }
            let synonyms = ContentSafetyService.sanitizeTerms(entry.synonym ?? [])
            let sentences = ContentSafetyService.sanitizeSentences(
                (entry.sentences ?? []).map(\.text)
            )
            map[lemma] = Snapshot(
                ipa: entry.ipa,
                definition: entry.definition,
                synonyms: synonyms,
                sentences: sentences
            )
        }
        return map
    }

    private static func seedURL() -> URL? {
        #if SWIFT_PACKAGE
        if let url = Bundle.module.url(forResource: "seed_data", withExtension: "json", subdirectory: "Resources/Seeds") {
            return url
        }
        if let url = Bundle.module.url(forResource: "seed_data", withExtension: "json", subdirectory: "Seeds") {
            return url
        }
        if let url = Bundle.module.url(forResource: "seed_data", withExtension: "json") {
            return url
        }
        #endif

        for bundle in candidateBundles() {
            if let url = bundle.url(forResource: "seed_data", withExtension: "json", subdirectory: "Seeds") {
                return url
            }
            if let url = bundle.url(forResource: "seed_data", withExtension: "json", subdirectory: "Resources/Seeds") {
                return url
            }
            if let url = bundle.url(forResource: "seed_data", withExtension: "json") {
                return url
            }
        }

        #if DEBUG
        if let sourceURL = debugSourceSeedURL(),
           FileManager.default.fileExists(atPath: sourceURL.path) {
            return sourceURL
        }
        #endif
        return nil
    }

    private static func candidateBundles() -> [Bundle] {
        var bundles: [Bundle] = [Bundle.main, Bundle(for: SeedLexemeBundleLocator.self)]
        bundles.append(contentsOf: Bundle.allBundles)
        bundles.append(contentsOf: Bundle.allFrameworks)

        var seen = Set<String>()
        var unique: [Bundle] = []
        unique.reserveCapacity(bundles.count)

        for bundle in bundles {
            let key = bundle.bundleURL.path
            if seen.insert(key).inserted {
                unique.append(bundle)
            }
        }
        return unique
    }

    #if DEBUG
    private static func debugSourceSeedURL() -> URL? {
        let fileURL = URL(fileURLWithPath: #filePath)
        let lexicalDir = fileURL
            .deletingLastPathComponent() // Review
            .deletingLastPathComponent() // Features
        return lexicalDir
            .appendingPathComponent("Resources")
            .appendingPathComponent("Seeds")
            .appendingPathComponent("seed_data.json")
    }
    #endif
}

private final class SeedLexemeBundleLocator {}

private final class SeedLexemeIndexCache {
    private enum State {
        case idle
        case loading
        case loaded
    }

    private let lock = NSLock()
    private var state: State = .idle
    private var byLemma: [String: SeedLexemeIndex.Snapshot] = [:]
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func startLoadingIfNeeded() {
        guard transitionToLoadingIfNeeded() else { return }
        loadInBackground()
    }

    func ensureLoaded() async {
        await withCheckedContinuation { continuation in
            var shouldStartLoading = false
            var shouldResumeImmediately = false

            lock.withLock {
                switch state {
                case .loaded:
                    if byLemma.isEmpty {
                        state = .loading
                        waiters.append(continuation)
                        shouldStartLoading = true
                    } else {
                        shouldResumeImmediately = true
                    }
                case .idle:
                    state = .loading
                    waiters.append(continuation)
                    shouldStartLoading = true
                case .loading:
                    waiters.append(continuation)
                }
            }

            if shouldResumeImmediately {
                continuation.resume()
                return
            }

            if shouldStartLoading {
                loadInBackground()
            }
        }
    }

    func lookup(lemma: String) -> SeedLexemeIndex.Snapshot? {
        startLoadingIfNeeded()
        let normalized = lemma.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return lock.withLock { byLemma[normalized] }
    }

    private func transitionToLoadingIfNeeded() -> Bool {
        lock.withLock {
            switch state {
            case .idle:
                state = .loading
                return true
            case .loaded where byLemma.isEmpty:
                state = .loading
                return true
            default:
                return false
            }
        }
    }

    private func loadInBackground() {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let loaded = SeedLexemeIndex.loadFromDisk()
            self?.finishLoading(with: loaded)
        }
    }

    private func finishLoading(with loaded: [String: SeedLexemeIndex.Snapshot]) {
        let continuations = lock.withLock { () -> [CheckedContinuation<Void, Never>] in
            byLemma = loaded
            state = .loaded
            let pending = waiters
            waiters.removeAll(keepingCapacity: false)
            return pending
        }
        continuations.forEach { $0.resume() }
    }
}

private extension NSLock {
    func withLock<T>(_ operation: () -> T) -> T {
        lock()
        defer { unlock() }
        return operation()
    }
}

/// Truthful metadata text: missing data is said to be missing, never guessed.
enum WordDetailPresentation {
    static let partOfSpeechUnavailable = String(localized: "Part of speech unavailable")

    static func partOfSpeechText(_ raw: String?) -> String {
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? partOfSpeechUnavailable : trimmed.lowercased()
    }

    /// One `/phonemic/` form, whatever delimiters the source used (`[x]`, `/x /`, bare).
    static func ipaText(_ raw: String?) -> String? {
        let delimiters = CharacterSet(charactersIn: "/[]").union(.whitespacesAndNewlines)
        guard let core = raw?.trimmingCharacters(in: delimiters), !core.isEmpty else { return nil }
        return "/\(core)/"
    }

    static func canReadExample(_ sentences: [String]) -> Bool {
        sentences.contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }
}

struct WordDetailSheet: View {
    let data: WordDetailData
    var onAddToDeck: (() -> Void)? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @StateObject private var pronunciation = PronunciationService()

    private var visibleSentences: [String] {
        data.sentences
    }

    private var visibleSynonyms: [String] {
        data.synonyms
    }

    private var displayLemma: String {
        let trimmed = data.lemma.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return trimmed }
        return first.uppercased() + trimmed.dropFirst()
    }

    private var normalizedPartOfSpeech: String {
        WordDetailPresentation.partOfSpeechText(data.partOfSpeech)
    }

    private var displayIPA: String? {
        WordDetailPresentation.ipaText(data.ipa)
    }

    private var scrollBottomPadding: CGFloat {
        onAddToDeck == nil ? 22 : WordInfoSheetSpec.footerReservedSpace
    }

    var body: some View {
        ZStack(alignment: .top) {
            sheetBackground
                .ignoresSafeArea()

            VStack(spacing: 0) {
                Capsule()
                    .fill(WordInfoSheetSpec.handleColor)
                    .frame(width: 36, height: 5)
                    .padding(.top, 9)
                    .padding(.bottom, 10)

                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("WORD INFO")
                            .font(.uppercaseLabel)
                            .tracking(Font.uppercaseLabelTracking)
                            .foregroundStyle(Color.uiTextTertiary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.bottom, 2)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("wordinfo.title")

                        wordHeaderCard
                        definitionCard
                        examplesCard

                        if !visibleSynonyms.isEmpty {
                            synonymsCard
                        }
                    }
                    .padding(.horizontal, WordInfoSheetSpec.horizontalPadding)
                    .padding(.top, 6)
                    .padding(.bottom, scrollBottomPadding)
                }
                .scrollIndicators(.hidden)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let onAddToDeck {
                fixedFooter(action: onAddToDeck)
            }
        }
    }

    @ViewBuilder
    private var sheetBackground: some View {
        if reduceTransparency {
            WordInfoSheetSpec.background
        } else {
            LinearGradient(
                colors: [
                    WordInfoSheetSpec.background,
                    Color.uiSurface.opacity(colorScheme == .dark ? 0.08 : 0.34),
                    WordInfoSheetSpec.background
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    private var wordHeaderCard: some View {
        HStack(alignment: .center, spacing: LayoutTokens.spacing8) {
            VStack(alignment: .leading, spacing: 0) {
                Text(displayLemma)
                    .font(.display(.title2, weight: .semibold))
                    .tracking(-0.46)
                    .foregroundStyle(WordInfoSheetSpec.bodyColor)

                HStack(spacing: 6) {
                    Text(normalizedPartOfSpeech)
                        .font(.ui(.footnote, weight: .regular))
                        .foregroundStyle(WordInfoSheetSpec.partOfSpeechColor)
                        .accessibilityIdentifier("wordinfo.partOfSpeech")

                    if let ipa = displayIPA {
                        Text(ipa)
                            .font(.ui(.footnote, weight: .regular))
                            .foregroundStyle(WordInfoSheetSpec.partOfSpeechColor)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .accessibilityHidden(true) // VoiceOver reads IPA as gibberish; the speaker button covers pronunciation.
                    }
                }
                .offset(y: -1)
            }

            Spacer(minLength: 0)

            Button {
                pronunciation.pronounce(word: data.lemma)
            } label: {
                Image(systemName: "speaker.wave.2.fill")
                    .scaledSystemFont(size: 14, weight: .semibold)
                    .foregroundStyle(Color.uiTextSecondary)
                    .frame(width: 32, height: 32)
                    .background(Color.uiSurface)
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .stroke(Color.uiSeparator, lineWidth: 1)
                    )
                    .frame(minWidth: AppButtonTokens.minimumHitTarget, minHeight: AppButtonTokens.minimumHitTarget)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Pronounce word")
            .accessibilityHint("Speaks \(displayLemma) aloud.")
            .accessibilityIdentifier("wordinfo.pronounceButton")
        }
        .padding(.horizontal, LayoutTokens.spacing16)
        .padding(.vertical, LayoutTokens.spacing16)
        .frame(minHeight: 78)
        .modifier(WordInfoCardStyle())
    }

    private var definitionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeading("Definition")

            Text(data.definition?.isEmpty == false ? data.definition! : String(localized: "No definition available"))
                .font(.bodyText)
                .lineSpacing(2)
                .foregroundStyle(WordInfoSheetSpec.bodyColor)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, LayoutTokens.spacing16)
        .padding(.vertical, LayoutTokens.spacing16)
        .frame(minHeight: 75)
        .modifier(WordInfoCardStyle())
    }

    private var examplesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "quote.opening")
                    .scaledSystemFont(size: 14, weight: .bold)
                    .foregroundStyle(WordInfoSheetSpec.headingColor.opacity(0.82))
                sectionHeading("Examples")
                Spacer(minLength: 0)
                Button {
                    if let sentence = visibleSentences.first { pronunciation.read(sentence: sentence) }
                } label: {
                    Label("Read example", systemImage: "play.circle")
                        .font(.ui(.footnote, weight: .medium))
                        .frame(minHeight: AppButtonTokens.minimumHitTarget)
                }
                .buttonStyle(.borderless)
                .tint(Color.uiAccentPrimary)
                .disabled(!WordDetailPresentation.canReadExample(visibleSentences))
                .accessibilityLabel("Read example")
                .accessibilityHint(
                    WordDetailPresentation.canReadExample(visibleSentences)
                        ? String(localized: "Reads the first example sentence aloud.")
                        : String(localized: "No example sentence is available.")
                )
                .accessibilityIdentifier("wordinfo.readExampleButton")
            }

            if visibleSentences.isEmpty {
                Text("No sentence examples available.")
                    .font(.bodyText)
                    .foregroundStyle(WordInfoSheetSpec.bodyColor.opacity(0.85))
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(visibleSentences.enumerated()), id: \.offset) { index, sentence in
                        Text(highlightedSentence(sentence))
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.bottom, index == visibleSentences.count - 1 ? 0 : 8)
                    }
                }
            }
        }
        .padding(.horizontal, LayoutTokens.spacing16)
        .padding(.vertical, LayoutTokens.spacing16)
        .frame(minHeight: 146)
        .modifier(WordInfoCardStyle())
    }

    private var synonymsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "star.fill")
                    .scaledSystemFont(size: 14, weight: .bold)
                    .foregroundStyle(WordInfoSheetSpec.headingColor.opacity(0.82))
                sectionHeading("Synonyms")
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(visibleSynonyms, id: \.self) { synonym in
                        Text(synonym)
                            .font(.captionText)
                            .foregroundStyle(Color.uiAccentDeep)
                            .padding(.horizontal, 12)
                            .frame(height: 28)
                            .background(Color.uiAccentPrimary.opacity(0.12))
                            .clipShape(Capsule())
                    }
                }
            }
        }
        .padding(.horizontal, LayoutTokens.spacing16)
        .padding(.vertical, LayoutTokens.spacing16)
        .frame(minHeight: 86, alignment: .top)
        .modifier(WordInfoCardStyle())
    }

    private func addToDeckFooter(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "bookmark")
                Text("Add to Deck")
            }
        }
        .buttonStyle(.appPrimaryFilled)
        .accessibilityLabel("Add to deck")
        .accessibilityHint("Adds this word to your learning queue.")
        .accessibilityIdentifier("wordinfo.addToDeckButton")
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func fixedFooter(action: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            LinearGradient(
                colors: [
                    Color.clear,
                    WordInfoSheetSpec.footerBackground
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 18)
            .allowsHitTesting(false)

            addToDeckFooter(action: action)
                .padding(.horizontal, WordInfoSheetSpec.horizontalPadding)
                .padding(.top, 8)
                .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity)
        .background(WordInfoSheetSpec.footerBackground.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Color.uiSeparator)
                .frame(height: 1)
        }
    }

    private func sectionHeading(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .textCase(.uppercase)
            .font(.uppercaseLabel)
            .tracking(Font.uppercaseLabelTracking)
            .foregroundStyle(Color.uiTextTertiary)
    }

    private func highlightedSentence(_ sentence: String) -> AttributedString {
        var value = AttributedString(sentence)
        value.foregroundColor = Color.uiTextSecondary
        value.font = .ui(.body, weight: .regular)

        let target = data.lemma.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty else { return value }

        if let range = value.range(of: target, options: .caseInsensitive) {
            value[range].foregroundColor = WordInfoSheetSpec.bodyColor
            value[range].font = .ui(.body, weight: .semibold)
        }

        return value
    }
}

enum WordInfoSheetPresentation {
    static let minimumFraction: CGFloat = 0.60
    static let maximumFraction: CGFloat = 0.94
    private static let comfortPaddingFraction: CGFloat = 0.04
    private static let primaryActionPaddingFraction: CGFloat = 0.10

    static func detents(
        for data: WordDetailData,
        includesPrimaryAction: Bool = false
    ) -> Set<PresentationDetent> {
        [.fraction(initialFraction(for: data, includesPrimaryAction: includesPrimaryAction))]
    }

    static func initialFraction(
        for data: WordDetailData,
        includesPrimaryAction: Bool = false
    ) -> CGFloat {
        let definitionLines = estimatedLineCount(in: data.definition ?? "", charsPerLine: 54, minimum: 1)
        let exampleLines = max(
            1,
            data.sentences.reduce(0) { partial, sentence in
                partial + estimatedLineCount(in: sentence, charsPerLine: 50, minimum: 1)
            }
        )
        let synonymLines = data.synonyms.reduce(0) { partial, synonym in
            partial + estimatedLineCount(in: synonym, charsPerLine: 26, minimum: 1)
        }

        let rawFraction =
            minimumFraction
            + CGFloat(definitionLines) * 0.011
            + CGFloat(min(exampleLines, 18)) * 0.010
            + CGFloat(min(synonymLines, 14)) * 0.008
            + (data.synonyms.isEmpty ? 0 : 0.028)
            + (includesPrimaryAction ? primaryActionPaddingFraction : 0)
            + comfortPaddingFraction

        return max(minimumFraction, min(maximumFraction, rawFraction))
    }

    private static func estimatedLineCount(in text: String, charsPerLine: Int, minimum: Int) -> Int {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return minimum }
        let width = max(charsPerLine, 1)
        let count = (trimmed.count + width - 1) / width
        return max(minimum, count)
    }
}

private enum WordInfoSheetSpec {
    static let horizontalPadding: CGFloat = 16
    static let footerReservedSpace: CGFloat = 108
    static let cardCornerRadius: CGFloat = LayoutTokens.sheetRadius
    static let cardBorderWidth: CGFloat = 0.68

    static let background = Color.uiSurface
    static let footerBackground = Color.uiSurfaceElevated
    static let handleColor = Color.uiSeparatorHard
    static let headingColor = Color.uiTextPrimary
    static let bodyColor = Color.uiTextPrimary
    static let partOfSpeechColor = Color.uiAccentPrimary
    static let cardFill = Color.uiSurfaceElevated.opacity(0.92)
    static let cardBorder = Color.nodeContentDark.opacity(0.5)
    static let cardShadow = Color.black.opacity(LayoutTokens.cardShadow.colorOpacity)
}

private struct WordInfoCardStyle: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: WordInfoSheetSpec.cardCornerRadius, style: .continuous)
                        .fill(WordInfoSheetSpec.cardFill)

                    if !reduceTransparency {
                        RoundedRectangle(cornerRadius: WordInfoSheetSpec.cardCornerRadius, style: .continuous)
                            .fill(.ultraThinMaterial)
                            .opacity(0.16)
                    }
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: WordInfoSheetSpec.cardCornerRadius, style: .continuous)
                    .stroke(WordInfoSheetSpec.cardBorder, lineWidth: WordInfoSheetSpec.cardBorderWidth)
            )
            .clipShape(RoundedRectangle(cornerRadius: WordInfoSheetSpec.cardCornerRadius, style: .continuous))
            .shadow(
                color: WordInfoSheetSpec.cardShadow,
                radius: LayoutTokens.cardShadow.radius,
                x: LayoutTokens.cardShadow.x,
                y: LayoutTokens.cardShadow.y
            )
    }
}

#Preview("WordDetailSheet - Canvas") {
    WordDetailSheet(
        data: WordDetailData(
            lemma: "serendipity",
            partOfSpeech: "noun",
            definition: "The occurrence of events by chance in a happy way.",
            synonyms: ["fortune", "luck", "chance", "fluke"],
            sentences: [
                "The discovery of penicillin was a stroke of serendipity.",
                "Finding that cafe was pure serendipity.",
                "Life is full of happy serendipity."
            ]
        ),
        onAddToDeck: {}
    )
}
