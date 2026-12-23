import SwiftUI

public enum AppButtonTokens {
    public static let minimumHitTarget: CGFloat = 44
    public static let controlCornerRadius: CGFloat = LayoutTokens.controlRadius
    /// Whole-control opacity when disabled; keeps the label ≥ 3:1 legible.
    public static let disabledOpacity: Double = 0.7
}

public struct PrimaryFilledButtonStyle: ButtonStyle {
    /// Label on the filled accent; the accent itself is dark enough in both schemes.
    public static let labelColor = Color.white

    @Environment(\.isEnabled) private var isEnabled

    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.headline, design: .default).weight(.semibold))
            .foregroundStyle(Self.labelColor)
            .frame(minHeight: 48)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, LayoutTokens.spacing16)
            .background(
                RoundedRectangle(cornerRadius: AppButtonTokens.controlCornerRadius, style: .continuous)
                    .fill(Color.uiAccentDeep)
                    .opacity(configuration.isPressed ? 0.88 : 1.0)
            )
            .opacity(isEnabled ? 1 : AppButtonTokens.disabledOpacity)
            .contentShape(RoundedRectangle(cornerRadius: AppButtonTokens.controlCornerRadius, style: .continuous))
            .animation(.easeInOut(duration: MotionTokens.quick), value: configuration.isPressed)
    }
}

public struct SecondaryOutlineButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.headline, design: .default).weight(.semibold))
            .foregroundStyle(Color.uiAccentPrimary)
            .frame(minHeight: 48)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, LayoutTokens.spacing16)
            .background(
                RoundedRectangle(cornerRadius: AppButtonTokens.controlCornerRadius, style: .continuous)
                    .fill(Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppButtonTokens.controlCornerRadius, style: .continuous)
                    .stroke(Color.uiAccentPrimary.opacity(configuration.isPressed ? 0.58 : 0.78), lineWidth: 1.25)
            )
            .contentShape(RoundedRectangle(cornerRadius: AppButtonTokens.controlCornerRadius, style: .continuous))
            .animation(.easeInOut(duration: MotionTokens.quick), value: configuration.isPressed)
    }
}

public struct TertiaryTextButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.body, design: .default).weight(.semibold))
            .foregroundStyle(Color.tertiaryActionText.opacity(configuration.isPressed ? 0.78 : 1.0))
            .frame(minHeight: AppButtonTokens.minimumHitTarget)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, LayoutTokens.spacing8)
            .contentShape(Rectangle())
            .animation(.easeInOut(duration: MotionTokens.quick), value: configuration.isPressed)
    }
}

public extension ButtonStyle where Self == PrimaryFilledButtonStyle {
    static var appPrimaryFilled: PrimaryFilledButtonStyle { .init() }
}

public extension ButtonStyle where Self == SecondaryOutlineButtonStyle {
    static var appSecondaryOutline: SecondaryOutlineButtonStyle { .init() }
}

public extension ButtonStyle where Self == TertiaryTextButtonStyle {
    static var appTertiaryText: TertiaryTextButtonStyle { .init() }
}
