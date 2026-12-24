import SwiftUI

struct TodayPlanRow: View {
    let count: Int
    let title: LocalizedStringKey
    let systemImage: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: systemImage)
                .foregroundStyle(Color(.accent))
                .accessibilityHidden(true)
            Text(count, format: .number)
                .font(.system(.largeTitle, design: .serif, weight: .semibold))
                .foregroundStyle(Color(.ink))
            Text(title)
                .font(.title3)
                .foregroundStyle(Color(.softInk))
        }
        .accessibilityElement(children: .combine)
    }
}
