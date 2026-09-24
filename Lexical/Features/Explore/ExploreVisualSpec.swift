import SwiftUI
import LexicalCore

/// Node colours as hex per scheme so contrast is testable (see ExploreVisualSpecTests).
struct ExploreNodePalette: Equatable {
    let background: String
    let rootFill: String
    let rootText: String
    let leafAccent: String
    let leafFillAlpha: Double
    let leafText: String

    /// Opacity of the "root" caption drawn in `rootText` over `rootFill`.
    static let rootSubtitleAlpha = 0.8

    var rootSubtitle: String { WCAGContrast.blend(rootText, alpha: Self.rootSubtitleAlpha, over: rootFill) }
    var leafFill: String { WCAGContrast.blend(leafAccent, alpha: leafFillAlpha, over: background) }

    static let light = ExploreNodePalette(
        background: "FAF8F5", rootFill: "3B5646", rootText: "F4F1EA",
        leafAccent: "4F735C", leafFillAlpha: 0.12, leafText: "2F4A3A"
    )
    static let dark = ExploreNodePalette(
        background: "1A1D1B", rootFill: "2F4A3A", rootText: "F4F1EA",
        leafAccent: "7BAF8C", leafFillAlpha: 0.14, leafText: "B7D3BF"
    )
}

struct ExploreVisualSpec {
    struct LeafSlot {
        let label: String
        let position: CGPoint
        let diameter: CGFloat
    }

    let titleText = String(localized: "Explore")
    let subtitleText = String(localized: "Daily word families for you")

    let titleFontSize: CGFloat = 32
    let subtitleFontSize: CGFloat = 14
    let titleKerning: CGFloat = 0.4
    let subtitleKerning: CGFloat = 0.3955
    let rootPrimaryFontSize: CGFloat = 16
    let rootSecondaryFontSize: CGFloat = 10
    let leafFontSize: CGFloat = 9

    var backgroundColor: Color { .uiBackground }
    var titleColor: Color { .uiTextPrimary }
    var subtitleColor: Color { .uiTextSecondary }

    var connectorColor: Color { .uiSeparator }
    let connectorLineWidth: CGFloat = 1.35
    let connectorOpacity: Double = 0.84

    private let light = ExploreNodePalette.light
    private let dark = ExploreNodePalette.dark

    var leafFillColor: Color { .adaptive(light: light.leafFill, dark: dark.leafFill) }
    var leafTextColor: Color { .adaptive(light: light.leafText, dark: dark.leafText) }
    let leafBorderWidth: CGFloat = 1
    var leafBorderColor: Color { .uiAccentPrimary.opacity(0.4) }
    /// Emboss is a stroke, never a filled shape, so it can't cover the label.
    let leafEmbossLineWidth: CGFloat = 1.5

    var rootFillColor: Color { .adaptive(light: light.rootFill, dark: dark.rootFill) }
    let rootFillOpacity: Double = 1.0
    var rootTextColor: Color { .adaptive(light: light.rootText, dark: dark.rootText) }
    var rootSubtitleColor: Color { rootTextColor.opacity(ExploreNodePalette.rootSubtitleAlpha) }
    let rootBorderWidth: CGFloat = 2
    var rootBorderColor: Color { rootTextColor.opacity(0.6) }
    let rootShadowRadius: CGFloat = 24
    var rootShadowColor: Color { Color.vocabHighlight.opacity(0.3) }

    let designCanvasSize = CGSize(width: 392.99, height: 624.02)

    // Figma reference values. `rootLabel`/`rootMeaning`/slot labels document
    // the design; production only renders real resolver data.
    let rootLabel = "spec"
    let rootMeaning = "A morphological root tied to seeing, looking, and observation."
    let rootPosition = CGPoint(x: 0.5181, y: 0.4666)
    let rootDiameter: CGFloat = 104

    let leafSlots: [LeafSlot] = [
        LeafSlot(label: "Spectator", position: CGPoint(x: 0.3472, y: 0.1948), diameter: 73.192),
        LeafSlot(label: "Retrospect", position: CGPoint(x: 0.7009, y: 0.2239), diameter: 87.811),
        LeafSlot(label: "Spectacle", position: CGPoint(x: 0.2152, y: 0.3590), diameter: 73.192),
        LeafSlot(label: "Conspicuous", position: CGPoint(x: 0.7821, y: 0.5754), diameter: 82.464),
        LeafSlot(label: "Perspective", position: CGPoint(x: 0.2525, y: 0.6404), diameter: 89.105),
        LeafSlot(label: "Inspect", position: CGPoint(x: 0.5097, y: 0.7363), diameter: 73.139)
    ]
}

struct ExploreMatrixNode: Identifiable, Equatable {
    enum Role {
        case root
        case leaf
    }

    let id: String
    let accessibilityID: String
    let label: String
    let role: Role
    let position: CGPoint
    let diameter: CGFloat
}

/// What the detail sheet shows for a root node: explanatory only, never a card.
enum ExploreNodeDetail {
    static func rootDetail(root: String, meaning: String) -> WordDetailData {
        WordDetailData(
            lemma: root, partOfSpeech: "root", definition: meaning, synonyms: [], sentences: [], allowsAddToDeck: false
        )
    }
}

/// Clamped pinch/drag state for the graph stage.
struct ExploreGraphTransform: Equatable {
    static let scaleRange: ClosedRange<CGFloat> = 0.8...2.5
    /// How far an unscaled graph may be nudged so a drag still feels responsive.
    static let panSlack: CGFloat = 40

    var scale: CGFloat = 1
    var offset: CGSize = .zero

    static func clamped(scale: CGFloat, offset: CGSize, canvas: CGSize) -> ExploreGraphTransform {
        let boundedScale = scale.clamped(to: scaleRange)
        let overflowX = max(0, (canvas.width * boundedScale - canvas.width) / 2) + panSlack
        let overflowY = max(0, (canvas.height * boundedScale - canvas.height) / 2) + panSlack
        return ExploreGraphTransform(
            scale: boundedScale,
            offset: CGSize(
                width: offset.width.clamped(to: -overflowX...overflowX),
                height: offset.height.clamped(to: -overflowY...overflowY)
            )
        )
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
