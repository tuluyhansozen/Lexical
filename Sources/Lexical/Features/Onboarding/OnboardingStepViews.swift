import SwiftUI
import UserNotifications
import LexicalCore
#if canImport(StoreKit)
import StoreKit
#endif

struct OnboardingWelcomeStepView: View {
    @Binding var userName: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isNameFieldFocused: Bool

    private var hasName: Bool {
        !userName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        OnboardingStepContainer {
            VStack(spacing: 0) {
                VStack(alignment: .center, spacing: 0) {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color(hex: OnboardingFlowModel.accentHex))
                        .frame(width: 72, height: 72)
                        .overlay {
                            Image(systemName: "book.closed")
                                .scaledSystemFont(size: 34, weight: .regular)
                                .foregroundStyle(.white)
                        }
                        .padding(.bottom, 40)

                    Text("Master fluency with\nretrieval-first learning.")
                        .scaledSystemFont(size: 28, weight: .regular, design: .serif, relativeTo: .title)
                        .foregroundStyle(Color(hex: "0A0A0A"))
                        .multilineTextAlignment(.center)
                        .lineSpacing(2)
                        .accessibilityIdentifier("onboarding.welcomeHeadline")

                    Text("Join the daily loop that combines Reading, Review, and Contextual Analysis.")
                        .scaledSystemFont(size: 15, weight: .regular)
                        .foregroundStyle(Color(hex: "525252"))
                        .multilineTextAlignment(.center)
                        .lineSpacing(5)
                        .padding(.top, 12)
                }

                AdaptiveHStack(spacing: 8) {
                    OnboardingFeaturePill(icon: "book", label: "Read")
                    OnboardingFeaturePill(icon: "brain", label: "Review")
                    OnboardingFeaturePill(icon: "chart.bar", label: "Analyze")
                }
                .padding(.top, 28)

                VStack(alignment: .leading, spacing: 0) {
                    Text("What should we call you?")
                        .scaledSystemFont(size: hasName || isNameFieldFocused ? 10 : 15, weight: .medium)
                        .foregroundStyle(hasName || isNameFieldFocused ? Color(hex: OnboardingFlowModel.accentHex) : Color(hex: "8E8E93"))
                        .offset(y: hasName || isNameFieldFocused ? 14 : 31)
                        .padding(.leading, 16)
                        .animation(MotionTokens.animation(0.16, reduceMotion: reduceMotion), value: hasName)
                        .animation(MotionTokens.animation(0.16, reduceMotion: reduceMotion), value: isNameFieldFocused)

                    TextField("", text: $userName)
                        .accessibilityLabel("Your name")
                        .focused($isNameFieldFocused)
                        .lexicalWordsAutocapitalization()
                        .padding(.horizontal, 16)
                        .padding(.top, 22)
                        .padding(.bottom, 10)
                        .scaledSystemFont(size: 16, weight: .regular)
                        .foregroundStyle(Color(hex: "0A0A0A"))
                        .background(Color.white.opacity(0.64))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(
                                    isNameFieldFocused ? Color(hex: OnboardingFlowModel.accentHex) : Color.white.opacity(0.52),
                                    lineWidth: 1
                                )
                        )
                        .shadow(color: Color.black.opacity(0.08), radius: 3, x: 0, y: 1)
                        .accessibilityIdentifier("onboarding.nameField")
                }
                .padding(.top, 36)

                Text("Plan: Standard (1 article/week). Upgrade later for unlimited access.")
                    .scaledSystemFont(size: 12, weight: .regular)
                    .foregroundStyle(Color(hex: "8E8E93"))
                    .multilineTextAlignment(.center)
                    .padding(.top, 16)
                    .padding(.horizontal, 8)

                Spacer(minLength: 0)
            }
            .padding(.top, 48)
        }
    }
}

struct OnboardingFSRSStepView: View {
    @Binding var hasPlayedCurveDemo: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showFeedback = false

    private func handleGoodTap() {
        guard !hasPlayedCurveDemo else { return }
        withAnimation(MotionTokens.animation(0.25, reduceMotion: reduceMotion)) {
            hasPlayedCurveDemo = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + (reduceMotion ? 0 : 0.3)) {
            withAnimation(MotionTokens.animation(0.25, reduceMotion: reduceMotion)) {
                showFeedback = true
            }
        }
    }

