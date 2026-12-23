import SwiftUI

public struct ShadowToken: Equatable, Sendable {
    public let colorOpacity: Double
    public let radius: CGFloat
    public let x: CGFloat
    public let y: CGFloat

    public init(colorOpacity: Double, radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) {
        self.colorOpacity = colorOpacity
        self.radius = radius
        self.x = x
        self.y = y
    }
}

public enum LayoutTokens {
    // Spacing scale
    public static let spacing8: CGFloat = 8
    public static let spacing16: CGFloat = 16
    public static let spacing20: CGFloat = 20
    public static let spacing24: CGFloat = 24
    public static let spacing32: CGFloat = 32

    // Surface radii — refined, Apple-like
    public static let cardRadius: CGFloat = 16
    public static let controlRadius: CGFloat = 12
    public static let sheetRadius: CGFloat = 20

    // Additional radii — Figma-specific
    public static let statCardRadius: CGFloat = 14

    // Subtle, warm-tinted shadows
    public static let cardShadow = ShadowToken(
        colorOpacity: 0.06,
        radius: 8,
        x: 0,
        y: 2
    )

    public static let sheetShadow = ShadowToken(
        colorOpacity: 0.12,
        radius: 24,
        x: 0,
        y: -4
    )
}
