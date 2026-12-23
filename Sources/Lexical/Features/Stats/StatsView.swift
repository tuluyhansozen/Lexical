import SwiftUI
import Charts
import SwiftData
import LexicalCore

struct StatsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var selectedPeriod: StatsPeriod = .week
    @State private var availablePeriods: [StatsPeriod] = [.week]
    @State private var isPremiumTier = false
    @State private var showingPremiumOffer = false
    @State private var loadState: StatsLoadState = .loading

    // Values shown by the cards; zero until a snapshot is loaded.
    private var snapshot: StatsSnapshot? { loadState.snapshot }
    private var acquiredCount: Int { snapshot?.acquiredCount ?? 0 }
    private var todayAcquired: Int { snapshot?.todayAcquired ?? 0 }
    private var periodAcquired: Int { snapshot?.periodAcquired ?? 0 }
    private var retentionRate: Double { snapshot?.retentionRate ?? 0 }
    private var retentionLabel: String { snapshot?.retentionLabel ?? String(localized: "New") }
    private var currentStreak: Int { snapshot?.streak ?? 0 }
    private var curvePoints: [(Double, Double)] { snapshot?.curvePoints ?? [] }
    private var heatmapPoints: [HeatmapPoint] { snapshot?.heatmap ?? [] }

    private let featureGateService = FeatureGateService()

    var body: some View {
        ZStack {
            Color.uiBackground.ignoresSafeArea()

            VStack(spacing: 0) {
                // MARK: - Title
                VStack(spacing: 0) {
                    Text("Learning Statistics")
                        .scaledSystemFont(size: 24, weight: .semibold, design: .serif)
                        .tracking(-0.24)
                        .foregroundStyle(Color.uiTextPrimary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("stats.title")
                }
                .padding(.top, 16)
                .padding(.bottom, 20)

                ScrollView {
                    VStack(spacing: LayoutTokens.spacing24) {
                        // MARK: - Period Segmented Picker
                        periodSegmentedPicker
                            .padding(.horizontal, LayoutTokens.spacing24)

                        switch loadState {
                        case .loading:
                            ProgressView("Loading statistics…")
                                .frame(maxWidth: .infinity, minHeight: 160)
                                .accessibilityIdentifier("stats.loading")
                        case .failed(let message):
                            errorCard(message: message)
                                .padding(.horizontal, LayoutTokens.spacing24)
                        case .empty, .loaded:
                            if loadState.showsEmptyCTA {
                                emptyStateCard
                                    .padding(.horizontal, LayoutTokens.spacing24)
                            }

                            // MARK: - Stat Cards (stack vertically at accessibility sizes)
                            metricCards
                                .padding(.horizontal, LayoutTokens.spacing24)

                            // MARK: - Retention Curve
                            retentionCurveCard
                                .padding(.horizontal, LayoutTokens.spacing24)

                            // MARK: - Activity Heatmap
                            activityHeatmapCard
                                .padding(.horizontal, LayoutTokens.spacing24)
                        }

                        Color.clear.frame(height: 100)
                    }
                    .padding(.top, 4)
                    .adaptiveWidth()
                }
            }
        }
        .task {
            refreshPeriodAccessState()
            await loadStats()
        }
        .onChange(of: selectedPeriod) {
            Task {
                await loadStats()
            }
        }
        .sheet(isPresented: $showingPremiumOffer, onDismiss: {
            refreshPeriodAccessState()
            Task {
                await loadStats()
            }
        }) {
            PremiumOfferView(
                productIDs: SubscriptionEntitlementService.configuredProductIDs(),
                onEntitlementChanged: {
                    refreshPeriodAccessState()
                    Task {
                        await loadStats()
                    }
                }
            )
        }
    }

    private var metricCards: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 12))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            AcquiredStatCard(
                value: formattedNumber(acquiredCount),
                deltaCountStr: formattedNumber(selectedPeriod == .week ? todayAcquired : periodAcquired),
                deltaLabel: acquiredDeltaLabel
            )
            RetentionStatCard(
                value: "\(Int((retentionRate * 100).rounded()))%",
                label: retentionLabel
            )
            StreakStatCard(
                value: "\(currentStreak)"
            )
        }
    }

    private func errorCard(message: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Statistics unavailable", systemImage: "exclamationmark.triangle")
                .scaledSystemFont(size: 17, weight: .semibold)
                .foregroundStyle(Color.uiTextPrimary)
            Text("Your review history could not be read. Nothing was changed. \(message)")
                .scaledSystemFont(size: 13)
                .foregroundStyle(Color.uiTextSecondary)
            Button("Retry") { Task { await loadStats() } }
                .buttonStyle(.appPrimaryFilled)
                .accessibilityIdentifier("stats.retryButton")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(LayoutTokens.spacing16)
        .background(Color.uiSurfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: LayoutTokens.cardRadius, style: .continuous))
        .accessibilityIdentifier("stats.errorCard")
    }

    // MARK: - Period Segmented Picker

    private var periodSegmentedPicker: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 4))
            : AnyLayout(HStackLayout(spacing: 0))
        return layout {
            let periods = StatsPeriod.allCases
            ForEach(Array(periods.enumerated()), id: \.element.rawValue) { index, period in
                let isUnlocked = availablePeriods.contains(period)
                let isSelected = selectedPeriod == period

                if index > 0 {
                    Rectangle()
                        .fill(Color.uiAccentPrimary.opacity(0.12))
                        .frame(width: 0.68)
                        .padding(.vertical, 6)
                }

                Button {
                    if isUnlocked {
                        // Removed animation to match basic switch style request
                        selectedPeriod = period
                    } else {
                        showingPremiumOffer = true
                    }
                } label: {
                    HStack(spacing: 4) {
                        if !isUnlocked {
                            Image(systemName: "lock.fill")
                                .scaledSystemFont(size: 10, weight: .bold)
                        }
                        Text(period.label)
                            .scaledSystemFont(size: 14, weight: isSelected ? .semibold : .medium, design: .default)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(
                        isSelected
                            ? Color.uiAccentPrimary.opacity(0.12)
                            : Color.clear
                    )
                    .foregroundStyle(isSelected ? Color.uiTextPrimary : Color.uiTextSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .accessibilityLabel(period.label)
                .accessibilityValue(isSelected ? Text("Selected") : Text("Not selected"))
                .accessibilityHint(isUnlocked ? Text("Shows statistics for \(period.label).") : Text("Premium required."))
                .accessibilityIdentifier(period.accessibilityIdentifier)
            }
        }
        .padding(4)
        .frame(minHeight: AppButtonTokens.minimumHitTarget)
        .background(Color.uiSurface)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    // MARK: - Retention Curve Card

    private var retentionCurveCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                Text("Retention Curve")
                    .scaledSystemFont(size: 18, weight: .semibold, design: .default)
                    .tracking(-0.75)
                    .foregroundStyle(Color.uiTextPrimary)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                HStack(spacing: 4) {
                    Image(systemName: "arrow.up.right")
                        .scaledSystemFont(size: 10, weight: .bold)
                    Text(retentionLabel)
                        .scaledSystemFont(size: 12, weight: .medium)
                }
                .foregroundStyle(Color.retentionBadgeText)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.retentionBadgeFill)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Retention \(retentionLabel)")
            }

            if curvePoints.isEmpty {
                Text("Start a practice session to unlock your retention curve.")
                    .scaledSystemFont(size: 13, weight: .regular)
                    .foregroundStyle(Color.uiTextSecondary)
                    .frame(maxWidth: .infinity, minHeight: 120, alignment: .leading)
            } else {
                Chart {
                    ForEach(curvePoints, id: \.0) { point in
                        LineMark(
                            x: .value("Day", point.0),
                            y: .value("Retention", point.1)
                        )
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(Color.uiAccentPrimary)
                        .lineStyle(StrokeStyle(lineWidth: 3))

                        AreaMark(
                            x: .value("Day", point.0),
                            y: .value("Retention", point.1)
                        )
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(
                            LinearGradient(
                                colors: [Color.uiAccentPrimary.opacity(0.25), Color.uiAccentPrimary.opacity(0.0)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                        PointMark(
                            x: .value("Day", point.0),
                            y: .value("Retention", point.1)
                        )
                        .foregroundStyle(Color.uiAccentPrimary)
                        .symbolSize(34)
                    }
                }
                .chartYAxis(.hidden)
                .chartXAxis {
                    AxisMarks(values: curveXAxisValues) { value in
                        AxisValueLabel {
                            if let day = value.as(Double.self) {
                                Text(curveXLabel(for: day))
                                    .scaledSystemFont(size: 11, weight: .medium)
                                    .foregroundStyle(Color.uiTextSecondary)
                            }
                        }
                    }
                }
                .frame(height: 160)
                .accessibilityElement()
                .accessibilityLabel("Historical retention over period")
                .accessibilityValue(retentionCurveSummary)
            }
        }
        .padding(LayoutTokens.spacing20)
        .background(Color.uiSurfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: LayoutTokens.cardRadius, style: .continuous))
    }

    // MARK: - Activity Heatmap Card

    private var activityHeatmapCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Activity Heatmap")
                    .scaledSystemFont(size: 18, weight: .semibold, design: .default)
                    .tracking(-0.75)
                    .foregroundStyle(Color.uiTextPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text("Daily review activity")
                    .scaledSystemFont(size: 13)
                    .foregroundStyle(Color.uiTextSecondary)
            }

            Group {
                switch selectedPeriod {
                case .week:
                    ActivityGridWeek(points: heatmapPoints, differentiateWithoutColor: differentiateWithoutColor)
                case .month:
                    ActivityGridMonth(points: heatmapPoints, differentiateWithoutColor: differentiateWithoutColor)
                case .year:
                    ActivityGridYear(points: heatmapPoints, differentiateWithoutColor: differentiateWithoutColor)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Activity heatmap")
            .accessibilityValue(heatmapSummary)

            // Legend
            HStack(spacing: 6) {
                Text("Less")
                    .scaledSystemFont(size: 12, weight: .medium)
                    .foregroundStyle(Color.uiTextSecondary)

                HStack(spacing: 6) {
                    legendSquares
                }

                Text("More")
                    .scaledSystemFont(size: 12, weight: .medium)
                    .foregroundStyle(Color.uiTextSecondary)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Color intensity legend: lighter squares mean fewer reviews, darker squares mean more reviews.")
        }
        .padding(LayoutTokens.spacing20)
        .background(Color.uiSurfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: LayoutTokens.cardRadius, style: .continuous))
    }

    // MARK: - Helpers

    private func refreshPeriodAccessState() {
        let available = featureGateService.availableStatsPeriods(modelContext: modelContext)
        availablePeriods = available
        isPremiumTier = featureGateService.activeTier(modelContext: modelContext) == .premium

        if !available.contains(selectedPeriod) {
            selectedPeriod = available.first ?? .week
        }
    }

    private func loadStats() async {
        if loadState.snapshot == nil { loadState = .loading }
        let service = StatsService(modelContext: modelContext)
        do {
            let snapshot = try service.loadSnapshot(period: selectedPeriod)
            loadState = snapshot.isEmpty ? .empty : .loaded(snapshot)
        } catch {
            // No synthetic curve: show the failure and offer Retry.
            loadState = .failed(String(describing: error))
        }
    }

    private var acquiredDeltaLabel: String {
        switch selectedPeriod {
        case .week: return String(localized: "today")
        case .month: return String(localized: "this mo.")
        case .year: return String(localized: "this yr")
        }
    }

    private var retentionCurveSummary: String {
        guard let start = curvePoints.first?.1, let end = curvePoints.last?.1 else {
            return String(localized: "No historical retention values.")
        }
        return String(localized: "Retention progressed from \(Int(start)) percent to \(Int(end)) percent.")
    }

    private var heatmapSummary: String {
        let totalReviews = heatmapPoints.reduce(0) { $0 + $1.count }
        return String(localized: "\(totalReviews) review actions recorded in this period.")
    }

    private var emptyState: StatsEmptyState.Result {
        StatsEmptyState.evaluate(
            acquiredCount: acquiredCount,
            heatmapTotal: heatmapPoints.reduce(0) { $0 + $1.count },
            curvePoints: curvePoints
        )
    }

    private var curveXAxisValues: [Double] {
        guard let maxDay = curvePoints.last?.0 else { return [0] }
        return [0, maxDay * 0.33, maxDay * 0.66, maxDay]
    }

    private func curveXLabel(for day: Double) -> String {
        guard let maxDay = curvePoints.last?.0, maxDay > 0 else { return "" }
        if day <= 0 { return String(localized: "START") }
        if abs(day - maxDay) < 0.5 { return String(localized: "NOW") }

        if selectedPeriod == .year {
            let percentage = 1.0 - (day / maxDay)
            let monthsAgo = Int((12.0 * percentage).rounded())
            if monthsAgo == 0 { return String(localized: "NOW") }
            let cal = Calendar.current
            let pastDate = cal.date(byAdding: .month, value: -monthsAgo, to: Date()) ?? Date()
            let formatter = DateFormatter()
            formatter.dateFormat = "MMM"
            return formatter.string(from: pastDate)
        } else if selectedPeriod == .month {
            let percentage = 1.0 - (day / maxDay)
            let weeksAgo = Int((4.0 * percentage).rounded())
            if weeksAgo == 0 { return String(localized: "NOW") }
            return "W\(5 - weeksAgo)"
        } else {
            let percentage = 1.0 - (day / maxDay)
            let daysAgo = Int((Double(selectedPeriod.days) * percentage).rounded())
            return String(localized: "\(daysAgo)d ago")
        }
    }

    private func formattedNumber(_ number: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        return formatter.string(from: NSNumber(value: number)) ?? "\(number)"
    }

    @ViewBuilder
    private var legendSquares: some View {
        ForEach(0..<5, id: \.self) { level in
            let color = heatmapLegendColor(level: level)
            RoundedRectangle(cornerRadius: 2)
                .fill(color)
                .frame(width: 10, height: 10)
        }
    }

    private func heatmapLegendColor(level: Int) -> Color {
        switch level {
        case 0: return Color.uiSurfaceElevated
        case 1: return Color.uiAccentPrimary.opacity(0.15)
        case 2: return Color.uiAccentPrimary.opacity(0.32)
        case 3: return Color.uiAccentPrimary.opacity(0.58)
        default: return Color.uiAccentPrimary
        }
    }

    private var emptyStateCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "chart.bar.xaxis")
                    .scaledSystemFont(size: 14, weight: .semibold)
                    .foregroundStyle(Color.uiAccentPrimary)
                Text("No data yet")
                    .scaledSystemFont(size: 17, weight: .semibold)
                    .foregroundStyle(Color.uiTextPrimary)
            }

            Text("Complete your first recall session to start tracking retention and activity.")
                .scaledSystemFont(size: 13, weight: .regular)
                .foregroundStyle(Color.uiTextSecondary)

            Button(emptyState.ctaTitle) {
                router.navigate(to: .reviewSession)
            }
            .buttonStyle(.appPrimaryFilled)
            .accessibilityIdentifier("stats.emptyCTA")
        }
        .padding(LayoutTokens.spacing16)
        .background(Color.uiSurfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: LayoutTokens.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: LayoutTokens.cardRadius, style: .continuous)
                .stroke(Color.uiSeparator, lineWidth: 1)
        )
    }
}

