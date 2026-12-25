import SwiftUI

/// Lets the buttons of the surrounding scroll view react as soon as they are
/// touched. By default a scroll view holds each touch back for 150 ms, so a
/// quick tap shows nothing until the finger is already gone. Scrolling still
/// works when it starts on a button.
struct InstantTouches: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView { Finder() }
    func updateUIView(_ view: UIView, context: Context) {}

    private final class Finder: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            var view = superview
            while let current = view, !(current is UIScrollView) { view = current.superview }
            (view as? UIScrollView)?.delaysContentTouches = false
        }
    }
}
