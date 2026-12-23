import SwiftUI
import UserNotifications
import LexicalCore
#if canImport(StoreKit)
import StoreKit
#endif

struct OnboardingNotificationsStepView: View {
    let notificationStatus: UNAuthorizationStatus
    let isRequestingNotificationPermission: Bool
    let isNotificationEnabled: Bool
    let requestNotificationPermission: () -> Void

    private var notificationStatusDescription: String {
        switch notificationStatus {
        case .notDetermined: return String(localized: "Not requested")
        case .denied: return String(localized: "Denied")
        case .authorized, .provisional, .ephemeral: return String(localized: "Enabled")
        @unknown default: return String(localized: "Unknown")
        }
    }

    var body: some View {
        OnboardingStepContainer {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Never miss a\nmemory window.")
                        .scaledSystemFont(size: 26, weight: .regular, design: .serif, relativeTo: .title)
                        .foregroundStyle(Color(hex: "0A0A0A"))
                        .lineSpacing(2)

                    Text("""
                        Timing is everything in spaced repetition. \
                        We only nudge you when reviews are critical or rank-fit articles arrive.
                        """)
                        .scaledSystemFont(size: 15, weight: .regular)
                        .foregroundStyle(Color(hex: "525252"))
                        .lineSpacing(5)
                        .padding(.top, 8)
                }

                Circle()
                    .fill(Color(hex: OnboardingFlowModel.accentHex).opacity(0.10))
                    .frame(width: 88, height: 88)
                    .overlay {
                        Image(systemName: "bell.fill")
                            .scaledSystemFont(size: 36, weight: .regular)
                            .foregroundStyle(Color(hex: OnboardingFlowModel.accentHex))
                    }
                    .padding(.top, 40)
                    .padding(.bottom, 32)

                VStack(spacing: 0) {
                    HStack {
                        Text("Smart Schedule Preview")
                            .scaledSystemFont(size: 14, weight: .medium)
                            .foregroundStyle(Color(hex: "0A0A0A"))
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .overlay(alignment: .bottom) {
                        Divider().overlay(Color(hex: "F0F0F0"))
                    }

                    OnboardingScheduleRow(
                        iconName: "brain",
                        iconTint: Color(hex: OnboardingFlowModel.accentHex),
                        iconBackground: Color(hex: OnboardingFlowModel.accentHex).opacity(0.10),
                        title: "New Words",
                        subtitle: "Daily vocabulary from your articles",
                        time: "09:00"
                    )

                    Divider().overlay(Color(hex: "F0F0F0")).padding(.leading, 16)

                    OnboardingScheduleRow(
                        iconName: "arrow.triangle.2.circlepath",
                        iconTint: Color(hex: "EF8700"),
                        iconBackground: Color(hex: "EF8700").opacity(0.10),
                        title: "Review Check",
                        subtitle: "Spaced repetition reminders",
                        time: "20:00"
                    )
                }
                .background(Color.white.opacity(0.64))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.white.opacity(0.50), lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .shadow(color: Color.black.opacity(0.10), radius: 3, x: 0, y: 1)

                Button {
                    requestNotificationPermission()
                } label: {
                    HStack(spacing: 8) {
                        if isRequestingNotificationPermission {
                            ProgressView().tint(.white)
                        }
                        Text("Enable Smart Nudges")
                            .scaledSystemFont(size: 15, weight: .semibold)
                            .foregroundStyle(.white)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 48)
                    .background(Color(hex: OnboardingFlowModel.accentHex))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(isRequestingNotificationPermission || isNotificationEnabled)
                .padding(.top, 24)

                Text("Status: \(notificationStatusDescription). You can also skip this step.")
                    .scaledSystemFont(size: 13, weight: .regular)
                    .foregroundStyle(Color(hex: "525252"))
                    .padding(.top, 10)

                Spacer(minLength: 0)
            }
            .padding(.top, 32)
        }
    }
}

struct OnboardingPremiumOfferStepView: View {
    let productIDs: [String]
    let currentTier: SubscriptionTier
    let isRestoringPurchases: Bool
    let termsURL: URL?
    let privacyURL: URL?
    let onRestorePurchases: () -> Void

    private var hasLegalLinks: Bool {
        termsURL != nil || privacyURL != nil
    }

    private var freePlanDetail: String {
        let articles = FeatureGateService.freeArticleLimitPerWindow
        let days = FeatureGateService.freeArticleWindowDays
        return String(localized: "\(articles) article / \(days) days")
    }

    var body: some View {
        OnboardingStepContainer {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Go Premium for\nfaster fluency.")
                        .scaledSystemFont(size: 26, weight: .regular, design: .serif, relativeTo: .title)
                        .foregroundStyle(Color(hex: "0A0A0A"))
                        .lineSpacing(2)
                        .accessibilityIdentifier("onboarding.premiumHeadline")

                    Text("Outcome-first upgrade: unlimited article generation, unlimited widgets, and personalized FSRS tuning.")
                        .scaledSystemFont(size: 15, weight: .regular)
                        .foregroundStyle(Color(hex: "525252"))
                        .lineSpacing(5)
                        .padding(.top, 8)
                }

                VStack(spacing: 10) {
                    OnboardingFeatureValueRow(
                        title: "Free",
                        detail: freePlanDetail
                    )
                    OnboardingFeatureValueRow(
                        title: "Premium",
                        detail: String(localized: "Unlimited generation + personalized FSRS")
                    )
                }
                .padding(16)
                .background(Color.white.opacity(0.64))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.white.opacity(0.52), lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .shadow(color: Color.black.opacity(0.10), radius: 3, x: 0, y: 1)
                .overlay(alignment: .topTrailing) {
                    Text("Best value: Yearly")
                        .scaledSystemFont(size: 11, weight: .semibold)
                        .foregroundStyle(Color(hex: OnboardingFlowModel.accentHex))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color(hex: OnboardingFlowModel.accentHex).opacity(0.10))
                        .clipShape(Capsule())
                        .padding(10)
                }
                .padding(.top, 20)

