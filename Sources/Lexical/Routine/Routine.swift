import LexicalCore
import Observation

/// Leads the learner through one sitting: review, learn, practice, finish.
@Observable
final class Routine: Identifiable {
    enum Step {
        case review, learn, practice, finish
    }

    private(set) var step = Step.review
    private(set) var reviewCards: CardQueue
    private(set) var practiceCards = CardQueue([])
    /// Changes with every answer, so that the next card starts out covered.
    private(set) var cardNumber = 0

    private let store: LearningStore
    private var wantsNewWords = true

    init(store: LearningStore) {
        self.store = store
        reviewCards = CardQueue(store.todaysReviews)
        moveOn()
    }

    var newWord: Word? {
        wantsNewWords ? store.newWords.first : nil
    }

    func review(_ word: Word, rating: Rating, seconds: Double) throws {
        try store.review(word, rating: rating, seconds: seconds)
        if rating == .again {
            reviewCards.repeatCurrentLater()
        } else {
            reviewCards.finishCurrent()
        }
        moveOn()
    }

    func add(_ word: Word) throws {
        try store.add(word)
        moveOn()
    }

    func markAlreadyKnown(_ word: Word) throws {
        try store.markAlreadyKnown(word)
        moveOn()
    }

    func skip(_ word: Word) throws {
        try store.skip(word)
        moveOn()
    }

    func stopAddingWords() {
        wantsNewWords = false
        moveOn()
    }

    /// Each new word comes back until it has been recalled twice.
    func practice(_ word: Word, recalled: Bool) throws {
        try store.recordPractice(word, recalled: recalled)
        if store.needsPractice(word) {
            practiceCards.repeatCurrentLater()
        } else {
            practiceCards.finishCurrent()
        }
        moveOn()
    }

    /// Goes to the next step when the current one has nothing left.
    private func moveOn() {
        cardNumber += 1
        if step == .review, reviewCards.current == nil {
            step = .learn
        }
        if step == .learn, newWord == nil {
            practiceCards = CardQueue(store.wordsToPractice.shuffled())
            step = .practice
        }
        if step == .practice, practiceCards.current == nil {
            step = .finish
        }
    }
}
