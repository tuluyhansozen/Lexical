import SwiftUI
import UIKit

/// The iPhone's own dictionary, which brings its own Done button.
struct SystemDictionary: UIViewControllerRepresentable {
    let word: String

    func makeUIViewController(context: Context) -> UIReferenceLibraryViewController {
        UIReferenceLibraryViewController(term: word)
    }

    func updateUIViewController(_ controller: UIReferenceLibraryViewController, context: Context) {}
}
