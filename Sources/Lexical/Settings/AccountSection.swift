import SwiftUI

/// Signing out and deleting the account that the articles belong to.
struct AccountSection: View {
    @Environment(ArticleService.self) private var service
    @State private var isConfirming = false
    @State private var isDeleting = false
    @State private var problem: ArticleProblem?

    var body: some View {
        if service.isSignedIn {
            Section {
                Button("Sign Out") {
                    Task { await service.signOut() }
                }
                Button("Delete Account", role: .destructive) { isConfirming = true }
                    .disabled(isDeleting)
                    .confirmationDialog("Delete your account?", isPresented: $isConfirming, titleVisibility: .visible) {
                        Button("Delete Account", role: .destructive) {
                            Task { await delete() }
                        }
                    } message: {
                        Text("The server deletes everything it keeps about you. Your words and saved articles stay on this iPhone. A subscription goes on until you cancel it.")
                    }
            } header: {
                Text("Account for Articles")
            } footer: {
                if let problem {
                    Text(problem.message)
                        .foregroundStyle(Color(.softInk))
                }
            }
        }
    }

    private func delete() async {
        isDeleting = true
        defer { isDeleting = false }
        do {
            try await service.deleteAccount()
        } catch {
            problem = ArticleProblem(error)
        }
    }
}
