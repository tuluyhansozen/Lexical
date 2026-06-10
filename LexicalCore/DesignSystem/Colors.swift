import SwiftUI
#if canImport(UIKit)
import UIKit
#endif
#if canImport(AppKit)
import AppKit
#endif

extension Color {
    // MARK: - Accent — Refined Sage Green

    public static var uiAccentPrimary: Color {
#if canImport(UIKit)
        Color(uiColor: UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark ? UIColor(hex: "7BAF8C") : UIColor(hex: "4F735C")
        })
#elseif canImport(AppKit)
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? NSColor(hex: "7BAF8C") : NSColor(hex: "4F735C")
        })
#else
        Color(hex: "4F735C")
#endif
    }

    public static var uiAccentDeep: Color {
#if canImport(UIKit)
        Color(uiColor: UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark ? UIColor(hex: "5E8A6C") : UIColor(hex: "3B5646")
        })
#elseif canImport(AppKit)
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? NSColor(hex: "5E8A6C") : NSColor(hex: "3B5646")
        })
#else
        Color(hex: "3B5646")
#endif
    }

    // Lower-emphasis upsell tint to avoid competing with primary learning actions.
    public static var upsellTint: Color { uiAccentPrimary.opacity(0.14) }

    // MARK: - Backgrounds — Warm Paper

    public static var uiBackground: Color {
#if canImport(UIKit)
        Color(uiColor: UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark ? UIColor(hex: "1A1D1B") : UIColor(hex: "FAF8F5")
        })
#elseif canImport(AppKit)
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? NSColor(hex: "1A1D1B") : NSColor(hex: "FAF8F5")
        })
#else
        Color(hex: "FAF8F5")
#endif
    }

    public static var uiSurface: Color {
#if canImport(UIKit)
        Color(uiColor: UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark ? UIColor(hex: "242824") : UIColor.white
        })
#elseif canImport(AppKit)
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? NSColor(hex: "242824") : .white
        })
#else
        .white
#endif
    }

    public static var uiSurfaceElevated: Color {
#if canImport(UIKit)
        Color(uiColor: UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark ? UIColor(hex: "2E332E") : UIColor.white
        })
#elseif canImport(AppKit)
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? NSColor(hex: "2E332E") : .white
        })
#else
        .white
#endif
    }

    // MARK: - Text — High Contrast, Warm

    public static var uiTextPrimary: Color {
#if canImport(UIKit)
        Color(uiColor: UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark ? UIColor(hex: "EDE9E3") : UIColor(hex: "1A1A1A")
        })
#elseif canImport(AppKit)
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? NSColor(hex: "EDE9E3") : NSColor(hex: "1A1A1A")
        })
#else
        Color(hex: "1A1A1A")
#endif
    }

    public static var uiTextSecondary: Color {
#if canImport(UIKit)
        Color(uiColor: UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark ? UIColor(hex: "9B9890") : UIColor(hex: "6B7280")
        })
#elseif canImport(AppKit)
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? NSColor(hex: "9B9890") : NSColor(hex: "6B7280")
        })
#else
        Color(hex: "6B7280")
#endif
    }

    public static var uiTextTertiary: Color {
#if canImport(UIKit)
        Color(uiColor: UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark ? UIColor(hex: "6B685F") : UIColor(hex: "9CA3AF")
        })
#elseif canImport(AppKit)
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? NSColor(hex: "6B685F") : NSColor(hex: "9CA3AF")
        })
#else
        Color(hex: "9CA3AF")
#endif
    }

    // MARK: - UI Elements

    public static var uiSeparator: Color {
#if canImport(UIKit)
        Color(uiColor: UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark ? UIColor.white.withAlphaComponent(0.08) : UIColor.black.withAlphaComponent(0.06)
        })
#elseif canImport(AppKit)
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? NSColor.white.withAlphaComponent(0.08) : NSColor.black.withAlphaComponent(0.06)
        })
#else
        Color.black.opacity(0.06)
#endif
    }

    // MARK: - Grade Buttons — Muted, Sophisticated

    public static var gradeAgain: Color {
#if canImport(UIKit)
        Color(uiColor: UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark ? UIColor(hex: "E85555") : UIColor(hex: "DC3535")
        })
#elseif canImport(AppKit)
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? NSColor(hex: "E85555") : NSColor(hex: "DC3535")
        })
#else
        Color(hex: "DC3535")
#endif
    }

    public static var gradeHard: Color {
#if canImport(UIKit)
        Color(uiColor: UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark ? UIColor(hex: "E5A43A") : UIColor(hex: "D98E1F")
        })
#elseif canImport(AppKit)
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? NSColor(hex: "E5A43A") : NSColor(hex: "D98E1F")
        })
#else
        Color(hex: "D98E1F")
#endif
    }

    public static var gradeGood: Color {
#if canImport(UIKit)
        Color(uiColor: UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark ? UIColor(hex: "4A9EDB") : UIColor(hex: "2987CF")
        })
