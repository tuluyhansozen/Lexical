import SwiftUI

struct MainTabs: View {
    @Binding var isRoutineOpen: Bool

    var body: some View {
        TabView {
            Tab("Today", systemImage: "sun.max") {
                TodayView(isRoutineOpen: $isRoutineOpen)
            }
            Tab("Explore", systemImage: "leaf") {
                ExploreView()
            }
            Tab("My Words", systemImage: "text.book.closed") {
                MyWordsView()
            }
            Tab("Progress", systemImage: "chart.bar") {
                LearningProgressView()
            }
        }
    }
}
