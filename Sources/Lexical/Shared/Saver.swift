import Observation

/// Runs an action that saves progress, and remembers if saving failed so
/// that the screen can tell the learner.
@Observable
final class Saver {
    var hasFailed = false

    /// Returns whether the action was saved.
    @discardableResult
    func save(_ action: () throws -> Void) -> Bool {
        do {
            try action()
            return true
        } catch {
            hasFailed = true
            return false
        }
    }
}