    var body: some View {
        OnboardingStepContainer {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Learn at the edge\nof forgetting.")
                        .scaledSystemFont(size: 26, weight: .regular, design: .serif, relativeTo: .title)
                        .foregroundStyle(Color(hex: "0A0A0A"))
                        .lineSpacing(2)
                        .accessibilityIdentifier("onboarding.fsrsHeadline")

                    Text("We schedule reviews exactly when your memory starts to decay.")
                        .scaledSystemFont(size: 15, weight: .regular)
                        .foregroundStyle(Color(hex: "525252"))
                        .lineSpacing(5)
                        .padding(.top, 8)
                }

                VStack(spacing: 0) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(hasPlayedCurveDemo ? Color(hex: OnboardingFlowModel.accentHex).opacity(0.10) : Color.white.opacity(0.64))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(hasPlayedCurveDemo ? Color(hex: OnboardingFlowModel.accentHex).opacity(0.30) : Color.white.opacity(0.50), lineWidth: 1)
                            )
                            .shadow(color: Color.black.opacity(0.10), radius: 3, x: 0, y: 1)

                        VStack(spacing: 12) {
                            Text(hasPlayedCurveDemo ? "Answer" as LocalizedStringKey : "Complete the Sentence")
                                .scaledSystemFont(size: 11, weight: .medium)
                                .foregroundStyle(Color(hex: "525252"))
                                .textCase(.uppercase)

                            if hasPlayedCurveDemo {
                                Text("Irrigation")
                                    .scaledSystemFont(size: 30, weight: .regular, design: .serif, relativeTo: .title)
                                    .foregroundStyle(Color(hex: "0A0A0A"))

                                Divider().overlay(Color(hex: "BCBCBC"))

                                Text("Engineers are improving lighting systems and closed-loop irrigation to lower energy and water costs.")
                                    .scaledSystemFont(size: 15, weight: .regular)
                                    .foregroundStyle(Color(hex: "0A0A0A"))
                                    .lineSpacing(4)
                                    .multilineTextAlignment(.center)
                            } else {
                                Text("Engineers are improving lighting systems and closed-loop [_____ ] to lower energy and water costs.")
                                    .scaledSystemFont(size: 18, weight: .regular)
                                    .foregroundStyle(Color(hex: "0A0A0A"))
                                    .lineSpacing(5)
                                    .multilineTextAlignment(.center)
                            }
                        }
                        .padding(24)
                    }
                    .frame(minHeight: 230)

                    if !hasPlayedCurveDemo {
                        Text("Tap 'Good' to see how the algorithm reacts.")
                            .scaledSystemFont(size: 13, weight: .regular)
                            .foregroundStyle(Color(hex: "8E8E93"))
                            .padding(.top, 12)

                        AdaptiveHStack(spacing: 10) {
                            OnboardingGradeButton(title: "Again", colorHex: "FF2929", enabled: false)
                            OnboardingGradeButton(title: "Hard", colorHex: "EF8700", enabled: false)
                            OnboardingGradeButton(
                                title: "Good",
                                colorHex: "2987CF",
                                enabled: true,
                                accessibilityID: "onboarding.fsrsGoodButton",
                                action: handleGoodTap
                            )
                            OnboardingGradeButton(title: "Easy", colorHex: "387633", enabled: false)
                        }
                        .padding(.top, 10)
                    }

                    if showFeedback {
                        HStack(spacing: 12) {
                            Circle()
                                .fill(Color(hex: OnboardingFlowModel.accentHex))
                                .frame(width: 40, height: 40)
                                .overlay {
                                    Text("4d")
                                        .scaledSystemFont(size: 16, weight: .semibold)
                                        .foregroundStyle(.white)
                                }

                            VStack(alignment: .leading, spacing: 2) {
                                Text("Interval set to 4 days")
                                    .scaledSystemFont(size: 14, weight: .medium)
                                    .foregroundStyle(Color(hex: OnboardingFlowModel.accentHex))
                                Text("You'll review this word again on the optimal day.")
                                    .scaledSystemFont(size: 12, weight: .regular)
                                    .foregroundStyle(Color(hex: "525252"))
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(16)
                        .background(Color(hex: OnboardingFlowModel.accentHex).opacity(0.10))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .padding(.top, 20)
                    }
                }
                .padding(.top, 24)

                Spacer(minLength: 0)
            }
            .padding(.top, 32)
        }
    }
}

