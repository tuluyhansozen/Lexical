import SwiftUI

struct PremiumBenefit: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    let systemImage: String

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
        .labelReservedIconWidth(28)
        .accessibilityElement(children: .combine)
    }
}
