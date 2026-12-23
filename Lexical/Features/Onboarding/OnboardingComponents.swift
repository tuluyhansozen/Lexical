import SwiftUI
import LexicalCore

struct OnboardingHeaderBar: View {
    let showBack: Bool
    let showSkip: Bool
    let onBack: () -> Void
    let onSkip: () -> Void

    var body: some View {
        HStack {
            if showBack {
                Button(action: onBack) {
                    Label("Back", systemImage: "chevron.left")
                        .scaledSystemFont(size: 14, weight: .medium)
                        .foregroundStyle(Color(hex: "525252"))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("onboarding.backButton")
            } else {
                Color.clear
                    .frame(width: 56, height: 24)
            }

            Spacer()

            // Header chrome between Back and Skip: capped so it never breaks
            // mid-word at accessibility sizes; the step content carries the text.
            Text("Lexical Onboarding")
                .scaledSystemFont(size: 14, weight: .semibold)
                .foregroundStyle(Color(hex: "4A5565"))
                .lineLimit(1)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .accessibilityIdentifier("onboarding.title")

            Spacer()

            if showSkip {
                Button("Skip") {
                    onSkip()
                }
                .scaledSystemFont(size: 14, weight: .regular)
                .foregroundStyle(Color(hex: "8E8E93"))
                .minimumTouchTarget()
                .buttonStyle(.plain)
                .accessibilityIdentifier("onboarding.skipButton")
            } else {
                Color.clear
                    .frame(width: 56, height: 24)
            }
        }
        .frame(minHeight: AppButtonTokens.minimumHitTarget)
    }
}

struct OnboardingProgressBar: View {
    let currentStep: Int
    let totalSteps: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var progress: CGFloat {
        guard totalSteps > 0 else { return 0 }
        return CGFloat(currentStep + 1) / CGFloat(totalSteps)
    }

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule()
                .fill(Color(hex: OnboardingFlowModel.progressTrackHex))
                .frame(height: 4)

            Capsule()
                .fill(Color(hex: OnboardingFlowModel.accentHex))
                .frame(maxWidth: .infinity)
                .frame(height: 4)
                .scaleEffect(x: max(0, min(1, progress)), y: 1, anchor: .leading)
                .animation(MotionTokens.animation(0.40, reduceMotion: reduceMotion), value: progress)
        }
        .accessibilityElement()
        .accessibilityLabel("Onboarding progress")
        .accessibilityValue("Step \(currentStep + 1) of \(totalSteps)")
        .accessibilityIdentifier("onboarding.progressBar")
    }
}

struct OnboardingPrimaryButton: View {
    let title: String
    let isEnabled: Bool
    let accessibilityID: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .scaledSystemFont(size: 15, weight: .semibold)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 48)
                .foregroundStyle(.white)
                .background(isEnabled ? Color(hex: OnboardingFlowModel.accentHex) : Color(hex: OnboardingFlowModel.accentHex).opacity(0.4))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .pressScaleEffect(enabled: isEnabled)
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityIdentifier(accessibilityID)
    }
}

struct OnboardingStepContainer<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
    }
}

private struct PressScaleModifier: ViewModifier {
    let enabled: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var pressed = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(pressed && enabled && !reduceMotion ? 0.97 : 1.0)
            .animation(MotionTokens.animation(0.12, reduceMotion: reduceMotion), value: pressed)
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .updating($pressed) { _, state, _ in
                        state = true
                    }
            )
    }
}

private extension View {
    func pressScaleEffect(enabled: Bool) -> some View {
        modifier(PressScaleModifier(enabled: enabled))
    }
}

private struct GlassCardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(Color.white.opacity(0.7))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.white.opacity(0.8), lineWidth: 1)
            )
    }
}

extension View {
    func onboardingGlassCard() -> some View {
        modifier(GlassCardModifier())
    }

    @ViewBuilder
    func lexicalWordsAutocapitalization() -> some View {
#if os(iOS)
        textInputAutocapitalization(.words)
#else
        self
#endif
    }
}

