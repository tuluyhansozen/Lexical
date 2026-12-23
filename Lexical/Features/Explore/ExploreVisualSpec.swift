import SwiftUI
import LexicalCore

struct ExploreVisualSpec {
    struct LeafSlot {
        let label: String
        let position: CGPoint
        let diameter: CGFloat
    }

    let titleText = "Explore"
    let subtitleText = "Daily word families for you"

    let titleFontSize: CGFloat = 32
    let subtitleFontSize: CGFloat = 16
    let titleKerning: CGFloat = 0.28
    let rootPrimaryFontSize: CGFloat = 16
    let rootSecondaryFontSize: CGFloat = 11
    let leafFontSize: CGFloat = 11

    let lightBackgroundHex = "F5F5F7"
    let darkBackgroundHex = "121417"
    let titleLightHex = "0A0A0A"
    let titleDarkHex = "F5F5F7"
    let subtitleLightHex = "4A4A4A"
    let subtitleDarkHex = "97A1AC"

    let knownHex = "34C759"
    let learningHex = "FF9500"
    let newHex = "FF2D55"
    let rootHex = "5E5CE6"

    let connectorLineWidth: CGFloat = 1.25
    let connectorOpacityLight: Double = 0.24
    let connectorOpacityDark: Double = 0.34

    let matrixHorizontalInset: CGFloat = 14
    let matrixTopInset: CGFloat = 16
    let matrixBottomInset: CGFloat = 22

    let rootLabel = "spec"
    let rootMeaning = "A morphological root tied to seeing, looking, and observation."
    let rootPosition = CGPoint(x: 0.50, y: 0.4432)
    let rootDiameter: CGFloat = 108

    let leafSlots: [LeafSlot] = [
        LeafSlot(label: "Spectator", position: CGPoint(x: 0.3143, y: 0.1473), diameter: 78),
        LeafSlot(label: "Retrospect", position: CGPoint(x: 0.6985, y: 0.1787), diameter: 90),
        LeafSlot(label: "Spectacle", position: CGPoint(x: 0.1710, y: 0.3260), diameter: 78),
        LeafSlot(label: "Conspicuous", position: CGPoint(x: 0.7868, y: 0.5615), diameter: 84),
        LeafSlot(label: "Perspective", position: CGPoint(x: 0.2114, y: 0.6323), diameter: 90),
        LeafSlot(label: "Inspect", position: CGPoint(x: 0.4908, y: 0.7367), diameter: 78)
    ]

    static func glassRole(for status: UserWordStatus?) -> GlassNodeRole {
        guard let status else { return .new }
        switch status {
        case .known: return .known
        case .learning: return .learning
        case .new: return .new
        case .ignored: return .unknown
        }
    }
}

enum ExploreAccessibilityMode: Equatable {
    case graph
    case list

    static func resolve(reduceMotion: Bool, dynamicTypeSize: DynamicTypeSize) -> Self {
        if reduceMotion || dynamicTypeSize.isAccessibilitySize {
            return .list
        }
        return .graph
    }
}

enum ExploreNodeLabelPolicy {
    static func renderedLabel(
        for lemma: String,
        dynamicTypeSize: DynamicTypeSize
    ) -> String {
        let normalized = normalizedWord(lemma)
        guard !dynamicTypeSize.isAccessibilitySize else {
            if normalized.count <= 7 {
                return normalized
            }
            return String(normalized.prefix(7)) + "…"
        }
        return normalized
    }

    static func accessibilityLabel(for lemma: String) -> String {
        normalizedWord(lemma)
    }

    private static func normalizedWord(_ word: String) -> String {
        let cleaned = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = cleaned.first else { return cleaned }
        return first.uppercased() + cleaned.dropFirst()
    }
}
