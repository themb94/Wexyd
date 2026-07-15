import Foundation

/// Wählt die Vergleichsstrategie anhand von `Watch.rule`:
/// - `.anyChange` → Roh-Hash-Vergleich (Baseline)
/// - `.keywordDisappears` / `.keywordAppears` → Präsenz des Keywords im
///   sichtbaren Text; Alarm nur beim Wechsel in die abonnierte Richtung.
/// - `.cssSelector` → noch nicht implementiert, verhält sich bis dahin
///   wie `.anyChange`.
public struct RuleBasedDetector: ChangeDetector {
    private let rawFallback = RawHashDetector()
    private let smart = SmartContentDetector()

    public init() {}

    public func assess(current: FetchedContent, previous: WatchSnapshot?, watch: Watch) -> CheckOutcome {
        switch watch.rule {
        case .smartContent:
            return smart.assess(current: current, previous: previous, watch: watch)
        case .anyChange:
            return rawFallback.assess(current: current, previous: previous, watch: watch)
        case .cssSelector(let selector):
            return CSSSelectorDetector(selector: selector).assess(current: current, previous: previous, watch: watch)
        case .keywordDisappears(let keyword):
            return assessKeyword(keyword, triggersWhenPresent: false, current: current, previous: previous)
        case .keywordAppears(let keyword):
            return assessKeyword(keyword, triggersWhenPresent: true, current: current, previous: previous)
        }
    }

    private static let presentFingerprint = "keyword:present"
    private static let absentFingerprint = "keyword:absent"

    private func assessKeyword(
        _ keyword: String,
        triggersWhenPresent: Bool,
        current: FetchedContent,
        previous: WatchSnapshot?
    ) -> CheckOutcome {
        guard (200..<400).contains(current.statusCode) else {
            return .failed("HTTP \(current.statusCode)")
        }

        let isPresent = HTMLTextExtractor.containsKeyword(keyword, in: current.bodyText)
        let snapshot = WatchSnapshot(
            fingerprint: isPresent ? Self.presentFingerprint : Self.absentFingerprint,
            fetchedAt: current.fetchedAt,
            httpStatus: current.statusCode,
            excerpt: isPresent ? "Keyword „\(keyword)“ vorhanden" : "Keyword „\(keyword)“ nicht vorhanden"
        )

        // Kein Vorzustand — oder ein Fingerprint aus einer anderen Regel
        // (z. B. Roh-Hash, bevor der User die Regel umgestellt hat): dann
        // ist dieser Check die neue Baseline, kein Alarm.
        guard let previous, previous.fingerprint.hasPrefix("keyword:") else {
            return .initial(snapshot)
        }
        guard previous.fingerprint != snapshot.fingerprint else {
            return .unchanged(snapshot)
        }

        // Die Präsenz hat gewechselt — Alarm nur in der abonnierten Richtung;
        // der Rückweg (z. B. wieder ausverkauft) aktualisiert nur die Baseline.
        if isPresent == triggersWhenPresent {
            let summary = triggersWhenPresent
                ? "„\(keyword)“ ist auf der Seite aufgetaucht."
                : "„\(keyword)“ ist von der Seite verschwunden."
            return .changed(snapshot, ChangeDescription(
                summary: summary,
                previousExcerpt: previous.excerpt,
                currentExcerpt: snapshot.excerpt
            ))
        }
        return .unchanged(snapshot)
    }
}
