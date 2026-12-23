import XCTest
import LexicalCore
@testable import Lexical

@MainActor
final class ArticleServiceViewModelTests: XCTestCase {
    func testUnconfiguredAppDoesNotGenerateMockArticles() async {
        let model = ArticlesViewModel(configuration: nil)
        let article = await model.generateNewArticle(profile: InterestProfile(selectedTags: ["Science"]), targetWords: ["insight"])
        XCTAssertNil(article)
        XCTAssertEqual(model.lastGenerationError, .misconfigured("no article service endpoint"))
        XCTAssertFalse(model.isGenerating)
    }
}
