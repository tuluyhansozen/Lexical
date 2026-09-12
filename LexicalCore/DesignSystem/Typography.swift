import SwiftUI

extension Font {
    // MARK: - Font Constructors

    /// Display font using serif design (New York on iOS).
    public static func display(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    /// Display font using serif design with Dynamic Type text style.
    public static func display(_ textStyle: Font.TextStyle, weight: Font.Weight = .regular) -> Font {
        .system(textStyle, design: .serif).weight(weight)
    }

    /// Body/UI font using default design (SF Pro on iOS).
    public static func ui(_ textStyle: Font.TextStyle, weight: Font.Weight = .regular) -> Font {
        .system(textStyle, design: .default).weight(weight)
    }

    // MARK: - Display — New York Serif (literary, intellectual)

    /// Screen titles: "Reading", "Explore", "Profile" — Lora Bold 32 in Figma
    public static let screenTitle = Font.system(.largeTitle, design: .serif).bold()

    /// Section headers: "Recall Session", "Learning Statistics" — Lora SemiBold 24 in Figma
    public static let sectionTitle = Font.system(.title2, design: .serif).weight(.semibold)

    /// Card titles: "The Art of Serendipity" — Lora Medium 20 in Figma
    public static let cardTitle = Font.system(.title3, design: .serif).weight(.medium)

    // MARK: - UI — SF Pro Sans (clean, functional)

    /// Article text, card content — Inter Regular 15 in Figma
    public static let bodyText = Font.system(.body, design: .default)

    /// Category labels, timestamps — Inter Regular 12 in Figma
    public static let captionText = Font.system(.caption, design: .default).weight(.medium)

    /// Stat card labels: "ACQUIRED" — Inter Medium 10 in Figma
    public static let metricLabel = Font.system(.caption2, design: .default).weight(.semibold)

    // MARK: - Fixed-Size Fonts (Figma pixel-exact)

    /// Uppercase labels: CATEGORY, ANSWER, WORD INFO — Inter SemiBold 10pt
    public static let uppercaseLabel = Font.system(.caption2, design: .default, weight: .semibold)

    // MARK: - Tracking Constants (Figma kerning values)

    public static let screenTitleTracking: CGFloat = 0.4
    public static let cardTitleTracking: CGFloat = -0.44
    public static let bodyTextTracking: CGFloat = -0.15
    public static let uppercaseLabelTracking: CGFloat = 0.8
    public static let sectionHeaderTracking: CGFloat = 1.0
}
