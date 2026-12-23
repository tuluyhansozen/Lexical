import Foundation

public enum ArticleStylePreference: String, CaseIterable, Codable, Sendable {
    case balanced
    case informative
    case fun
    case fresh

    public var title: String {
        switch self {
        case .balanced:
            return String(localized: "Balanced", bundle: .lexicalCore)
        case .informative:
            return String(localized: "Informative", bundle: .lexicalCore)
        case .fun:
            return String(localized: "Fun", bundle: .lexicalCore)
        case .fresh:
            return String(localized: "Fresh Angle", bundle: .lexicalCore)
        }
    }

    public var subtitle: String {
        switch self {
        case .balanced:
            return String(localized: "Mix insight, clarity, and practical takeaways.", bundle: .lexicalCore)
        case .informative:
            return String(localized: "Explain concepts deeply with evidence and structure.", bundle: .lexicalCore)
        case .fun:
            return String(localized: "Use vivid examples, storytelling, and engaging tone.", bundle: .lexicalCore)
        case .fresh:
            return String(localized: "Prioritize new perspectives and unexpected contrasts.", bundle: .lexicalCore)
        }
    }

    public var promptDirective: String {
        switch self {
        case .balanced:
            return "Use a balanced style: clear explanation, engaging examples, and practical steps."
        case .informative:
            return "Use an informative style: rigorous explanation, precise definitions, and careful claims."
        case .fun:
            return "Use an engaging style: conversational rhythm, vivid scenarios, and memorable analogies."
        case .fresh:
            return "Use a novelty-first style: surprising angle, non-obvious comparisons, and original framing."
        }
    }
}
