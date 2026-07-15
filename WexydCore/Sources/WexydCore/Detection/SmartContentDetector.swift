import Foundation

/// Automatische Erkennung ohne CSS-Selektor: reduziert die Seite auf sichtbare
/// Textblöcke, maskiert Rauschen (Datum/Uhrzeit, Zähler, Session-IDs …) und
/// bildet einen order-unabhängigen Fingerprint über die Menge der stabilen
/// Blöcke. Änderung = die Block-Menge weicht ab (Block kommt hinzu oder fällt
/// weg) — genau das, was „ausverkauft → verfügbar" auslöst, während ein
/// tickender Countdown oder eine rotierende Werbung stumm bleibt.
public struct SmartContentDetector: ChangeDetector {
    public init() {}

    public func assess(current: FetchedContent, previous: WatchSnapshot?, watch: Watch) -> CheckOutcome {
        guard (200..<400).contains(current.statusCode) else {
            return .failed("HTTP \(current.statusCode)")
        }

        let fingerprint = Self.fingerprint(for: current.bodyText)
        let snapshot = WatchSnapshot(
            fingerprint: fingerprint,
            fetchedAt: current.fetchedAt,
            httpStatus: current.statusCode
        )

        guard let previous, previous.fingerprint.hasPrefix(Self.prefix) else {
            // Kein Vorzustand oder Fingerprint aus anderer Regel → Baseline.
            return .initial(snapshot)
        }
        if previous.fingerprint == fingerprint {
            return .unchanged(snapshot)
        }
        return .changed(snapshot, ChangeDescription(summary: "Der relevante Seiteninhalt hat sich geändert."))
    }

    static let prefix = "smart:"

    /// Fingerprint = FNV über die sortierten, deduplizierten Hashes der
    /// bedeutungstragenden Blöcke. Sortierung macht den Vergleich unempfindlich
    /// gegen bloße Umsortierung (z. B. wechselnde Reihenfolge von Listen).
    static func fingerprint(for html: String) -> String {
        let blockHashes = HTMLTextExtractor.visibleBlocks(from: html)
            .map { NoiseFilter.normalize($0) }
            .filter { NoiseFilter.hasMeaningfulContent($0) }
            .map { FNV1a.hexDigest(Data($0.utf8)) }

        let stable = Set(blockHashes).sorted()
        let combined = stable.joined(separator: ",")
        return prefix + FNV1a.hexDigest(Data(combined.utf8))
    }
}
