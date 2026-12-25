import SwiftUI

struct LongTermRecallCard: View {
    let share: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Remembered after 30 days or more")
                .font(.headline)
                .foregroundStyle(Color(.ink))
            if let share {
                Text(share, format: .percent.precision(.fractionLength(0)))
                    .font(.system(.largeTitle, design: .serif, weight: .semibold))
                    .foregroundStyle(Color(.accent))
            } else {
                Text("This appears after your first review with a gap of 30 days.")
                    .foregroundStyle(Color(.softInk))
            }
        }
        .cardSurface()
        .accessibilityElement(children: .combine)
    }
}
