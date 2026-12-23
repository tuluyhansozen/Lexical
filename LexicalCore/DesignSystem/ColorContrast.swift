import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// WCAG 2.x contrast math on 6-digit sRGB hex strings, so colour tokens can be
/// asserted in tests instead of eyeballed.
public enum WCAGContrast {
    public static func ratio(_ foreground: String, over background: String) -> Double {
        let lighter = max(relativeLuminance(foreground), relativeLuminance(background))
        let darker = min(relativeLuminance(foreground), relativeLuminance(background))
        return (lighter + 0.05) / (darker + 0.05)
    }

    /// The opaque colour produced by drawing `foreground` at `alpha` over `background`.
    public static func blend(_ foreground: String, alpha: Double, over background: String) -> String {
        let top = channels(foreground)
        let base = channels(background)
        let mixed = zip(top, base).map { alpha * $0 + (1 - alpha) * $1 }
        return mixed.map { String(format: "%02X", Int(($0 * 255).rounded())) }.joined()
    }

    public static func relativeLuminance(_ hex: String) -> Double {
        let linear = channels(hex).map { channel -> Double in
            channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
    }

    /// sRGB channels in 0...1.
    static func channels(_ hex: String) -> [Double] {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        return [(value >> 16) & 0xFF, (value >> 8) & 0xFF, value & 0xFF].map { Double($0) / 255 }
    }
}

extension Color {
    /// A colour that follows the interface style, from one hex per scheme.
    public static func adaptive(light: String, dark: String) -> Color {
#if canImport(UIKit)
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light)
        })
#elseif canImport(AppKit)
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(hex: dark) : NSColor(hex: light)
        })
#else
        Color(hex: light)
#endif
    }
}
