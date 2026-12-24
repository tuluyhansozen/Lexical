import Charts
import LexicalCore
import SwiftUI

struct DayChart: View {
    let title: LocalizedStringKey
    let days: [DayCount]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(.headline)
                .foregroundStyle(Color(.ink))
            Chart(days) { day in
                BarMark(
                    x: .value("Day", day.day, unit: .day),
                    y: .value("Words", day.count),
                    width: .ratio(0.7)
                )
                .cornerRadius(4)
                .foregroundStyle(Color(.accent))
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: days.count > 7 ? 3 : 1)) { _ in
                    AxisValueLabel(format: .dateTime.day(), centered: true)
                }
            }
            .chartYScale(domain: 0...max(5, days.map(\.count).max() ?? 0))
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                    AxisGridLine()
                    AxisValueLabel()
                }
            }
            .frame(height: 140)
        }
        .cardSurface()
    }
}