                if currentTier == .premium {
                    Text("Premium is already active for this Apple ID.")
                        .scaledSystemFont(size: 13, weight: .semibold)
                        .foregroundStyle(Color(hex: "2A6A43"))
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(hex: "EAF3ED"))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .padding(.top, 14)
                }

                premiumStoreSection
                    .padding(.top, 14)

                Button {
                    onRestorePurchases()
                } label: {
                    HStack(spacing: 8) {
                        if isRestoringPurchases {
                            ProgressView().tint(Color(hex: OnboardingFlowModel.accentHex))
                        }
                        Text(isRestoringPurchases ? "Restoring..." as LocalizedStringKey : "Restore Purchases")
                            .scaledSystemFont(size: 14, weight: .semibold)
                            .foregroundStyle(Color(hex: OnboardingFlowModel.accentHex))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 44)
                    .background(Color(hex: OnboardingFlowModel.accentHex).opacity(0.10))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color(hex: OnboardingFlowModel.accentHex).opacity(0.20), lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(isRestoringPurchases)
                .padding(.top, 14)

                if hasLegalLinks {
                    HStack(spacing: 10) {
                        if let termsURL {
                            Link("Terms", destination: termsURL)
                        }
                        if let privacyURL {
                            Link("Privacy", destination: privacyURL)
                        }
                    }
                    .scaledSystemFont(size: 12, weight: .medium)
                    .foregroundStyle(Color(hex: "6D7788"))
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 12)
                }

                Spacer(minLength: 0)
            }
            .padding(.top, 32)
        }
    }

    @ViewBuilder
    private var premiumStoreSection: some View {
#if canImport(StoreKit)
        if #available(iOS 17.0, *) {
            SubscriptionStoreView(productIDs: productIDs)
                .storeButton(.visible, for: .restorePurchases)
                .storeButton(.hidden, for: .cancellation)
                .frame(minHeight: 340)
                .onboardingGlassCard()
        } else {
            unsupportedStoreSection
        }
#else
        unsupportedStoreSection
#endif
    }

    private var unsupportedStoreSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("In-app purchase UI is unavailable in this environment.")
                .scaledSystemFont(size: 14, weight: .semibold)
                .foregroundStyle(Color(hex: "222222"))
            Text("Use a StoreKit-enabled iOS build to purchase Premium plans.")
                .scaledSystemFont(size: 13, weight: .regular)
                .foregroundStyle(Color(hex: "5C6778"))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onboardingGlassCard()
    }
}

struct OnboardingCompletionStepView: View {
    let userName: String
    let startRankSummary: String
    let selectedInterests: [String]
    let selectedArticleStyleTitle: String

    private var personalizedName: String {
        let trimmed = userName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? String(localized: "Learner") : trimmed
    }

    private var interestSummary: String {
        guard !selectedInterests.isEmpty else { return String(localized: "General") }
        return selectedInterests.prefix(3).map(InterestCatalog.displayTitle(for:)).formatted(.list(type: .and))
    }

    var body: some View {
        OnboardingStepContainer {
            VStack(spacing: 0) {
                Circle()
                    .fill(Color(hex: OnboardingFlowModel.accentHex))
                    .frame(width: 80, height: 80)
                    .overlay {
                        Image(systemName: "checkmark")
                            .scaledSystemFont(size: 40, weight: .bold)
                            .foregroundStyle(.white)
                    }
                    .padding(.top, 24)

                Text("You're all set, \(personalizedName).")
                    .scaledSystemFont(size: 28, weight: .regular, design: .serif, relativeTo: .title)
                    .foregroundStyle(Color(hex: "0A0A0A"))
                    .multilineTextAlignment(.center)
                    .padding(.top, 24)
                    .accessibilityIdentifier("onboarding.completionHeadline")

                Text("Your learning loop is ready.")
                    .scaledSystemFont(size: 15, weight: .regular)
                    .foregroundStyle(Color(hex: "525252"))
                    .padding(.top, 8)

                VStack(spacing: 0) {
                    OnboardingCompletionRow(icon: "star", title: "Start Rank", detail: startRankSummary)
                    Divider().overlay(Color(hex: "F0F0F0")).padding(.leading, 16)
                    OnboardingCompletionRow(icon: "book", title: "Interests", detail: interestSummary)
                    Divider().overlay(Color(hex: "F0F0F0")).padding(.leading, 16)
                    OnboardingCompletionRow(icon: "paintpalette", title: "Article Style", detail: selectedArticleStyleTitle)
                }
                .background(Color.white.opacity(0.64))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.white.opacity(0.50), lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .shadow(color: Color.black.opacity(0.10), radius: 3, x: 0, y: 1)
                .padding(.top, 32)

                Spacer(minLength: 0)
            }
            .padding(.top, 32)
        }
    }
}
