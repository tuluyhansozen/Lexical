import LexicalCore
import Observation

/// Opens the word list and the learner's progress when the app starts.
@Observable
final class AppLaunch {
    enum State {
        case ready(LearningStore)
        case failed
    }

    private(set) var state = State.failed
    let speaker: Speaker
    let premium: Premium
    let articles: ArticleService
    private let options: LaunchOptions

    init(options: LaunchOptions) {
        self.options = options
        speaker = Speaker(isMuted: options.isMuted)
        premium = Premium(fixedValue: options.isPremium)
        articles = ArticleService(server: options.server)
        open()
    }

    /// Progress that cannot be opened is left untouched, never deleted, so
    /// that trying again or an update can still recover it.
    func open() {
        do {
            let store = try LearningStore(
                catalog: .builtIn(),
                container: Storage.open(at: options.storeURL),
                now: options.now
            )
            state = .ready(store)
        } catch {
            state = .failed
        }
    }
}