#elseif canImport(AppKit)
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? NSColor(hex: "4A9EDB") : NSColor(hex: "2987CF")
        })
#else
        Color(hex: "2987CF")
#endif
    }

    public static var gradeEasy: Color {
#if canImport(UIKit)
        Color(uiColor: UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark ? UIColor(hex: "4D9145") : UIColor(hex: "387633")
        })
#elseif canImport(AppKit)
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? NSColor(hex: "4D9145") : NSColor(hex: "387633")
        })
#else
        Color(hex: "387633")
#endif
    }

    // MARK: - Vocabulary State Semantics

    public static var stateKnown: Color {
#if canImport(UIKit)
        Color(uiColor: UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark ? UIColor(hex: "5A8A6B") : UIColor(hex: "3E664F")
        })
#elseif canImport(AppKit)
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? NSColor(hex: "5A8A6B") : NSColor(hex: "3E664F")
        })
#else
        Color(hex: "3E664F")
#endif
    }

    public static var stateLearning: Color {
#if canImport(UIKit)
        Color(uiColor: UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark ? UIColor(hex: "7BA08A") : UIColor(hex: "5E7D69")
        })
#elseif canImport(AppKit)
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? NSColor(hex: "7BA08A") : NSColor(hex: "5E7D69")
        })
#else
        Color(hex: "5E7D69")
#endif
    }

    public static var stateNew: Color {
#if canImport(UIKit)
        Color(uiColor: UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark ? UIColor(hex: "97B2A3") : UIColor(hex: "7F9687")
        })
#elseif canImport(AppKit)
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? NSColor(hex: "97B2A3") : NSColor(hex: "7F9687")
        })
#else
        Color(hex: "7F9687")
#endif
    }
    // MARK: - Semantic Colors

    public static var uiSuccess: Color {
#if canImport(UIKit)
        Color(uiColor: UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark ? UIColor(hex: "45A46A") : UIColor(hex: "2F8A53")
        })
#elseif canImport(AppKit)
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? NSColor(hex: "45A46A") : NSColor(hex: "2F8A53")
        })
#else
        Color(hex: "2F8A53")
#endif
    }

    public static var uiWarning: Color {
#if canImport(UIKit)
        Color(uiColor: UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark ? UIColor(hex: "C58838") : UIColor(hex: "A36A22")
        })
#elseif canImport(AppKit)
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? NSColor(hex: "C58838") : NSColor(hex: "A36A22")
        })
#else
        Color(hex: "A36A22")
#endif
    }

    public static var uiDanger: Color {
#if canImport(UIKit)
        Color(uiColor: UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark ? UIColor(hex: "C46060") : UIColor(hex: "A54646")
        })
#elseif canImport(AppKit)
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? NSColor(hex: "C46060") : NSColor(hex: "A54646")
        })
#else
        Color(hex: "A54646")
#endif
    }

    // Explicit tertiary text token used by text-link actions.
    public static var tertiaryActionText: Color { uiTextTertiary }

    // MARK: - Figma-Specific Tokens

    /// Recall progress bar track — Figma #363B36
    public static var progressTrack: Color { Color(hex: "363B36") }

    /// Card border stroke — Figma rgba(237,233,227,0.04)
    public static var cardBorder: Color { Color(hex: "EDE9E3").opacity(0.04) }

    /// Hard separator for tab bar border, sheet handle — Figma #3E433E
    public static var uiSeparatorHard: Color { Color(hex: "3E433E") }

    /// Article reader body text — Figma #364153
    public static var readerBodyText: Color { Color(hex: "364153") }

    /// Vocabulary highlight text — Figma #4F735C (accent-tinted word highlight)
    public static var vocabHighlight: Color { Color(hex: "4F735C") }

    /// Dark content on colored node backgrounds — Figma #242824
    public static var nodeContentDark: Color { Color(hex: "242824") }

    /// Card inner divider — Figma rgba(237,233,227,0.06)
    public static var cardDivider: Color { Color(hex: "EDE9E3").opacity(0.06) }
}

extension Color {
    public init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (1, 1, 1, 0)
        }
        
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue:  Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

// MARK: - Platform Color Extensions
#if canImport(UIKit)
extension UIColor {
    convenience init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (1, 1, 1, 0)
        }
        
        self.init(
            red: CGFloat(r) / 255,
            green: CGFloat(g) / 255,
            blue:  CGFloat(b) / 255,
            alpha: CGFloat(a) / 255
        )
    }
}
#endif

#if canImport(AppKit)
extension NSColor {
    convenience init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3:
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6:
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8:
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 255, 255, 255)
        }

        self.init(
            red: CGFloat(r) / 255,
            green: CGFloat(g) / 255,
            blue: CGFloat(b) / 255,
            alpha: CGFloat(a) / 255
        )
    }
}
#endif
