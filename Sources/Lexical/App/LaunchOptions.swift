import Foundation
import LexicalCore
import UIKit

/// Where progress is stored, what day it is, who has Premium and which server
/// writes articles. Debug builds
/// can change them, so that automated tests can skip days without touching
/// real progress.
struct LaunchOptions {
    var storeURL = Storage.defaultURL
    var now: () -> Date = { .now }
    var isMuted = false
    /// Whether the learner has Premium, or nil to ask the App Store.
    var isPremium: Bool?
    var server: any ArticleServer = SupabaseServer()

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
    /// `-testStore <name>` uses a separate file and a fixed date at noon,
    /// `-resetStore YES` empties the file and `-dayOffset <days>` moves the date.
    /// `-premium YES` or `NO` replaces the answer of the App Store and
    /// `-signedIn YES` starts with an account. Articles come from a `TestServer`.
    private mutating func applyTestArguments() {
        let arguments = UserDefaults.standard
        guard let name = arguments.string(forKey: "testStore") else { return }

        let folder = URL.temporaryDirectory.appending(path: name)
        if arguments.bool(forKey: "resetStore") {
            try? FileManager.default.removeItem(at: folder)
        }
        let date = DateComponents(year: 2027, month: 1, day: 4 + arguments.integer(forKey: "dayOffset"), hour: 12)
        let testDate = Calendar.current.date(from: date) ?? .now
        storeURL = folder.appending(path: "Learning.store")
        now = { testDate }
        isMuted = true
        server = TestServer(isSignedIn: arguments.bool(forKey: "signedIn"), now: now)
        if arguments.object(forKey: "premium") != nil { isPremium = arguments.bool(forKey: "premium") }
        UIView.setAnimationsEnabled(false)
    }
}
#endif
