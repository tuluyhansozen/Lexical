import SwiftUI
#if canImport(UIKit)
import UIKit
#endif
import LexicalCore

#if canImport(UIKit)
/// Native `UITextView` reader. It stays one accessible text element so
/// continuous reading, Braille, selection, and the character/word/line rotors
/// keep working; a custom String(localized: "Vocabulary words") rotor and an "Open selected word
/// details" action give VoiceOver word access without coordinate tapping.
struct ReaderTextView: UIViewRepresentable {
    let text: String
    let tokens: [ReaderToken]
    var textScale: Double = 1.0
    let onWordTap: (ReaderToken) -> Void

    func makeUIView(context: Context) -> UITextView {
        let textView = ReaderUITextView()
        textView.isEditable = false
        textView.isSelectable = true
        // The outer SwiftUI ScrollView is the only scrolling container.
        textView.isScrollEnabled = false
        textView.backgroundColor = .clear
        textView.adjustsFontForContentSizeCategory = true
        textView.textContainerInset = UIEdgeInsets(top: 16, left: 20, bottom: 16, right: 20)
        textView.accessibilityLabel = String(localized: "Article content")
        textView.accessibilityHint = String(localized: "Use the Vocabulary words rotor, then Open selected word details.")
        textView.accessibilityIdentifier = "reader.text"

        let tapGesture = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        textView.addGestureRecognizer(tapGesture)
        context.coordinator.install(on: textView)
        return textView
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        textView.attributedText = createAttributedText()
        context.coordinator.tokens = tokens
        context.coordinator.onWordTap = onWordTap
        textView.invalidateIntrinsicContentSize()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView textView: UITextView, context: Context) -> CGSize? {
        let width = proposal.width ?? UIScreen.main.bounds.width
        let fitted = textView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: fitted.height)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(tokens: tokens, onWordTap: onWordTap)
    }

    private func createAttributedText() -> NSAttributedString {
        let attributedString = NSMutableAttributedString(string: text)

        let paragraphStyle = NSMutableParagraphStyle()
        let preferredFont = UIFont.preferredFont(forTextStyle: .body)
        let baseFont = preferredFont.withSize(preferredFont.pointSize * textScale)
        paragraphStyle.lineSpacing = 10 * textScale
        paragraphStyle.paragraphSpacing = 16

        attributedString.addAttributes([
            .font: baseFont,
            .foregroundColor: UIColor(Color.readerBodyText),
            .paragraphStyle: paragraphStyle,
            .kern: Font.bodyTextTracking
        ], range: NSRange(location: 0, length: attributedString.length))

        let highlightColor = UIColor(Color.vocabHighlight)
        let mediumFont = UIFont.systemFont(ofSize: baseFont.pointSize, weight: .medium)
        for token in tokens {
            let emphasis = ReaderTokenStyle.emphasis(for: token)
            var attributes: [NSAttributedString.Key: Any] = [:]
            if emphasis.usesHighlightColor { attributes[.foregroundColor] = highlightColor }
            if emphasis.mediumWeight { attributes[.font] = mediumFont }
            if emphasis.underlined {
                var style: NSUnderlineStyle = .single
                if emphasis.dottedUnderline { style.insert(.patternDot) }
                attributes[.underlineStyle] = style.rawValue
                attributes[.underlineColor] = highlightColor
            }
            if emphasis.highlightedBackground {
                attributes[.backgroundColor] = highlightColor.withAlphaComponent(0.14)
            }
            guard !attributes.isEmpty, NSMaxRange(token.nsRange) <= attributedString.length else { continue }
            attributedString.addAttributes(attributes, range: token.nsRange)
        }

        return attributedString
    }

    final class Coordinator: NSObject {
        var tokens: [ReaderToken]
        var onWordTap: (ReaderToken) -> Void
        private weak var textView: UITextView?

        init(tokens: [ReaderToken], onWordTap: @escaping (ReaderToken) -> Void) {
            self.tokens = tokens
            self.onWordTap = onWordTap
        }

        func install(on textView: UITextView) {
            self.textView = textView
            textView.accessibilityCustomRotors = [
                UIAccessibilityCustomRotor(name: String(localized: "Vocabulary words")) { [weak self] predicate in
                    self?.rotorResult(for: predicate)
                }
            ]
            textView.accessibilityCustomActions = [
                UIAccessibilityCustomAction(name: String(localized: "Open selected word details")) { [weak self] _ in
                    self?.openSelectedWord() ?? false
                }
            ]
        }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let textView = gesture.view as? UITextView else { return }
            let position = textView.closestPosition(to: gesture.location(in: textView)) ?? textView.beginningOfDocument
            let offset = textView.offset(from: textView.beginningOfDocument, to: position)
            // Punctuation, whitespace, and function words have no token: nothing happens.
            guard let token = ReaderAccessibilityModel.token(at: offset, in: tokens) else { return }
            onWordTap(token)
        }

        private func openSelectedWord() -> Bool {
            guard let textView, let token = ReaderAccessibilityModel.token(at: textView.selectedRange.location, in: tokens) else {
                UIAccessibility.post(notification: .announcement, argument: String(localized: "No vocabulary word is selected."))
                return false
            }
            onWordTap(token)
            return true
        }

        private func rotorResult(for predicate: UIAccessibilityCustomRotorSearchPredicate) -> UIAccessibilityCustomRotorItemResult? {
            guard let textView else { return nil }
            let current = predicate.currentItem.targetRange.map { range in
                NSRange(
                    location: textView.offset(from: textView.beginningOfDocument, to: range.start),
                    length: textView.offset(from: range.start, to: range.end)
                )
            }
            let rotor = ReaderAccessibilityModel.rotorTokens(tokens)
            guard let token = ReaderAccessibilityModel.next(
                after: current, forward: predicate.searchDirection == .next, in: rotor
            ), let range = textRange(for: token.nsRange, in: textView) else { return nil }

            textView.selectedTextRange = range
            UIAccessibility.post(notification: .announcement, argument: ReaderAccessibilityModel.announcement(for: token))
            return UIAccessibilityCustomRotorItemResult(targetElement: textView, targetRange: range)
        }

        private func textRange(for nsRange: NSRange, in textView: UITextView) -> UITextRange? {
            guard let start = textView.position(from: textView.beginningOfDocument, offset: nsRange.location),
                  let end = textView.position(from: start, offset: nsRange.length) else { return nil }
            return textView.textRange(from: start, to: end)
        }
    }
}

/// Reports its content height so the SwiftUI layout sizes it instead of
/// letting it scroll internally.
private final class ReaderUITextView: UITextView {
    override var intrinsicContentSize: CGSize {
        let width = bounds.width > 0 ? bounds.width : UIScreen.main.bounds.width
        return sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
    }
}
#else
struct ReaderTextView: View {
    let text: String
    let tokens: [ReaderToken]
    var textScale: Double = 1.0
    let onWordTap: (ReaderToken) -> Void

    var body: some View {
        Text(text)
            .font(.body)
            .foregroundStyle(.primary)
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .onAppear {
                _ = tokens
                _ = onWordTap
            }
    }
}
#endif
