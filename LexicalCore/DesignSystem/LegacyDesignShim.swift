import SwiftUI

// Temporary non-core compatibility layer while semantic token rollout completes.
extension Color {
    @available(*, deprecated, message: "Use uiAccentPrimary")
    public static var sonPrimary: Color { uiAccentPrimary }

    @available(*, deprecated, message: "Use uiSurface")
    public static var sonCloud: Color { uiSurface }

    @available(*, deprecated, message: "Use uiTextPrimary")
    public static var sonMidnight: Color { uiTextPrimary }

    @available(*, deprecated, message: "Use uiSurface")
    public static var sonCharcoal: Color { uiSurface }

    @available(*, deprecated, message: "Use uiBackground")
    public static var sonBackgroundLight: Color { .white }

    @available(*, deprecated, message: "Use uiBackground")
    public static var sonBackgroundDark: Color { uiBackground }

    @available(*, deprecated, message: "Use uiSurface")
    public static var sonSurfaceDark: Color { uiSurface }

    @available(*, deprecated, message: "Use uiBackground")
    public static var sonBackground: Color { uiBackground }

    @available(*, deprecated, message: "Use uiBackground")
    public static var adaptiveBackground: Color { uiBackground }

    @available(*, deprecated, message: "Use uiSurface")
    public static var adaptiveSurface: Color { uiSurface }

    @available(*, deprecated, message: "Use uiSurfaceElevated")
    public static var adaptiveSurfaceElevated: Color { uiSurfaceElevated }

    @available(*, deprecated, message: "Use uiTextPrimary")
    public static var adaptiveText: Color { uiTextPrimary }

    @available(*, deprecated, message: "Use uiTextSecondary")
    public static var adaptiveTextSecondary: Color { uiTextSecondary }

    @available(*, deprecated, message: "Use uiSeparator")
    public static var adaptiveBorder: Color { uiSeparator }

    @available(*, deprecated, message: "Use uiAccentPrimary")
    public static var primaryAccent: Color { uiAccentPrimary }

    @available(*, deprecated, message: "Use uiAccentPrimary")
    public static var upsellAccent: Color { uiAccentPrimary }

    @available(*, deprecated, message: "Use upsellTint")
    public static var upsellAccentMuted: Color { upsellTint }

    @available(*, deprecated, message: "Use uiSuccess")
    public static var sonSuccess: Color { uiSuccess }

    @available(*, deprecated, message: "Use uiWarning")
    public static var sonWarning: Color { uiWarning }

    @available(*, deprecated, message: "Use uiDanger")
    public static var sonDanger: Color { uiDanger }

    @available(*, deprecated, message: "Use uiAccentPrimary")
    public static var rootNode: Color { uiAccentPrimary }

    @available(*, deprecated, message: "Use stateKnown")
    public static var statusKnown: Color { stateKnown }

    @available(*, deprecated, message: "Use stateLearning")
    public static var statusLearning: Color { stateLearning }

    @available(*, deprecated, message: "Use stateNew")
    public static var statusNew: Color { stateNew }
}
