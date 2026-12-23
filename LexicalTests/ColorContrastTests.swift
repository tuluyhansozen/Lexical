#if canImport(UIKit)
import SwiftUI
import UIKit
import XCTest
import LexicalCore
@testable import Lexical

/// WCAG contrast of the *resolved* semantic colours in Light and Dark. This
/// runs in the iOS-hosted LexicalTests target; macOS `swift test` skips it.
final class ColorContrastTests: XCTestCase {
    private let schemes: [(name: String, dark: Bool)] = [("Light", false), ("Dark", true)]
    private let surfaces: [(name: String, color: Color)] = [
        ("background", .uiBackground), ("surface", .uiSurface), ("elevated", .uiSurfaceElevated)
    ]

    func testTextTokensMeetNormalTextContrastOnEverySurface() {
        let texts: [(name: String, color: Color)] = [
            ("primary", .uiTextPrimary), ("secondary", .uiTextSecondary),
            ("tertiary", .uiTextTertiary), ("accent", .uiAccentPrimary), ("tertiaryAction", .tertiaryActionText)
        ]
        for scheme in schemes {
            for text in texts {
                for surface in surfaces {
                    assertContrast(text.color, over: surface.color, dark: scheme.dark, atLeast: 4.5,
                                   "\(scheme.name) \(text.name) on \(surface.name)")
                }
            }
        }
    }

    func testReaderTextAndHighlightMeetContrast() {
        for scheme in schemes {
            assertContrast(.readerBodyText, over: .uiBackground, dark: scheme.dark, atLeast: 4.5, "\(scheme.name) reader body")
            assertContrast(.vocabHighlight, over: .uiBackground, dark: scheme.dark, atLeast: 4.5, "\(scheme.name) reader highlight")
        }
    }

    func testExploreNodesMeetContrast() {
        let spec = ExploreVisualSpec()
        for scheme in schemes {
            assertContrast(spec.rootTextColor, over: spec.rootFillColor, dark: scheme.dark, atLeast: 4.5, "\(scheme.name) root")
            assertContrast(spec.rootSubtitleColor, over: spec.rootFillColor, dark: scheme.dark, atLeast: 4.5, "\(scheme.name) root caption")
            assertContrast(spec.leafTextColor, over: spec.leafFillColor, dark: scheme.dark, atLeast: 4.5, "\(scheme.name) leaf")
        }
    }

    func testGradeButtonsMeetContrastAndDifferByTitleNotOnlyColor() {
        let spec = RecallFigmaSpec()
        for scheme in schemes {
            let colorScheme: ColorScheme = scheme.dark ? .dark : .light
            for grade in 1...4 {
                // The translucent grade fill sits on the recall card surface.
                let fill = composite(spec.gradeFill(for: grade, colorScheme: colorScheme),
                                     over: spec.cardFill(for: colorScheme), dark: scheme.dark)
                let text = rgb(spec.gradeTextColor(for: grade, colorScheme: colorScheme), dark: scheme.dark)
                XCTAssertGreaterThanOrEqual(contrast(text, fill), 4.5,
                                            "\(scheme.name) grade \(grade): \(String(format: "%.2f", contrast(text, fill))):1")
            }
        }
        XCTAssertEqual(Set((1...4).map(RecallFigmaSpec.gradeTitle)).count, 4, "each grade carries a distinct title")
        for scheme in schemes {
            let removeFill = composite(spec.figmaRemoveButtonBackground, over: .uiBackground, dark: scheme.dark)
            let removeText = rgb(spec.figmaRemoveButtonText, dark: scheme.dark)
            XCTAssertGreaterThanOrEqual(contrast(removeText, removeFill), 4.5,
                                        "\(scheme.name) remove label: \(String(format: "%.2f", contrast(removeText, removeFill))):1")
        }
    }

