/// The words of one sitting. A word that was not recalled goes to the back.
public struct CardQueue: Sendable {
    private var words: [Word]
    public let totalCount: Int

    public init(_ words: [Word]) {
        self.words = words
        totalCount = words.count
    }

    public var current: Word? { words.first }
    public var finishedCount: Int { totalCount - words.count }

    public mutating func finishCurrent() {
        guard !words.isEmpty else { return }
        words.removeFirst()
    }

    public mutating func repeatCurrentLater() {
        guard !words.isEmpty else { return }
        words.append(words.removeFirst())
    }
}
