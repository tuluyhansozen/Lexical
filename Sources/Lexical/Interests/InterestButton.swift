import LexicalCore
import SwiftUI

/// Turns one interest on or off.
struct InterestButton: View {
    let interest: Interest
    let isChosen: Bool
    let action: () -> Void
    @ScaledMetric private var iconWidth = 24

    var body: some View {
        Button(action: action) {
            Label(interest.title, systemImage: isChosen ? "checkmark" : interest.systemImage)
                .labelReservedIconWidth(iconWidth)
                .multilineTextAlignment(.leading)
                .foregroundStyle(isChosen ? .white : Color(.ink))
                .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                .padding(12)
                .background(isChosen ? Color(.buttonFill) : Color(.card), in: .rect(cornerRadius: 16))
                .contentShape(.rect(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: isChosen)
    }
}