    func testFilledAndOutlineButtonsMeetContrastIncludingDisabled() {
        for scheme in schemes {
            assertContrast(PrimaryFilledButtonStyle.labelColor, over: .uiAccentDeep, dark: scheme.dark, atLeast: 4.5,
                           "\(scheme.name) primary button label")
            assertContrast(.uiAccentPrimary, over: .uiSurface, dark: scheme.dark, atLeast: 4.5, "\(scheme.name) outline button label")
            // A disabled button is the whole control at reduced opacity over the page background.
            let alpha = AppButtonTokens.disabledOpacity
            let fill = composite(.uiAccentDeep, alpha: alpha, over: .uiBackground, dark: scheme.dark)
            let label = composite(PrimaryFilledButtonStyle.labelColor, alpha: alpha, over: .uiBackground, dark: scheme.dark)
            XCTAssertGreaterThanOrEqual(contrast(label, fill), 3.0, "\(scheme.name) disabled primary label")
        }
    }

    func testTabItemsMeetContrastAndSelectionIsNotColorOnly() {
        let spec = TabBarFigmaSpec()
        for scheme in schemes {
            assertContrast(spec.selectedIconColor, over: spec.backgroundColor, dark: scheme.dark, atLeast: 4.5,
                           "\(scheme.name) selected tab")
            let unselected = composite(
                spec.unselectedIconColor, alpha: spec.unselectedOpacity, over: spec.backgroundColor, dark: scheme.dark
            )
            XCTAssertGreaterThanOrEqual(contrast(unselected, rgb(spec.backgroundColor, dark: scheme.dark)), 4.5,
                                        "\(scheme.name) unselected tab label")
        }
        for tab in CustomTabBar.tabs {
            XCTAssertNotEqual(tab.symbolName, tab.selectedSymbolName, "\(tab.label) selection changes the glyph, not just its colour")
        }
    }

    func testBadgesAndControlBoundariesMeetContrast() {
        for scheme in schemes {
            assertContrast(.retentionBadgeText, over: .retentionBadgeFill, dark: scheme.dark, atLeast: 4.5,
                           "\(scheme.name) retention badge")
            for surface in surfaces {
                assertContrast(.uiControlBorder, over: surface.color, dark: scheme.dark, atLeast: 3.0,
                               "\(scheme.name) control border on \(surface.name)")
            }
        }
    }

    // MARK: - Helpers

    private struct RGB { let red: Double; let green: Double; let blue: Double }

    private func rgb(_ color: Color, dark: Bool, alpha: UnsafeMutablePointer<CGFloat>? = nil) -> RGB {
        let traits = UITraitCollection(userInterfaceStyle: dark ? .dark : .light)
        let resolved = UIColor(color).resolvedColor(with: traits)
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, opacity: CGFloat = 0
        resolved.getRed(&red, green: &green, blue: &blue, alpha: &opacity)
        alpha?.pointee = opacity
        return RGB(red: Double(red), green: Double(green), blue: Double(blue))
    }

    /// Composites `color` (its own alpha times `alpha`) over an opaque background.
    private func composite(_ color: Color, alpha: Double = 1, over background: Color, dark: Bool) -> RGB {
        var ownAlpha: CGFloat = 1
        let top = rgb(color, dark: dark, alpha: &ownAlpha)
        let base = rgb(background, dark: dark)
        let coverage = alpha * Double(ownAlpha)
        return RGB(
            red: coverage * top.red + (1 - coverage) * base.red,
            green: coverage * top.green + (1 - coverage) * base.green,
            blue: coverage * top.blue + (1 - coverage) * base.blue
        )
    }

    private func luminance(_ color: RGB) -> Double {
        func linear(_ channel: Double) -> Double {
            channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(color.red) + 0.7152 * linear(color.green) + 0.0722 * linear(color.blue)
    }

    private func contrast(_ first: RGB, _ second: RGB) -> Double {
        let lighter = max(luminance(first), luminance(second))
        let darker = min(luminance(first), luminance(second))
        return (lighter + 0.05) / (darker + 0.05)
    }

    private func assertContrast(_ foreground: Color, over background: Color, dark: Bool, atLeast minimum: Double,
                                _ label: String, file: StaticString = #filePath, line: UInt = #line) {
        let fg = composite(foreground, over: background, dark: dark)
        let bg = rgb(background, dark: dark)
        let ratio = contrast(fg, bg)
        XCTAssertGreaterThanOrEqual(ratio, minimum, "\(label): \(String(format: "%.2f", ratio)):1", file: file, line: line)
    }
}
#endif
