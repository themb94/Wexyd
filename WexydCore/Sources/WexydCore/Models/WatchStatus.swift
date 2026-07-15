import Foundation

/// Der kondensierte Zustand einer Seite nach einem erfolgreichen Abruf.
/// Bewusst klein gehalten (Fingerprint statt Roh-HTML), damit die
/// State-Datei nicht wächst.
public struct WatchSnapshot: Codable, Hashable, Sendable {
    /// Maximale Länge des gespeicherten Auszugs, damit die State-Datei klein
    /// bleibt.
    public static let excerptLimit = 400

    /// Stabiler Hash des (extrahierten) Inhalts.
    public var fingerprint: String
    public var fetchedAt: Date
    public var httpStatus: Int
    /// Kurzer, menschenlesbarer Auszug des überwachten Inhalts — Grundlage der
    /// „was hat sich geändert"-Anzeige. `nil`, wenn der Detektor keinen
    /// sinnvollen Textauszug liefern kann (z. B. Roh-Hash über Binärdaten).
    public var excerpt: String?

    public init(fingerprint: String, fetchedAt: Date, httpStatus: Int, excerpt: String? = nil) {
        self.fingerprint = fingerprint
        self.fetchedAt = fetchedAt
        self.httpStatus = httpStatus
        self.excerpt = excerpt.map { WatchSnapshot.clip($0) }
    }

    /// Kürzt einen Text auf `excerptLimit` und normalisiert Whitespace.
    public static func clip(_ text: String) -> String {
        let collapsed = text
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if collapsed.count <= excerptLimit {
            return collapsed
        }
        return String(collapsed.prefix(excerptLimit)) + "…"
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
