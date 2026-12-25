import SwiftUI

/// A short statement with an icon in front of it.
struct IconRow: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    let systemImage: String
    @ScaledMetric(relativeTo: .headline) private var iconWidth = 28

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                Text(detail)
                    .foregroundStyle(Color(.softInk))
            }
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(Color(.accent))
        }
        .labelReservedIconWidth(iconWidth)
        .accessibilityElement(children: .combine)
    }
}
