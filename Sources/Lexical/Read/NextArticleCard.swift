import LexicalCore
import SwiftUI

/// Gets the next article, or says what is still missing for it.
struct NextArticleCard: View {
    @Environment(LearningStore.self) private var store
    @Environment(ArticleService.self) private var service
    @Environment(Premium.self) private var premium
    @State private var isAskingPermission = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if service.isWriting {
                HStack(spacing: 12) {
                    ProgressView()
                    title("Writing your article")
                }
                detail("This takes a minute or two. You can use the rest of the app in the meantime.")
            } else if store.wordsUntilFirstArticle > 0 {
                title("An article with your words")
                detail("Add ^[\(store.wordsUntilFirstArticle) more word](inflect: true), and you get an article that uses the words you're learning.")
            } else {
                title("An article with your words")
                detail("It is written for you, at your level, about something you like and with words you're learning.")
                if let problem = service.problem {
                    Label {
                        Text(problem.message)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle")
                    }
                    .foregroundStyle(Color(.ink))
                }
                PrimaryButton(service.problem == nil ? "Write My Article" : "Try Again", action: start)
            }
        }
        .cardSurface()
        .sheet(isPresented: $isAskingPermission) {
            ArticlePermission(onSignIn: write)
        }
    }

    private func title(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.system(.title2, design: .serif, weight: .semibold))
            .foregroundStyle(Color(.ink))
            .accessibilityAddTraits(.isHeader)
    }

    private func detail(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .foregroundStyle(Color(.softInk))
    }

    /// The learner signs in only after allowing what is sent, so being signed
    /// in means that they have allowed it.
    private func start() {
        if service.isSignedIn {
            write()
        } else {
            isAskingPermission = true
        }
    }

    private func write() {
        service.writeArticle(for: store, purchase: premium.proof)
    }
}
