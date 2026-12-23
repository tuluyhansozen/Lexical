import Foundation

public enum ArticleServiceConfigurationError: Error, Equatable, LocalizedError {
    case misconfigured(String)

    public var errorDescription: String? {
        if case .misconfigured(let reason) = self {
            return String(localized: "Article service is misconfigured: \(reason)", bundle: .lexicalCore)
        }
        return nil
    }
}

/// Backend endpoint configuration. The base URL comes from build
/// configuration (Info.plist `LexicalArticleAPIBaseURL`), never from the
/// process environment, and must be HTTPS outside localhost Debug builds.
/// No API key exists on the client; authentication is the rotating backend
/// session bound to the App Attest key.
public struct ArticleServiceConfiguration: Sendable, Equatable {
    public static let infoPlistKey = "LexicalArticleAPIBaseURL"

    public let baseURL: URL

    private init(baseURL: URL) {
        self.baseURL = baseURL
    }

    public static func production(bundle: Bundle = .main) throws -> ArticleServiceConfiguration {
        guard let raw = bundle.object(
            forInfoDictionaryKey: infoPlistKey
        ) as? String,
            !raw.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw ArticleServiceConfigurationError.misconfigured(
                "ARTICLE_API_BASE_URL is not set in build configuration"
            )
        }
        guard let url = URL(string: raw), url.host != nil else {
            throw ArticleServiceConfigurationError.misconfigured(
                "ARTICLE_API_BASE_URL is not a valid URL"
            )
        }
        return try validated(url: url)
    }

    public static func validated(url: URL) throws -> ArticleServiceConfiguration {
        guard let host = url.host, !host.isEmpty,
              url.user == nil, url.password == nil,
              url.query == nil, url.fragment == nil else {
            throw ArticleServiceConfigurationError.misconfigured("invalid backend endpoint")
        }
        let isLocalhost = url.host == "localhost" || url.host == "127.0.0.1"
        #if DEBUG
            let allowed = url.scheme == "https" || (isLocalhost && url.scheme == "http")
        #else
            // Release must never allow local networking; the Info.plist gate is
            // asserted separately in the release bundle scan.
            let allowed = url.scheme == "https" && !isLocalhost
        #endif
        guard allowed else {
            throw ArticleServiceConfigurationError.misconfigured(
                "ARTICLE_API_BASE_URL must use HTTPS"
            )
        }
        return ArticleServiceConfiguration(baseURL: url)
    }
}
