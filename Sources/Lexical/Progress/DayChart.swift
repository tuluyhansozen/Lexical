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
                AxisMarks(values: labelledDays) { _ in
                    AxisValueLabel(format: .dateTime.day(), anchor: .top)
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

    /// Noon, the middle of a day's bar. A long chart labels every third day, today included.
    private var labelledDays: [Date] {
        let step = days.count > 7 ? 3 : 1
        return stride(from: days.count - 1, through: 0, by: -step).compactMap {
            Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: days[$0].day)
        }
    }
}
