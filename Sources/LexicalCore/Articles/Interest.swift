/// Something that the learner likes to read about. The server has subjects for
/// each of them, under the same names in `subjects.ts`.
public enum Interest: String, CaseIterable, Codable, Sendable {
    case travel, food, nature, animals, science, space, technology, history, art, music
    case film, books, sport, games, work, friends, home, psychology, cities, fashion
}