struct OnboardingRankCalibrationStepView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let calibrationQuestionCount: Int
    let calibrationQuestions: [OnboardingCalibrationQuestion]
    let calibrationAnswers: [String: OnboardingCalibrationAnswer]
    @Binding var calibrationQuestionIndex: Int
    let calibrationResultPreview: LexicalCalibrationResult?
    let onSelectAnswer: (OnboardingCalibrationAnswer, OnboardingCalibrationQuestion) -> Void

    private var currentQuestion: OnboardingCalibrationQuestion? {
        guard !calibrationQuestions.isEmpty else { return nil }
        let index = min(max(calibrationQuestionIndex, 0), calibrationQuestions.count - 1)
        return calibrationQuestions[index]
    }

    private var isComplete: Bool {
        calibrationAnswers.count == calibrationQuestions.count && !calibrationQuestions.isEmpty
    }

    private func indicatorColor(for index: Int) -> Color {
        guard index < calibrationQuestions.count else {
            return Color(hex: "BCBCBC")
        }

        let question = calibrationQuestions[index]
        guard let answer = calibrationAnswers[question.id] else {
            return index == calibrationQuestionIndex
            ? Color(hex: OnboardingFlowModel.accentHex).opacity(0.40)
            : Color(hex: "BCBCBC")
        }

        switch answer {
        case .know:
            return Color(hex: OnboardingFlowModel.accentHex)
        case .unsure:
            return Color(hex: "EF8700")
        case .dontKnow:
            return Color(hex: "D32F2F")
        }
    }

    var body: some View {
        OnboardingStepContainer {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Let's find your baseline.")
                        .scaledSystemFont(size: 26, weight: .regular, design: .serif, relativeTo: .title)
                        .foregroundStyle(Color(hex: "0A0A0A"))
                        .accessibilityIdentifier("onboarding.calibrationHeadline")

                    Text("\(calibrationQuestionCount) quick checks to personalize your content.")
                        .scaledSystemFont(size: 15, weight: .regular)
                        .foregroundStyle(Color(hex: "525252"))
                        .lineSpacing(5)
                        .padding(.top, 8)
                }

                HStack(spacing: 4) {
                    ForEach(0..<calibrationQuestionCount, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 99, style: .continuous)
                            .fill(indicatorColor(for: index))
                            .frame(width: index < calibrationAnswers.count ? 20 : (index == calibrationQuestionIndex ? 20 : 12), height: 4)
                            .animation(MotionTokens.animation(0.20, reduceMotion: reduceMotion), value: calibrationAnswers.count)
                            .animation(MotionTokens.animation(0.20, reduceMotion: reduceMotion), value: calibrationQuestionIndex)
                    }
                }
                .padding(.top, 16)

                if calibrationQuestions.isEmpty {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Preparing rank check...")
                            .scaledSystemFont(size: 14, weight: .medium)
                            .foregroundStyle(Color(hex: "525252"))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 32)
                } else {
                    ZStack {
                        if !isComplete && calibrationQuestionIndex < calibrationQuestions.count - 1 {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color.white.opacity(0.30))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(Color.white.opacity(0.30), lineWidth: 1)
                                )
                                .padding(.horizontal, 12)
                                .offset(y: 8)
                        }

                        if !isComplete && calibrationQuestionIndex < calibrationQuestions.count - 2 {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color.white.opacity(0.20))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(Color.white.opacity(0.20), lineWidth: 1)
                                )
                                .padding(.horizontal, 24)
                                .offset(y: 16)
                        }

                        Group {
                            if isComplete {
                                VStack(spacing: 8) {
                                    Circle()
                                        .fill(Color(hex: OnboardingFlowModel.accentHex))
                                        .frame(width: 56, height: 56)
                                        .overlay {
                                            Image(systemName: "checkmark")
                                                .scaledSystemFont(size: 24, weight: .bold)
                                                .foregroundStyle(.white)
                                        }
                                        .padding(.bottom, 4)

                                    Text("Calibration complete!")
                                        .scaledSystemFont(size: 18, weight: .medium)
                                        .foregroundStyle(Color(hex: "0A0A0A"))

                                    Text(calibrationSummary)
                                        .scaledSystemFont(size: 13, weight: .regular)
                                        .foregroundStyle(Color(hex: "525252"))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(24)
                                .background(Color(hex: OnboardingFlowModel.accentHex).opacity(0.10))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(Color(hex: OnboardingFlowModel.accentHex).opacity(0.20), lineWidth: 1)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            } else if let question = currentQuestion {
                                VStack(spacing: 8) {
                                    Text("Word \(calibrationQuestionIndex + 1) of \(calibrationQuestions.count)")
                                        .scaledSystemFont(size: 12, weight: .medium)
                                        .foregroundStyle(Color(hex: "8E8E93"))
                                        .textCase(.uppercase)

                                    Text(question.lemma.capitalized)
                                        .scaledSystemFont(size: 32, weight: .regular, design: .serif, relativeTo: .title)
                                        .foregroundStyle(Color(hex: "0A0A0A"))
                                        .multilineTextAlignment(.center)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(24)
                                .background(Color.white.opacity(0.64))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(Color.white.opacity(0.52), lineWidth: 1)
                                )
                                .shadow(color: Color.black.opacity(0.10), radius: 3, x: 0, y: 1)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                        }
                    }
                    .frame(minHeight: 238)
                    .padding(.top, 20)

                    if !isComplete, let question = currentQuestion {
                        AdaptiveHStack(spacing: 10) {
                            OnboardingCalibrationRateButton(
                                title: "I know this",
                                answer: .know,
                                colorHex: OnboardingFlowModel.accentHex,
                                onTap: { onSelectAnswer(.know, question) }
                            )

                            OnboardingCalibrationRateButton(
                                title: "Not sure",
                                answer: .unsure,
                                colorHex: "EF8700",
                                onTap: { onSelectAnswer(.unsure, question) }
                            )

                            OnboardingCalibrationRateButton(
                                title: "New to me",
                                answer: .dontKnow,
                                colorHex: "D32F2F",
                                onTap: { onSelectAnswer(.dontKnow, question) }
                            )
                        }
                        .padding(.top, 16)
                    }
                }

                if let result = calibrationResultPreview, isComplete {
                    Text("Estimated rank: \(result.estimatedRank) · Confidence: \(formattedCalibrationConfidence(result.confidence))")
                        .scaledSystemFont(size: 13, weight: .medium)
                        .foregroundStyle(Color(hex: "525252"))
                        .padding(.top, 12)
                }

                Spacer(minLength: 0)
            }
            .padding(.top, 32)
        }
    }

    private var calibrationSummary: String {
        let knowCount = calibrationAnswers.values.filter { $0 == .know }.count
        let unsureCount = calibrationAnswers.values.filter { $0 == .unsure }.count
        let newCount = calibrationAnswers.values.filter { $0 == .dontKnow }.count
        return String(localized: "Known: \(knowCount) · Unsure: \(unsureCount) · New: \(newCount)")
    }

    private func formattedCalibrationConfidence(_ confidence: Double) -> String {
        let percent = Int((max(0, min(1, confidence)) * 100.0).rounded())
        return "\(percent)%"
    }
}

