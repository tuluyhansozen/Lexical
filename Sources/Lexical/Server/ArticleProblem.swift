import SwiftUI

/// Why the server didn't do what the app asked.
enum ArticleProblem: Error {
    case offline, signedOut, failed
    /// The article isn't finished, so the app asks again.
    case stillWriting
    /// Too many tries today.
    case refused
    /// The server still sees the last article as the current one.
    case tooEarly

    init(_ error: any Error) {
        self = error as? ArticleProblem ?? (error is URLError ? .offline : .failed)
    }

    var message: LocalizedStringKey {
        switch self {
        case .offline: "The server can't be reached. Check your connection, then try again."
        case .signedOut: "You're signed out. Sign in again to get your article."
        case .failed: "That didn't work. Try again in a moment."
        case .stillWriting: "Your article is taking longer than usual. Try again in a few minutes."
        case .refused: "No more articles can be written today. Try again tomorrow."
        case .tooEarly: "Your next article isn't ready yet. Try again later."
        }
    }
}
