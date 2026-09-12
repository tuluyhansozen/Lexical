import Foundation

public enum AppRoute: Codable, Hashable, Sendable {
    case readingTab
    case article(id: UUID)
    case reviewSession
    case promptCard(lemma: String, definition: String?)

    public enum LinkError: Error { case invalid }

    public init(url: URL) throws {
        guard url.scheme?.lowercased() == "lexical", url.user == nil, url.password == nil,
              url.port == nil, url.fragment == nil, url.path.isEmpty || url.path == "/",
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { throw LinkError.invalid }
        let items = components.queryItems ?? []
        guard Set(items.map(\.name)).count == items.count else { throw LinkError.invalid }
        switch url.host?.lowercased() {
        case "article":
            guard let raw = items.first(where: { $0.name == "id" })?.value,
                  let id = UUID(uuidString: raw) else { throw LinkError.invalid }
            self = .article(id: id)
        case "review": self = .reviewSession
        case "reading": self = .readingTab
        case "card":
            guard let raw = items.first(where: { $0.name == "lemma" })?.value else { throw LinkError.invalid }
            let lemma = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !lemma.isEmpty else { throw LinkError.invalid }
            self = .promptCard(lemma: lemma, definition: items.first(where: { $0.name == "definition" })?.value)
        default: throw LinkError.invalid
        }
    }
}
