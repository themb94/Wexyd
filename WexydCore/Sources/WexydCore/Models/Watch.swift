import Foundation

/// Eine überwachte URL inklusive Konfiguration, worauf geachtet werden soll.
public struct Watch: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var url: URL
    /// Check-Intervall in Sekunden. `nil` bedeutet: globales Standardintervall verwenden.
    public var checkInterval: TimeInterval?
    public var isEnabled: Bool
    public var rule: DetectionRule
    /// Bis zu diesem Zeitpunkt werden Benachrichtigungen für diesen Watch
    /// unterdrückt (Snooze). `nil` = kein Snooze. Checks laufen weiter, es wird
    /// nur nicht benachrichtigt — so bleibt der Vergleichsstand aktuell.
    public var snoozedUntil: Date?

    public init(
        id: UUID = UUID(),
        name: String,
        url: URL,
        checkInterval: TimeInterval? = nil,
        isEnabled: Bool = true,
        rule: DetectionRule = .anyChange,
        snoozedUntil: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.url = url
        self.checkInterval = checkInterval
        self.isEnabled = isEnabled
        self.rule = rule
        self.snoozedUntil = snoozedUntil
    }

    /// Das effektive Intervall für diesen Watch.
    public func effectiveInterval(default defaultInterval: TimeInterval) -> TimeInterval {
        checkInterval ?? defaultInterval
    }

    /// Ist der Watch zum angegebenen Zeitpunkt gesnoozed?
    public func isSnoozed(at date: Date = Date()) -> Bool {
        guard let snoozedUntil else { return false }
        return snoozedUntil > date
    }
}

/// Legt fest, wie Änderungen an einer Seite bewertet werden.
///
/// `anyChange` ist der Startpunkt (Roh-Vergleich). Die weiteren Fälle sind das
/// Datenmodell für die manuelle Kontrolle (Keyword/Selektor) und werden von
/// spezialisierten `ChangeDetector`-Implementierungen ausgewertet. Neue Fälle
/// (z. B. automatische Inhaltserkennung mit Rauschfilter) kommen hier dazu,
/// ohne das Persistenzformat zu brechen.
public enum DetectionRule: Codable, Hashable, Sendable {
    /// Automatische Erkennung: sichtbarer Text ohne Rauschen, Vergleich über
    /// stabile Textblöcke. Der Standard für neue Watches.
    case smartContent
    /// Jede Änderung am rohen Inhalt zählt (streng, ohne Rauschfilter).
    case anyChange
    /// Triggert, wenn ein Keyword verschwindet (z. B. "ausverkauft").
    case keywordDisappears(String)
    /// Triggert, wenn ein Keyword auftaucht (z. B. "verfügbar").
    case keywordAppears(String)
    /// Beobachtet nur den Inhalt eines CSS-Selektors.
    case cssSelector(String)
}