/// Stats never shows the empty call-to-action while loading or after a
/// failure; only a genuinely empty snapshot does.
enum StatsLoadState {
    case loading
    case empty
    case loaded(StatsSnapshot)
    case failed(String)

    var snapshot: StatsSnapshot? {
        if case .loaded(let snapshot) = self { return snapshot }
        return nil
    }

    var showsEmptyCTA: Bool {
        if case .empty = self { return true }
        return false
    }
}

struct StatsEmptyState {
    struct Result {
        let showEmptyState: Bool
        let ctaTitle: String
    }

    static func evaluate(
        acquiredCount: Int,
        heatmapTotal: Int,
        curvePoints: [(Double, Double)]
    ) -> Result {
        let hasCurveSignal = curvePoints.contains { $0.1 > 0 }
        let show = acquiredCount == 0 && heatmapTotal == 0 && !hasCurveSignal
        return Result(showEmptyState: show, ctaTitle: String(localized: "Start Practice"))
    }
}

// MARK: - Stat Card Views

private struct AcquiredStatCard: View {
    let value: String
    let deltaCountStr: String
    let deltaLabel: String

    var body: some View {
        VStack(spacing: 8) {
            Text("ACQUIRED")
                .scaledSystemFont(size: 10, weight: .medium, design: .default)
                .foregroundStyle(Color.uiTextSecondary)
                .tracking(0.52)

            Text(value)
                .scaledSystemFont(size: 28, weight: .bold, design: .serif)
                .tracking(-0.24)
                .foregroundStyle(Color.uiTextPrimary)

            Text("+\(deltaCountStr) \(deltaLabel)")
                .scaledSystemFont(size: 11, weight: .medium)
                .tracking(0.24)
                .foregroundStyle(Color.uiAccentPrimary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .padding(.horizontal, 8)
        .background(Color.uiSurfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: LayoutTokens.statCardRadius, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Acquired \(value)")
    }
}

private struct RetentionStatCard: View {
    let value: String
    let label: String

    var body: some View {
        VStack(spacing: 8) {
            Text("RETENTION")
                .scaledSystemFont(size: 10, weight: .medium, design: .default)
                .foregroundStyle(Color.uiTextSecondary)
                .tracking(0.52)

            Text(value)
                .scaledSystemFont(size: 28, weight: .bold, design: .serif)
                .tracking(-0.24)
                .foregroundStyle(Color.uiTextPrimary)

            Text(label)
                .scaledSystemFont(size: 11, weight: .medium)
                .tracking(0.24)
                .foregroundStyle(Color.uiTextSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .padding(.horizontal, 8)
        .background(Color.uiSurfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: LayoutTokens.statCardRadius, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Retention \(value)")
    }
}

private struct StreakStatCard: View {
    let value: String

    var body: some View {
        VStack(spacing: 8) {
            Text("STREAK")
                .scaledSystemFont(size: 10, weight: .medium, design: .default)
                .foregroundStyle(Color.uiTextSecondary)
                .tracking(0.52)

            HStack(spacing: 4) {
                Text("🔥")
                    .scaledSystemFont(size: 20)
                Text(value)
                    .scaledSystemFont(size: 28, weight: .bold, design: .serif)
                    .tracking(-0.24)
                    .foregroundStyle(Color.uiTextPrimary)
            }

            Text("Keep it up!")
                .scaledSystemFont(size: 11, weight: .medium)
                .tracking(0.24)
                .foregroundStyle(Color.uiTextSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .padding(.horizontal, 8)
        .background(Color.uiSurfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: LayoutTokens.statCardRadius, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Streak \(value) days")
    }
}

// MARK: - Period Accessibility

private extension StatsPeriod {
    var accessibilityIdentifier: String {
        switch self {
        case .week:
            return "stats.period.week"
        case .month:
            return "stats.period.month"
        case .year:
            return "stats.period.year"
        }
    }
}

@MainActor
private func statsPreviewContainer() -> ModelContainer {
    let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    let container = try! ModelContainer(
        for: UserProfile.self,
             UserWordState.self,
             ReviewEvent.self,
             UsageLedger.self,
             LexemeDefinition.self,
             InterestProfile.self,
        configurations: config
    )

    let profile = UserProfile(userId: UserProfile.fallbackLocalUserID, subscriptionTier: .premium)
    container.mainContext.insert(profile)

    let calendar = Calendar.current
    let today = Date()

    for i in 0..<30 {
        let date = calendar.date(byAdding: .day, value: -i, to: today)!
        let count = (i % 3) + 1
        for j in 0..<count {
            let state = UserWordState(
                userId: profile.userId,
                lemma: "word\(i)_\(j)",
                status: .known,
                stability: 0.8,
                difficulty: 0.3,
                retrievability: 0.9,
                lastReviewDate: date
            )
            state.createdAt = date
            container.mainContext.insert(state)

            let event = ReviewEvent(
                userId: profile.userId,
                lemma: "word\(i)_\(j)",
                grade: 3,
                reviewDate: date,
                durationMs: 1500,
                scheduledDays: 1,
                reviewState: "good"
            )
            container.mainContext.insert(event)
        }
    }

    return container
}

#Preview("StatsView - Canvas") {
    StatsView()
        .modelContainer(statsPreviewContainer())
        .environment(AppRouter(pendingRoutes: nil))
}
