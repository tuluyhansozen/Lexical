import SwiftUI

public enum MotionTokens {
    public static let quick: Double = 0.18
    public static let standard: Double = 0.22
    public static let emphasis: Double = 0.24

    /// The app's animations, gated by the learner's Reduce Motion setting.
    /// Under Reduce Motion, movement becomes an instant state change and
    /// scale/spring effects become crossfades.
    public static func animation(_ duration: Double = standard, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .easeInOut(duration: duration)
    }

    public static func spring(response: Double = 0.32, dampingFraction: Double = 0.84, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .spring(response: response, dampingFraction: dampingFraction)
    }

    public static func transition(_ transition: AnyTransition, reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : transition
    }
}
