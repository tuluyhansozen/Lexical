import SwiftUI
import LexicalCore

struct CustomTabBar: View {
    @Binding var selectedTab: Int

    private let spec = TabBarFigmaSpec()
    private let tabs = CustomTabBar.tabs
    static let tabs: [TabIconItem] = [
        .init(id: 0, symbolName: "house", selectedSymbolName: "house.fill", label: String(localized: "Learn"), testID: "tab.learn"),
        .init(id: 1, symbolName: "safari", selectedSymbolName: "safari.fill", label: String(localized: "Explore"), testID: "tab.explore"),
        .init(
            id: 2, symbolName: "menucard", selectedSymbolName: "menucard.fill",
            label: String(localized: "Practice"), testID: "tab.review"
        ),
        .init(id: 3, symbolName: "chart.bar", selectedSymbolName: "chart.bar.fill", label: String(localized: "Stats"), testID: "tab.stats"),
        .init(id: 4, symbolName: "person", selectedSymbolName: "person.fill", label: String(localized: "Profile"), testID: "tab.profile")
    ]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(tabs) { tab in
                Button {
                    withAnimation(.easeInOut(duration: spec.selectionDuration)) {
                        selectedTab = tab.id
                    }
                } label: {
                    tabIcon(tab)
                        .foregroundStyle(
                            selectedTab == tab.id
                            ? spec.selectedIconColor
                            : spec.unselectedIconColor.opacity(spec.unselectedOpacity)
                        )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .frame(minWidth: spec.minimumHitTarget, minHeight: spec.contentHeight)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .accessibilityShowsLargeContentViewer {
                    Label(tab.label, systemImage: tab.symbolName)
                }
                .accessibilityLabel(tab.label)
                .accessibilityValue(selectedTab == tab.id ? Text("Selected") : Text("Not selected"))
                .accessibilityIdentifier(tab.testID)
            }
        }
        .frame(height: spec.contentHeight)
        .adaptiveWidth(spec.maximumItemsWidth)
        .background(spec.backgroundColor)
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: spec.topCornerRadius, topTrailingRadius: spec.topCornerRadius))
        .overlay(alignment: .top) {
            Rectangle()
                .fill(spec.topBorderColor)
                .frame(height: spec.borderLineWidth)
        }
    }

    @ViewBuilder
    private func tabIcon(_ tab: TabIconItem) -> some View {
        VStack(spacing: 2) {
            Image(systemName: selectedTab == tab.id ? tab.selectedSymbolName : tab.symbolName)
                .scaledSystemFont(size: spec.iconSize, weight: .medium)
                .frame(width: spec.minimumHitTarget, height: 24, alignment: .center)

            Text(tab.label)
                .scaledSystemFont(size: 10, weight: selectedTab == tab.id ? .semibold : .regular)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(minWidth: spec.minimumHitTarget, minHeight: spec.minimumHitTarget, alignment: .center)
    }
}

struct TabBarFigmaSpec {
    let contentHeight: CGFloat = 83
    /// On wide windows the five items stay grouped instead of spreading edge to edge.
    let maximumItemsWidth: CGFloat = 600
    let minimumHitTarget: CGFloat = 44
    let topCornerRadius: CGFloat = 16
    let iconSize: CGFloat = 24
    let selectionDuration: Double = MotionTokens.quick
    let borderLineWidth: CGFloat = 0.5
    let selectedOpacity: Double = 1
    // Full opacity: a dimmed label drops below 4.5:1; selection is shown by
    // the filled glyph and label weight instead.
    let unselectedOpacity: Double = 1

    var backgroundColor: Color { .uiSurface }
    var topBorderColor: Color { .uiSeparatorHard }
    var selectedIconColor: Color { .uiAccentPrimary }
    var unselectedIconColor: Color { .uiTextSecondary }
}

struct TabIconItem: Identifiable {
    let id: Int
    let symbolName: String
    let selectedSymbolName: String
    let label: String
    let testID: String
}