struct OnboardingInterestsStepView: View {
    @Binding var selectedInterests: Set<String>
    /// Grows with Dynamic Type so large chip labels get a full row instead of
    /// breaking mid-word.
    @ScaledMetric(relativeTo: .body) private var chipMinimumWidth: CGFloat = 124

    private var catalogTopics: [String] {
        var seen = Set<String>()
        var topics: [String] = []
        for group in InterestCatalog.groups {
            for option in group.options {
                if seen.insert(option.title).inserted {
                    topics.append(option.title)
                }
            }
        }
        return topics
    }

    private func toggleTopic(_ topic: String) {
        if selectedInterests.contains(topic) {
            selectedInterests.remove(topic)
        } else {
            selectedInterests.insert(topic)
        }
    }

    private func sanitizeSelection() {
        selectedInterests = OnboardingFlowModel.sanitizeInterests(selectedInterests)
    }

    var body: some View {
        OnboardingStepContainer {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("What fuels your curiosity?")
                        .scaledSystemFont(size: 26, weight: .regular, design: .serif, relativeTo: .title)
                        .foregroundStyle(Color(hex: "0A0A0A"))
                        .accessibilityIdentifier("onboarding.interestsHeadline")

                    Text("Select at least 2 topics from our catalog to tailor your weekly articles.")
                        .scaledSystemFont(size: 15, weight: .regular)
                        .foregroundStyle(Color(hex: "525252"))
                        .lineSpacing(5)
                        .padding(.top, 8)
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: chipMinimumWidth), spacing: 10)], spacing: 10) {
                    ForEach(catalogTopics, id: \.self) { topic in
                        let isSelected = selectedInterests.contains(topic)
                        OnboardingInterestChip(
                            title: topic,
                            selected: isSelected,
                            isPopular: ["Technology", "Science"].contains(topic)
                        ) {
                            toggleTopic(topic)
                        }
                    }
                }
                .padding(.top, 28)

                Spacer(minLength: 0)
            }
            .padding(.top, 32)
        }
        .onAppear {
            sanitizeSelection()
        }
    }
}

