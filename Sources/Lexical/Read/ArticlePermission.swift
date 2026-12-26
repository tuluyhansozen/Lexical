import SwiftUI

/// Says what is sent for an article and asks for permission, then signs in.
struct ArticlePermission: View {
    @Environment(\.dismiss) private var dismiss
    let onSignIn: () -> Void
    @State private var isAllowed = false

    var body: some View {
        CardScreen {
            VStack(alignment: .leading, spacing: 24) {
                if isAllowed {
                    title("Sign in to get your articles")
                    Text("Your account keeps your articles and how often you get one. The app doesn't ask Apple for your name or email.")
                        .foregroundStyle(Color(.softInk))
                } else {
                    title("Before your first article")
                    facts
                }
            }
            .foregroundStyle(Color(.ink))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 20)
        } buttons: {
            if isAllowed {
                AppleSignIn {
                    dismiss()
                    onSignIn()
                }
            } else {
                PrimaryButton("Allow") { isAllowed = true }
            }
            SecondaryButton("Not Now") { dismiss() }
        }
    }

    @ViewBuilder private var facts: some View {
        IconRow(
            title: "An AI writes it",
            detail: "Your level, your interests and the words you're learning are sent to Claude, an AI by the company Anthropic.",
            systemImage: "sparkles"
        )
        IconRow(
            title: "It doesn't learn who you are",
            detail: "Your name and email are never sent.",
            systemImage: "person.slash"
        )
        IconRow(
            title: "It can be wrong",
            detail: "Every article is checked by a computer, not by a person. You can report a bad one.",
            systemImage: "exclamationmark.bubble"
        )
    }

    private func title(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.serifTitle)
            .accessibilityAddTraits(.isHeader)
    }
}
