import SwiftUI

/// Width rules for regular-width layouts (iPad, wide split views). Phones and
/// compact splits are narrower than every limit, so they keep full width.
public enum AdaptiveLayout {
    /// About 70 characters of body text: reading, recall, settings, stats, forms.
    public static let readableWidth: CGFloat = 680
    /// Card lists, which become grids inside this width.
    public static let contentWidth: CGFloat = 1000
    /// Narrowest a card column may get before the grid drops a column; fits
    /// the 288pt a one-third iPad split leaves after padding.
    public static let cardMinimumWidth: CGFloat = 280
    public static let gridSpacing: CGFloat = 16
    /// Recall cards stop growing on tall screens.
    public static let recallCardMaxHeight: CGFloat = 520

    public static var cardColumns: [GridItem] {
        [GridItem(.adaptive(minimum: cardMinimumWidth), spacing: gridSpacing, alignment: .top)]
    }

    /// Columns `cardColumns` produces for a container `width` wide.
    public static func cardColumnCount(for width: CGFloat) -> Int {
        let usable = min(width, contentWidth)
        return max(1, Int((usable + gridSpacing) / (cardMinimumWidth + gridSpacing)))
    }
}

extension View {
    /// Centres the view and caps its width; narrower containers use all of it.
    public func adaptiveWidth(_ maxWidth: CGFloat = AdaptiveLayout.readableWidth) -> some View {
        frame(maxWidth: maxWidth)
            .frame(maxWidth: .infinity)
    }
}