struct OnboardingArticleStyleStepView: View {
    @Binding var articleStylePreferenceRaw: String

    private var selectedArticleStyle: ArticleStylePreference {
        ArticleStylePreference(rawValue: articleStylePreferenceRaw) ?? .balanced
    }

    private let styleIconMap: [ArticleStylePreference: String] = [
        .balanced: "scale.3d",
        .informative: "magnifyingglass",
        .fun: "sparkles",
        .fresh: "lightbulb"
    ]

    var body: some View {
        OnboardingStepContainer {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Choose your narrative style.")
                        .accessibilityIdentifier("onboarding.articleStyleHeadline")
                        .scaledSystemFont(size: 26, weight: .regular, design: .serif, relativeTo: .title)
                        .foregroundStyle(Color(hex: "0A0A0A"))

                    Text("We'll rotate angles, but this sets your default flavor.")
                        .scaledSystemFont(size: 15, weight: .regular)
                        .foregroundStyle(Color(hex: "525252"))
                        .lineSpacing(5)
                        .padding(.top, 8)
                }

                VStack(spacing: 10) {
                    ForEach(ArticleStylePreference.allCases, id: \.rawValue) { style in
                        let isSelected = selectedArticleStyle == style
                        OnboardingSelectableCard(
                            title: style.title,
                            description: styleSubtitle(style),
                            selected: isSelected,
                            iconName: styleIconMap[style]
                        ) {
                            articleStylePreferenceRaw = style.rawValue
                        }
                        .accessibilityIdentifier("onboarding.articleStyle.\(style.rawValue)")
                    }
                }
                .padding(.top, 28)

                Spacer(minLength: 0)
            }
            .padding(.top, 32)
        }
    }

    private func styleSubtitle(_ style: ArticleStylePreference) -> String {
        switch style {
        case .balanced:
            return String(localized: "Insight + Clarity")
        case .informative:
            return String(localized: "Evidence + Structure")
        case .fun:
            return String(localized: "Storytelling + Examples")
        case .fresh:
            return String(localized: "Contrarian + New Perspectives")
        }
    }
}

