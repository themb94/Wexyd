import Foundation

/// Bewertet einen frischen Abruf gegen den letzten bekannten Stand.
///
/// Die Pipeline ist bewusst zweistufig gedacht:
///  1. Extraktion — welcher Teil der Antwort ist der "Inhalt"?
///     (heute: roher Body; später: sichtbarer Text ohne Rauschen,
///     Selektor-Ausschnitt, Keyword-Umfeld)
///  2. Vergleich — Fingerprint des Extrakts gegen den letzten Snapshot.
///
/// Neue Detektoren (smarte Erkennung, Keyword, Selektor) implementieren
/// dasselbe Protokoll und werden anhand von `Watch.rule` ausgewählt.
public protocol ChangeDetector: Sendable {
    func assess(current: FetchedContent, previous: WatchSnapshot?, watch: Watch) -> CheckOutcome
}

/// Schritt-1-Detektor: hasht den rohen Response-Body und meldet jede
/// Abweichung. Kein Rauschfilter — auf dynamischen Seiten feuert das oft.
/// Dient als Baseline und Fallback.
public struct RawHashDetector: ChangeDetector {
    public init() {}

    public func assess(current: FetchedContent, previous: WatchSnapshot?, watch: Watch) -> CheckOutcome {
        // Fehlerseiten (5xx/4xx) nicht als "Änderung" werten, sonst löst
        // jeder Serverausfall eine Benachrichtigung aus.
        guard (200..<400).contains(current.statusCode) else {
            return .failed("HTTP \(current.statusCode)")
        }

        // Sichtbaren Text als Auszug nutzen, damit die Diff-Anzeige auch bei
        // Roh-Hash etwas Lesbares zeigt (statt HTML-Quelltext).
        let snapshot = WatchSnapshot(
            fingerprint: FNV1a.hexDigest(current.body),
            fetchedAt: current.fetchedAt,
            httpStatus: current.statusCode,
            excerpt: HTMLTextExtractor.visibleText(from: current.bodyText)
        )

        guard let previous else {
            return .initial(snapshot)
        }
        if previous.fingerprint == snapshot.fingerprint {
            return .unchanged(snapshot)
        }
        return .changed(snapshot, ChangeDescription(
            summary: "Der Inhalt der Seite hat sich geändert.",
            previousExcerpt: previous.excerpt,
            currentExcerpt: snapshot.excerpt
        ))
    }
}

/// FNV-1a (64 Bit): schnell, deterministisch, abhängigkeitsfrei und auf allen
/// Plattformen identisch. Für Change-Detection reicht das völlig — es geht um
/// "gleich/ungleich", nicht um Kryptographie.
public enum FNV1a {
    public static func hash(_ data: Data) -> UInt64 {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in data {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return hash
    }

    public static func hexDigest(_ data: Data) -> String {
        String(format: "%016llx", hash(data))
    }
}
