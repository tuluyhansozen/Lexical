import SwiftUI

/// What to tell the learner when restoring brought no Premium back.
enum RestoreResult {
    case nothingFound, failed

    var message: LocalizedStringKey {
        switch self {
        case .nothingFound: "No Premium subscription was found for your Apple Account."
        case .failed: "The App Store can't be reached. Check your connection, then try again."
        }
    }
}
