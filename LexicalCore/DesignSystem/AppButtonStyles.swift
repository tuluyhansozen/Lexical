import SwiftUI

public enum AppButtonTokens {
    public static let minimumHitTarget: CGFloat = 44
    public static let controlCornerRadius: CGFloat = LayoutTokens.controlRadius
}

public struct PrimaryFilledButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.headline, design: .default).weight(.semibold))
            .foregroundStyle(Color.white)
            .frame(minHeight: 48)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, LayoutTokens.spacing16)
            .background(
                RoundedRectangle(cornerRadius: AppButtonTokens.controlCornerRadius, style: .continuous)
                    .fill(Color.uiAccentDeep)
                    .opacity(configuration.isPressed ? 0.88 : 1.0)
            )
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
