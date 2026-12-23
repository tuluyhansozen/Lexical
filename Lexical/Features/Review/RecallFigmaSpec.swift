import SwiftUI
import LexicalCore

struct RecallFigmaSpec {
    let baseWidth: CGFloat = 393

    let screenTitle = String(localized: "Recall Session")
    let screenSubtitle = String(localized: "Daily active recall")

    let lightBackgroundHex = "F5F5F7"
    let darkBackgroundHex = "0A101A"

    let headerTitleFontSize: CGFloat = 24
    let headerSubtitleFontSize: CGFloat = 16
    let sectionLabelFontSize: CGFloat = 10
    let sentenceFontSize: CGFloat = 15
    let answerWordFontSize: CGFloat = 24
    let supportingFontSize: CGFloat = 15

    let horizontalPadding: CGFloat = 24
    let headerTopPadding: CGFloat = 16
    let headerBottomPadding: CGFloat = 12
    let contentTopSpacing: CGFloat = 12

    let progressTrackHex = "BCBCBC"
    let progressFillHex = "144932"
    let progressHeight: CGFloat = 3
    let progressCornerRadius: CGFloat = 100

    let cardCornerRadius: CGFloat = 16
    let cardMinHeight: CGFloat = 219
    let cardShadowOpacity: Double = 0.06
    let cardShadowRadius: CGFloat = 8
    let cardShadowYOffset: CGFloat = 2

    let neutralActionBackgroundHex = "E7E8EC"
    let neutralActionTextHex = "444B56"

    let gradeAgainHex = "E8B7B5"
    let gradeHardHex = "E6D2A5"
    let gradeGoodHex = "AFD7C5"
    let gradeEasyHex = "A4DBBA"
    let gradeButtonSize = CGSize(width: 64, height: 64)
    let gradeButtonCornerRadius: CGFloat = 18

    // MARK: - Figma Token Specs
    // Card Style
    let figmaCardBackgroundOpacity: Double = 0.6
    let figmaCardBorderOpacity: Double = 0.5
    let cardDropShadowColor = Color.black
    let cardDropShadowRadius: CGFloat = 3
    let cardDropShadowY: CGFloat = 1

    // Grading Buttons — per-grade hue at 55% opacity
    let figmaGradeAgainColor = Color.gradeAgain.opacity(0.55)
    let figmaGradeHardColor = Color.gradeHard.opacity(0.55)
    let figmaGradeGoodColor = Color.gradeGood.opacity(0.55)
    let figmaGradeEasyColor = Color.gradeEasy.opacity(0.55)
    let figmaGradeButtonSize: CGFloat = 64
    let figmaGradeButtonCornerRadius: CGFloat = 18
    // Action Buttons (Info/Remove)
    var figmaInfoButtonBackground: Color { Color.uiSurfaceElevated }
    var figmaRemoveButtonBackground: Color { Color.gradeAgain.opacity(0.08) }
    var figmaRemoveButtonText: Color { Color.destructiveText }
    let figmaActionButtonHeight: CGFloat = 40
    let figmaActionButtonRadius: CGFloat = 12

    let primaryActionHex = "144932"

    let revealDuration: Double = MotionTokens.quick
    let advanceDuration: Double = MotionTokens.standard

    func scale(for width: CGFloat) -> CGFloat {
        let normalized = width / baseWidth
        return min(max(normalized, 0.88), 1.2)
    }

    func backgroundColor(for colorScheme: ColorScheme) -> Color {
        Color.uiBackground
    }

    func titleColor(for colorScheme: ColorScheme) -> Color {
        Color.uiTextPrimary
    }

    func subtitleColor(for colorScheme: ColorScheme) -> Color {
        Color.uiTextSecondary
    }

    func progressTrackColor(for colorScheme: ColorScheme) -> Color {
        Color.progressTrack
    }

    func progressFillColor(for colorScheme: ColorScheme) -> Color {
        Color.uiAccentDeep
    }

    func cardFill(for colorScheme: ColorScheme) -> Color {
        Color.uiSurface
    }

    func cardStroke(for colorScheme: ColorScheme) -> Color {
        Color.cardBorder
    }

    func cardShadow(for colorScheme: ColorScheme) -> Color {
        Color.black.opacity(cardShadowOpacity)
    }

    func gradeFill(for grade: Int, colorScheme: ColorScheme) -> Color {
        switch grade {
        case 1: return figmaGradeAgainColor
        case 2: return figmaGradeHardColor
        case 3: return figmaGradeGoodColor
        default: return figmaGradeEasyColor
        }
    }

    /// Grade labels sit on the pastel fills: near-black in Light, white in
    /// Dark. Each grade also differs by title, never by colour alone.
    func gradeTextColor(for grade: Int, colorScheme: ColorScheme) -> Color {
        Color.onGradeFill
    }

    static func gradeTitle(_ grade: Int) -> String {
        switch grade {
        case 1: return String(localized: "Again")
        case 2: return String(localized: "Hard")
        case 3: return String(localized: "Good")
        default: return String(localized: "Easy")
        }
    }

}