// MARK: - Step building blocks (shared by the step view files)

struct OnboardingFeaturePill: View {
    let icon: String
    let label: LocalizedStringKey

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .scaledSystemFont(size: 13, weight: .semibold)
                .foregroundStyle(Color(hex: OnboardingFlowModel.accentHex))
            Text(label)
                .scaledSystemFont(size: 12, weight: .medium)
                .foregroundStyle(Color(hex: OnboardingFlowModel.accentHex))
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 30)
        .background(Color(hex: OnboardingFlowModel.accentHex).opacity(0.08))
        .clipShape(Capsule())
    }
}

struct OnboardingGradeButton: View {
    let title: LocalizedStringKey
    let colorHex: String
    let enabled: Bool
    var accessibilityID: String?
    var action: (() -> Void)?

    var body: some View {
        Button {
            action?()
        } label: {
            Text(title)
                .scaledSystemFont(size: 11, weight: .semibold)
                .foregroundStyle(.white)
                .textCase(.uppercase)
                .tracking(0.8)
                .frame(maxWidth: .infinity)
                .frame(minHeight: AppButtonTokens.minimumHitTarget)
                .background(Color(hex: colorHex).opacity(enabled ? 0.64 : 0.30))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .ifLet(accessibilityID) { view, id in
            view.accessibilityIdentifier(id)
        }
    }
}

struct OnboardingCalibrationRateButton: View {
    let title: LocalizedStringKey
    let answer: OnboardingCalibrationAnswer
    let colorHex: String
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            Text(title)
                .scaledSystemFont(size: 13, weight: .medium)
                .foregroundStyle(Color(hex: colorHex))
                .frame(maxWidth: .infinity)
                .frame(minHeight: 44)
                .background(Color(hex: colorHex).opacity(0.10))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("onboarding.calibration.\(answer.rawValue)")
    }
}

struct OnboardingInterestChip: View {
    /// The stable interest tag; the chip shows its localized name.
    let title: String
    let selected: Bool
    let isPopular: Bool
    let action: () -> Void

    private var displayTitle: String { InterestCatalog.displayTitle(for: title) }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(displayTitle)
                    .scaledSystemFont(size: 14, weight: .medium)
                    .foregroundStyle(selected ? .white : Color(hex: "0A0A0A"))

                if isPopular && !selected {
                    Text("Popular")
                        .scaledSystemFont(size: 10, weight: .medium)
                        .foregroundStyle(Color(hex: OnboardingFlowModel.accentHex))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Color(hex: OnboardingFlowModel.accentHex).opacity(0.10))
                        .clipShape(Capsule())
                }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: AppButtonTokens.minimumHitTarget)
            .frame(maxWidth: .infinity)
            .background(selected ? Color(hex: OnboardingFlowModel.accentHex) : Color.white.opacity(0.64))
            .overlay(
                Capsule()
                    .stroke(selected ? Color(hex: OnboardingFlowModel.accentHex) : Color.white.opacity(0.50), lineWidth: 1)
            )
            .clipShape(Capsule())
            .shadow(color: selected ? .clear : Color.black.opacity(0.06), radius: 2, x: 0, y: 1)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isPopular ? String(localized: "\(displayTitle), popular") : displayTitle)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .accessibilityIdentifier("onboarding.interest.\(title)")
    }
}

