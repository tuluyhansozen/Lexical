/// How firmly a word sits in the learner's memory.
struct MemoryState: Equatable, Sendable {
    /// Days until the chance of recalling the word falls to 90%.
    let stability: Double
    /// From 1 (easy) to 10 (hard).
    let difficulty: Double
}
