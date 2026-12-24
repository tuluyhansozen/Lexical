import Foundation
import LexicalCore
import UIKit

/// Where progress is stored and what day it is. Debug builds can change both,
/// so that automated tests can skip days without touching real progress.
struct LaunchOptions {
    var storeURL = Storage.defaultURL
    var now: () -> Date = { .now }
    var isMuted = false

    static var current: LaunchOptions {
        var options = LaunchOptions()
        #if DEBUG
        options.applyTestArguments()
        #endif
        return options
    }
}

#if DEBUG
extension LaunchOptions {
    /// `-testStore <name>` uses a separate file, `-resetStore YES` empties it
    /// and `-dayOffset <days>` moves the calendar forward.
    private mutating func applyTestArguments() {
        let arguments = UserDefaults.standard
        guard let name = arguments.string(forKey: "testStore") else { return }

        let folder = URL.temporaryDirectory.appending(path: name)
        if arguments.bool(forKey: "resetStore") {
            try? FileManager.default.removeItem(at: folder)
        }
        let offset = arguments.integer(forKey: "dayOffset")
        storeURL = folder.appending(path: "Learning.store")
        now = { Calendar.current.date(byAdding: .day, value: offset, to: .now) ?? .now }
        isMuted = true
        UIView.setAnimationsEnabled(false)
    }
}
#endif
