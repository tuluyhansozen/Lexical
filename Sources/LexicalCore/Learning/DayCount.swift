import Foundation

/// A number of reviews on one day, for the progress charts.
public struct DayCount: Identifiable, Equatable, Sendable {
    public let day: Date
    public let count: Int
    public var id: Date { day }
}
