extension SchemaV1.WordEntry {
    var status: WordStatus {
        get { WordStatus(rawValue: statusValue) ?? .learning }
        set { statusValue = newValue.rawValue }
    }

    var memory: MemoryState? {
        get {
            guard let stability, let difficulty else { return nil }
            return MemoryState(stability: stability, difficulty: difficulty)
        }
        set {
            stability = newValue?.stability
            difficulty = newValue?.difficulty
        }
    }

    /// Added, but not yet recalled often enough to wait for its first review.
    var needsPractice: Bool {
        status == .learning && dueAt == nil
    }
}
