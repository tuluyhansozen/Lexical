import LexicalCore
import SwiftUI

struct ReportButton: View {
    @Environment(ArticleService.self) private var service
    let article: Article
    @State private var isChoosing = false
    @State private var isAnswered = false
    @State private var answer: LocalizedStringKey = ""

    private static let reasons = ["It's wrong or misleading", "It's offensive or upsetting", "The English is bad"]

    var body: some View {
        Button("Report", systemImage: "exclamationmark.bubble") { isChoosing = true }
            .confirmationDialog("What's wrong with this article?", isPresented: $isChoosing, titleVisibility: .visible) {
                ForEach(Self.reasons, id: \.self) { reason in
                    Button(reason) {
                        Task { await report(reason) }
                    }
                }
            }
            .alert(answer, isPresented: $isAnswered) {
                Button("OK") {}
            }
    }

    private func report(_ reason: String) async {
        do {
            try await service.report(article, reason: reason)
            answer = "Thank you. Your report has been sent."
        } catch {
            answer = ArticleProblem(error).message
        }
        isAnswered = true
    }
}
