import SwiftUI

struct MainTabs: View {
    let startRoutine: () -> Void

    var body: some View {
        TabView {
            Tab("Today", systemImage: "sun.max") {
                TodayView(startRoutine: startRoutine)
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
