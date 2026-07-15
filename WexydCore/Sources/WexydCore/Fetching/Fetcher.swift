import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Das Ergebnis eines HTTP-Abrufs, so weit dekodiert, wie die
/// Change-Detection es braucht.
public struct FetchedContent: Sendable {
    public var body: Data
    public var statusCode: Int
    public var contentType: String?
    public var fetchedAt: Date

    public init(body: Data, statusCode: Int, contentType: String?, fetchedAt: Date = Date()) {
        self.body = body
        self.statusCode = statusCode
        self.contentType = contentType
        self.fetchedAt = fetchedAt
    }

    /// Body als Text (UTF-8, Fallback Latin-1). Grundlage für alle
    /// textbasierten Detektoren.
    public var bodyText: String {
        if let utf8 = String(data: body, encoding: .utf8) {
            return utf8
        }
        return String(data: body, encoding: .isoLatin1) ?? ""
    }
}

public enum FetchError: Error, Equatable {
    case notHTTP
}

/// Abstraktion über das Abrufen einer URL. In Tests wird das durch einen
/// Stub ersetzt; auf allen Plattformen reicht die URLSession-Implementierung.
public protocol Fetcher: Sendable {
    func fetch(_ url: URL) async throws -> FetchedContent
}

public struct URLSessionFetcher: Fetcher {
    private let session: URLSession
    private let userAgent: String

    public init(timeout: TimeInterval = 30, userAgent: String = "Wexyd/0.1") {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeout
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: configuration)
        self.userAgent = userAgent
    }

    public func fetch(_ url: URL) async throws -> FetchedContent {
        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.cachePolicy = .reloadIgnoringLocalCacheData

        let (data, response) = try await data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw FetchError.notHTTP
        }
        return FetchedContent(
            body: data,
            statusCode: http.statusCode,
            contentType: http.value(forHTTPHeaderField: "Content-Type")
        )
    }

    /// Continuation-Wrapper statt `URLSession.data(for:)`, weil die
    /// async-Convenience-APIs in swift-corelibs-foundation (Linux) nicht
    /// durchgängig verfügbar sind.
    private func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        try await withCheckedThrowingContinuation { continuation in
            let task = session.dataTask(with: request) { data, response, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let data, let response {
                    continuation.resume(returning: (data, response))
                } else {
                    continuation.resume(throwing: URLError(.unknown))
                }
            }
            task.resume()
        }
    }
}
