import Foundation

/// Ergebnis eines einzelnen Checks.
public enum CheckOutcome: Sendable, Equatable {
    /// Erster Abruf überhaupt — es gibt noch keinen Vergleichsstand.
    case initial(WatchSnapshot)
    case unchanged(WatchSnapshot)
    case changed(WatchSnapshot, ChangeDescription)
    case failed(String)
}

/// Der strukturierte Grund einer Änderung. Bewusst sprachneutral: Der Core
/// legt fest, *was* passiert ist; die Platform-Shell übersetzt das in die
/// jeweils gewählte Anzeigesprache. So bleibt der Core lokalisierungsfrei und
/// die Übersetzung liegt komplett in der (austauschbaren) Shell.
public enum ChangeReason: Sendable, Equatable {
    /// Roh-/Gesamtinhalt der Seite hat sich geändert (`anyChange`).
    case contentChanged
    /// Der als relevant erkannte Inhalt hat sich geändert (automatische Erkennung).
    case relevantContentChanged
    /// Ein Keyword ist aufgetaucht.
    case keywordAppeared(String)
    /// Ein Keyword ist verschwunden.
    case keywordDisappeared(String)
    /// Der per CSS-Selektor überwachte Bereich hat sich geändert.
    case regionChanged(selector: String)

    /// Englischer Standardtext — Basissprache und Fallback. Nicht-macOS-Consumer
    /// (und die Shell als Rückfallebene) verwenden diesen Text unverändert.
    public var englishSummary: String {
        switch self {
        case .contentChanged:
            return "The page content changed."
        case .relevantContentChanged:
            return "The relevant page content changed."
        case .keywordAppeared(let keyword):
            return "“\(keyword)” appeared on the page."
        case .keywordDisappeared(let keyword):
            return "“\(keyword)” disappeared from the page."
        case .regionChanged(let selector):
            return "The monitored area (“\(selector)”) changed."
        }
    }
}

/// Beschreibung einer erkannten Änderung: der strukturierte Grund plus optional
/// ein Vorher/Nachher-Auszug für die „was hat sich geändert"-Anzeige.
public struct ChangeDescription: Sendable, Equatable {
    public var reason: ChangeReason
    /// Auszug des vorherigen Stands (falls vorhanden).
    public var previousExcerpt: String?
    /// Auszug des aktuellen Stands (falls vorhanden).
    public var currentExcerpt: String?

    /// Englischer Fallback-Text; die macOS-Shell lokalisiert stattdessen über
    /// `reason`.
    public var summary: String { reason.englishSummary }

    public init(reason: ChangeReason, previousExcerpt: String? = nil, currentExcerpt: String? = nil) {
        self.reason = reason
        self.previousExcerpt = previousExcerpt
        self.currentExcerpt = currentExcerpt
    }
}

/// Events, die die Engine nach außen meldet. Die Platform-Shell (macOS heute,
/// Windows/Linux später) konsumiert diesen Strom und übersetzt ihn in native
/// UI/Notifications — das ist die einzige Richtung, in der die Shell vom Core
/// über Laufzeitgeschehen erfährt.
public enum WexydEvent: Sendable {
    case checkStarted(Watch)
    case checkCompleted(Watch, CheckOutcome)
    case watchListChanged([Watch])
}
