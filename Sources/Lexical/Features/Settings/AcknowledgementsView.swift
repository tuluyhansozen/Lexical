import SwiftUI
import LexicalCore

/// Data sources and their licence notices, read from Acknowledgements.plist.
struct AcknowledgementsView: View {
    struct Entry: Decodable, Identifiable {
        let id: String
        let title: String
        let notice: String
        let license: String
        /// A string: PropertyListDecoder has no string-to-URL conversion.
        let licenseURL: String
    }

    static func load(from bundle: Bundle = .main) -> [Entry] {
        guard let url = bundle.url(forResource: "Acknowledgements", withExtension: "plist"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? PropertyListDecoder().decode([Entry].self, from: data)) ?? []
    }

    private let entries = Self.load()

    var body: some View {
        List(entries) { entry in
            VStack(alignment: .leading, spacing: LayoutTokens.spacing8) {
                Text(verbatim: entry.title)
                    .font(.ui(.body, weight: .semibold))
                    .foregroundStyle(Color.uiTextPrimary)
                    .accessibilityAddTraits(.isHeader)
                // Source notices are legal text; they stay in the licensor's wording.
                Text(verbatim: entry.notice)
                    .font(.captionText)
                    .foregroundStyle(Color.uiTextSecondary)
                if let url = URL(string: entry.licenseURL) {
                    Link(destination: url) {
                        Text(verbatim: entry.license)
                            .font(.captionText)
                    }
                    .accessibilityHint("Opens the license in Safari.")
                }
            }
            .padding(.vertical, LayoutTokens.spacing8)
            .accessibilityIdentifier("acknowledgements.\(entry.id)")
        }
        .navigationTitle("Acknowledgements")
        .accessibilityIdentifier("settings.acknowledgements")
    }
}
