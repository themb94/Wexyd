import Foundation

/// Der kondensierte Zustand einer Seite nach einem erfolgreichen Abruf.
/// Bewusst klein gehalten (Fingerprint statt Roh-HTML), damit die
/// State-Datei nicht wächst. Für spätere Diff-Anzeigen kann hier ein
/// optionaler Textauszug ergänzt werden.
public struct WatchSnapshot: Codable, Hashable, Sendable {
    /// Stabiler Hash des (extrahierten) Inhalts.
    public var fingerprint: String
    public var fetchedAt: Date
    public var httpStatus: Int

    public init(fingerprint: String, fetchedAt: Date, httpStatus: Int) {
        self.fingerprint = fingerprint
        self.fetchedAt = fetchedAt
        self.httpStatus = httpStatus
    }
}

/// Persistierter Laufzeit-Zustand eines Watches (getrennt von der
/// Watch-Konfiguration, damit Konfig-Datei und State-Datei unabhängig
/// geschrieben werden können).
public struct WatchStatus: Codable, Hashable, Sendable {
    public var lastSnapshot: WatchSnapshot?
    public var lastCheckedAt: Date?
    public var lastChangeAt: Date?
    public var lastError: String?

    public init(
        lastSnapshot: WatchSnapshot? = nil,
        lastCheckedAt: Date? = nil,
        lastChangeAt: Date? = nil,
        lastError: String? = nil
    ) {
        self.lastSnapshot = lastSnapshot
        self.lastCheckedAt = lastCheckedAt
        self.lastChangeAt = lastChangeAt
        self.lastError = lastError
    }
}
