/// Finds the learner's starting level by asking which words they know.
///
/// Each round mixes three words of similar difficulty with a made-up one.
/// Knowing at least two real words moves the next round to harder words.
/// Claiming to know the made-up word counts as guessing and moves it down.
public struct LevelCheck: Sendable {
    static let rounds = 4
    static let realWordsPerRound = 3
    /// Words of similar difficulty that a round picks from, so a retake differs.
    private static let spread = 30

    public static let questionCount = rounds * (realWordsPerRound + 1)

    struct Question: Equatable, Sendable {
        let text: String
        let isMadeUp: Bool
    }

    private let words: [Word]
    private var range: Range<Int>
    private var madeUpWords: [String]
    private var round: [Question] = []
    private var knownInRound = 0
    private var guessedInRound = false
    private var generator: any RandomNumberGenerator & Sendable
    public private(set) var answeredCount = 0

    public init(catalog: WordCatalog) {
        self.init(catalog: catalog, generator: SystemRandomNumberGenerator())
    }

    init(catalog: WordCatalog, generator: some RandomNumberGenerator & Sendable) {
        var generator = generator
        words = catalog.words
        range = 0..<catalog.words.count
        madeUpWords = MadeUpWords.all.shuffled(using: &generator)
        self.generator = generator
        startRound()
    }

    public var isFinished: Bool {
        answeredCount >= Self.questionCount || words.isEmpty
    }

    public var currentText: String? { currentQuestion?.text }

    var currentQuestion: Question? {
        isFinished ? nil : round.first
    }

    /// The rank to start learning from. Meaningful once the check is finished.
    public var levelRank: Int {
        words.isEmpty ? 1 : words[range.lowerBound].rank
    }

    public mutating func answer(knowsWord: Bool) {
        guard let question = currentQuestion else { return }
        round.removeFirst()
        answeredCount += 1
        if knowsWord {
            if question.isMadeUp { guessedInRound = true } else { knownInRound += 1 }
        }
        if round.isEmpty { finishRound() }
    }

    private var middle: Int {
        range.lowerBound + range.count / 2
    }

    private mutating func finishRound() {
        let passed = knownInRound >= 2 && !guessedInRound
        range = passed ? middle..<range.upperBound : range.lowerBound..<middle
        if range.isEmpty { range = range.lowerBound..<(range.lowerBound + 1) }
        if !isFinished { startRound() }
    }

    private mutating func startRound() {
        knownInRound = 0
        guessedInRound = false
        let start = max(0, min(middle - Self.spread / 2, words.count - Self.spread))
        let nearby = words[start..<min(start + Self.spread, words.count)]
        var questions = nearby.shuffled(using: &generator)
            .prefix(Self.realWordsPerRound)
            .map { Question(text: $0.text, isMadeUp: false) }
        questions.append(Question(text: madeUpWords.removeLast(), isMadeUp: true))
        round = questions.shuffled(using: &generator)
    }
}