struct OnboardingReadingPrimerStepView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tappedWord = false
    @State private var showWordSheet = false

    private func handleWordTap() {
        guard !tappedWord else { return }
        tappedWord = true
        DispatchQueue.main.asyncAfter(deadline: .now() + (reduceMotion ? 0 : 0.3)) {
            withAnimation(MotionTokens.spring(reduceMotion: reduceMotion)) {
                showWordSheet = true
            }
        }
    }

    var body: some View {
        OnboardingStepContainer {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Turn reading into recall.")
                        .scaledSystemFont(size: 26, weight: .regular, design: .serif, relativeTo: .title)
                        .foregroundStyle(Color(hex: "0A0A0A"))

                    // Matches Reader: any word opens a detail sheet with its
                    // definition and an Add to deck action.
                    Text("Tap any word in an article to see its definition and add it to your deck.")
                        .scaledSystemFont(size: 15, weight: .regular)
                        .foregroundStyle(Color(hex: "525252"))
                        .lineSpacing(5)
                        .padding(.top, 8)
                }

                articleCard
                    .padding(.top, 28)

                if !tappedWord {
                    Text("↑ Tap the highlighted word above")
                        .scaledSystemFont(size: 13, weight: .regular)
                        .foregroundStyle(Color(hex: OnboardingFlowModel.accentHex))
                        .padding(.top, 16)
                }

                if showWordSheet {
                    wordInfoSheet
                        .padding(.top, 16)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                Spacer(minLength: 0)
            }
            .padding(.top, 32)
        }
    }

    private var articleCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Music")
                    .scaledSystemFont(size: 12, weight: .medium)
                    .foregroundStyle(Color(hex: "4A5565"))
                    .textCase(.uppercase)
                Spacer()
                Text("5 min read")
                    .scaledSystemFont(size: 12, weight: .regular)
                    .foregroundStyle(Color(hex: "4A5565"))
            }

            Text("The Physics of Sound")
                .scaledSystemFont(size: 18, weight: .medium)
                .foregroundStyle(Color(hex: "0A0A0A"))
                .padding(.top, 8)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 0) {
                    Text("A ")
                    Button("sonorous") { handleWordTap() }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 2)
                        .background(tappedWord ? Color(hex: "B6FF94") : Color(hex: "FFB362"))
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    Text(" voice can captivate a room instantly.")
                }

                Text("But what gives sound its depth and resonance? It begins with vibrations.")

                HStack(spacing: 0) {
                    Text("Voice can ")
                    Text("captivate")
                        .padding(.horizontal, 2)
                        .background(Color(hex: "79B1FF"))
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    Text(" a room instantly.")
                }
            }
            .scaledSystemFont(size: 15, weight: .regular)
            .foregroundStyle(Color(hex: "364153"))
            .lineSpacing(6)
            .padding(.top, 12)
        }
        .padding(16)
        .background(Color.white.opacity(0.80))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: Color.black.opacity(0.06), radius: 4, x: 0, y: 1)
    }

    private var wordInfoSheet: some View {
        VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 99)
                .fill(Color(hex: "D8DEDC"))
                .frame(width: 36, height: 5)
                .padding(.top, 9)

            Text("Word Info")
                .scaledSystemFont(size: 10, weight: .medium)
                .foregroundStyle(Color(hex: "0A0A0A"))
                .textCase(.uppercase)
                .padding(.top, 10)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Sonorous")
                                .scaledSystemFont(size: 20, weight: .regular)
                                .foregroundStyle(Color(hex: "131615"))
                            Text("adjective")
                                .scaledSystemFont(size: 10, weight: .regular)
                                .italic()
                                .foregroundStyle(Color(hex: "4E7366"))
                        }
                        Spacer()
                        Circle()
                            .fill(Color(hex: "233F18").opacity(0.50))
                            .frame(width: 40, height: 40)
                            .overlay {
                                Image(systemName: "speaker.wave.2.fill")
                                    .foregroundStyle(.white)
                            }
                    }
                    .padding(16)
                    .onboardingGlassCard()

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Definition")
                            .scaledSystemFont(size: 12, weight: .medium)
                            .foregroundStyle(Color(hex: "0A0A0A").opacity(0.8))
                            .textCase(.uppercase)
                        Text("Having a deep, full, rich sound; imposingly grand.")
                            .scaledSystemFont(size: 12, weight: .regular)
                            .foregroundStyle(Color(hex: "131615"))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .onboardingGlassCard()

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Example")
                            .scaledSystemFont(size: 12, weight: .medium)
                            .foregroundStyle(Color(hex: "0A0A0A").opacity(0.8))
                            .textCase(.uppercase)
                        Text("The actor's sonorous voice carried to the back of the theater.")
                            .scaledSystemFont(size: 12, weight: .regular)
                            .foregroundStyle(Color(hex: "131615"))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .onboardingGlassCard()

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Synonyms")
                            .scaledSystemFont(size: 12, weight: .medium)
                            .foregroundStyle(Color(hex: "0A0A0A").opacity(0.8))
                            .textCase(.uppercase)

                        HStack(spacing: 8) {
                            OnboardingWordTag(title: "resonant")
                            OnboardingWordTag(title: "rich-toned")
                            OnboardingWordTag(title: "full-bodied")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .onboardingGlassCard()

                    HStack(spacing: 8) {
                        Image(systemName: "plus")
                            .foregroundStyle(.white)
                        Text("Add to Deck")
                            .scaledSystemFont(size: 14, weight: .medium)
                            .foregroundStyle(.white)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 44)
                    .background(Color(hex: OnboardingFlowModel.accentHex))
                    .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
                }
                .padding(16)
            }
            .frame(maxHeight: 300)
        }
        .background(Color(hex: "F5F5F7"))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: Color.black.opacity(0.08), radius: 10, x: 0, y: -4)
    }
}
