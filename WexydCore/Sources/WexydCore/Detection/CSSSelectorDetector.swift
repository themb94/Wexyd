import Foundation
import SwiftSoup

/// Manuelle Kontrolle per CSS-Selektor: beobachtet nur den Textinhalt der
/// Elemente, die auf den Selektor passen (z. B. `#stock`, `.availability`,
/// `div.price`). Anders als die automatische Erkennung wird hier bewusst
/// **kein** Rauschfilter angewandt — der User hat den relevanten Bereich
/// selbst benannt und will i. d. R. genau dessen Inhalt (inkl. Zahlen)
/// überwacht wissen.
///
/// Der Fingerprint kodiert zusätzlich, ob der Selektor überhaupt etwas trifft:
/// Ein Element, das erscheint oder verschwindet, ist selbst schon ein Signal
/// (z. B. ein „In den Warenkorb"-Button, der erst bei Verfügbarkeit da ist).
public struct CSSSelectorDetector: ChangeDetector {
    private let selector: String

    public init(selector: String) {
        self.selector = selector
    }

    public func assess(current: FetchedContent, previous: WatchSnapshot?, watch: Watch) -> CheckOutcome {
        guard (200..<400).contains(current.statusCode) else {
            return .failed("HTTP \(current.statusCode)")
        }

        let extracted: String
        do {
            extracted = try Self.extract(selector: selector, from: current.bodyText)
        } catch {
            return .failed("Selektor „\(selector)“ ist ungültig oder nicht auswertbar.")
        }

        let fingerprint = Self.prefix + FNV1a.hexDigest(Data(extracted.utf8))
        let snapshot = WatchSnapshot(
            fingerprint: fingerprint,
            fetchedAt: current.fetchedAt,
            httpStatus: current.statusCode,
            excerpt: extracted.isEmpty ? "(kein Treffer für „\(selector)“)" : extracted
        )

        guard let previous, previous.fingerprint.hasPrefix(Self.prefix) else {
            return .initial(snapshot)
        }
        if previous.fingerprint == fingerprint {
            return .unchanged(snapshot)
        }
        return .changed(snapshot, ChangeDescription(
            summary: "Der überwachte Bereich („\(selector)“) hat sich geändert.",
            previousExcerpt: previous.excerpt,
            currentExcerpt: snapshot.excerpt
        ))
    }

    static let prefix = "css:"

    /// Extrahiert den normalisierten Textinhalt aller passenden Elemente,
    /// getrennt durch Zeilenumbrüche und in Dokumentreihenfolge.
    static func extract(selector: String, from html: String) throws -> String {
        let document = try SwiftSoup.parse(html)
        let elements = try document.select(selector)
        let texts = try elements.array().map { try $0.text() }
        return texts
            .joined(separator: "\n")
            .replacingOccurrences(of: #"[ \t]+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
