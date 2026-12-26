import SwiftUI

struct LaunchView: View {
    let launch: AppLaunch

    var body: some View {
        switch launch.state {
        case .ready(let store):
            RootView()
                .handlesSaveErrors()
                .environment(store)
                .environment(launch.speaker)
                .environment(launch.premium)
                .environment(launch.articles)
                .task { await launch.premium.followChanges() }
        case .failed:
            LaunchFailedView(retry: launch.open)
        }
    }
}
