import SwiftUI

@main
struct LexicalApp: App {
    @State private var launch = AppLaunch(options: .current)

    var body: some Scene {
        WindowGroup {
            LaunchView(launch: launch)
        }
    }
}