struct OnboardingSelectableCard: View {
    let title: String
    let description: String
    let selected: Bool
    let iconName: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 12) {
                if let iconName {
                    Image(systemName: iconName)
                        .scaledSystemFont(size: 16, weight: .medium)
                        .foregroundStyle(Color(hex: OnboardingFlowModel.accentHex))
                        .frame(width: 18)
                        .padding(.top, 2)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .scaledSystemFont(size: 16, weight: .medium)
                        .foregroundStyle(Color(hex: "0A0A0A"))
                    Text(description)
                        .scaledSystemFont(size: 13, weight: .regular)
                        .foregroundStyle(Color(hex: "525252"))
                }

                Spacer(minLength: 0)

                Circle()
                    .stroke(selected ? Color(hex: OnboardingFlowModel.accentHex) : Color(hex: "BCBCBC"), lineWidth: 1.5)
                    .background(Circle().fill(selected ? Color(hex: OnboardingFlowModel.accentHex) : .clear))
                    .frame(width: 22, height: 22)
                    .overlay {
                        if selected {
                            Image(systemName: "checkmark")
                                .scaledSystemFont(size: 12, weight: .bold)
                                .foregroundStyle(.white)
                        }
                    }
            }
            .padding(16)
            .background(selected ? Color(hex: OnboardingFlowModel.accentHex).opacity(0.10) : Color.white.opacity(0.64))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(
                        selected ? Color(hex: OnboardingFlowModel.accentHex) : Color.white.opacity(0.50),
                        lineWidth: selected ? 1.5 : 1
                    )
            )
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .shadow(color: selected ? .clear : Color.black.opacity(0.10), radius: 3, x: 0, y: 1)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title). \(description)")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

struct OnboardingWordTag: View {
    let title: String

    var body: some View {
        Text(title)
            .scaledSystemFont(size: 12, weight: .medium)
            .foregroundStyle(Color(hex: OnboardingFlowModel.accentHex))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color(hex: OnboardingFlowModel.accentHex).opacity(0.10))
            .clipShape(Capsule())
    }
}

struct OnboardingScheduleRow: View {
    let iconName: String
    let iconTint: Color
    let iconBackground: Color
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    let time: String

    var body: some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(iconBackground)
                .frame(width: 40, height: 40)
                .overlay {
                    Image(systemName: iconName)
                        .scaledSystemFont(size: 19, weight: .medium)
                        .foregroundStyle(iconTint)
                }

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .scaledSystemFont(size: 14, weight: .medium)
                    .foregroundStyle(Color(hex: "0A0A0A"))
                Text(subtitle)
                    .scaledSystemFont(size: 12, weight: .regular)
                    .foregroundStyle(Color(hex: "8E8E93"))
            }

            Spacer(minLength: 0)

            Text(time)
                .scaledSystemFont(size: 13, weight: .regular)
                .foregroundStyle(Color(hex: "525252"))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }
}

struct OnboardingFeatureValueRow: View {
    let title: LocalizedStringKey
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .scaledSystemFont(size: 14, weight: .semibold)
                .foregroundStyle(Color(hex: OnboardingFlowModel.accentHex))
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .scaledSystemFont(size: 14, weight: .semibold)
                    .foregroundStyle(Color(hex: "0A0A0A"))
                Text(detail)
                    .scaledSystemFont(size: 13, weight: .regular)
                    .foregroundStyle(Color(hex: "525252"))
            }

            Spacer(minLength: 0)
        }
    }
}

struct OnboardingCompletionRow: View {
    let icon: String
    let title: LocalizedStringKey
    let detail: String

    var body: some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(hex: OnboardingFlowModel.accentHex).opacity(0.10))
                .frame(width: 36, height: 36)
                .overlay {
                    Image(systemName: icon)
                        .scaledSystemFont(size: 16, weight: .medium)
                        .foregroundStyle(Color(hex: OnboardingFlowModel.accentHex))
                }

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .scaledSystemFont(size: 11, weight: .medium)
                    .foregroundStyle(Color(hex: "8E8E93"))
                    .textCase(.uppercase)
                Text(detail)
                    .scaledSystemFont(size: 15, weight: .regular)
                    .foregroundStyle(Color(hex: "0A0A0A"))
                    .lineLimit(2)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }
}

private extension View {
    @ViewBuilder
    func ifLet<T, Transformed: View>(_ value: T?, transform: (Self, T) -> Transformed) -> some View {
        if let value {
            transform(self, value)
        } else {
            self
        }
    }
}
