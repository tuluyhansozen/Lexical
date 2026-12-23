import SwiftUI
import LexicalCore

struct ActivityGridWeek: View {
    let points: [HeatmapPoint]
    let differentiateWithoutColor: Bool
    // Cells and labels follow Dynamic Type instead of fixed points.
    @ScaledMetric(relativeTo: .body) private var cellSize: CGFloat = 36
    @ScaledMetric(relativeTo: .caption2) private var labelSize: CGFloat = 10
    @ScaledMetric(relativeTo: .body) private var countSize: CGFloat = 16

    // Map counts to relative heights or predefined levels (0...4)
    var body: some View {
        HStack(alignment: .bottom, spacing: 6) {
            ForEach(0..<max(7, points.count), id: \.self) { index in
                if index < points.count {
                    let point = points[index]
                    let level = countToLevel(point.count)

                    VStack(spacing: 6) {
                        Text(dayLabel(from: point.date))
                            .scaledSystemFont(size: labelSize, weight: .medium, design: .rounded)
                            .foregroundStyle(Color.uiTextSecondary)
                            .accessibilityHidden(true)

                        ZStack {
                            if #available(iOS 26, macOS 16, *) {
                                Color.clear
                                    .glassEffect(.regular.tint(color(for: level)), in: .rect(cornerRadius: 6))
                                    .overlay {
                                        if differentiateWithoutColor, level > 0 {
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .stroke(Color.uiTextPrimary.opacity(0.65), lineWidth: 0.6)
                                        }
                                    }
                            } else {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(color(for: level))
                                    .overlay {
                                        if differentiateWithoutColor, level > 0 {
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .stroke(Color.uiTextPrimary.opacity(0.65), lineWidth: 0.6)
                                        }
                                    }
                            }

                            if point.count > 0 {
                                Text("\(point.count)")
                                    .scaledSystemFont(size: countSize, weight: .medium, design: .rounded)
                                    .foregroundStyle(textColor(for: level))
                            }
                        }
                        .frame(width: cellSize, height: cellSize)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(Color.uiSeparator.opacity(0.85), lineWidth: 0.8)
                        )
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement()
                    .accessibilityLabel("\(dayFullName(from: point.date))")
                    .accessibilityValue("\(point.count) reviews")
                } else {
                    Spacer().frame(maxWidth: .infinity)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    // Convert count to 0-4 level
    private func countToLevel(_ count: Int) -> Int {
        if count == 0 { return 0 }
        let maxCount = max(points.map(\.count).max() ?? 1, 1)
        let normalized = Double(count) / Double(maxCount)
        switch normalized {
        case ..<0.25: return 1
        case ..<0.5: return 2
        case ..<0.75: return 3
        default: return 4
        }
    }

    private func textColor(for level: Int) -> Color {
        switch level {
        case 3, 4: return .white
        case 1, 2: return Color.uiTextPrimary
        default: return .clear
        }
    }

    private func color(for level: Int) -> Color {
        switch level {
        case 0: return Color.uiSurfaceElevated
        case 1: return Color.uiAccentPrimary.opacity(0.15)
        case 2: return Color.uiAccentPrimary.opacity(0.32)
        case 3: return Color.uiAccentPrimary.opacity(0.58)
        case 4: return Color.uiAccentPrimary
        default: return Color.uiSurfaceElevated
        }
    }

    private func dayLabel(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "E"
        return String(formatter.string(from: date).prefix(1)).uppercased()
    }

    private func dayFullName(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE"
        return formatter.string(from: date)
    }
}
