import Foundation

/// Ergebnis eines einzelnen Checks.
public enum CheckOutcome: Sendable, Equatable {
    /// Erster Abruf überhaupt — es gibt noch keinen Vergleichsstand.
    case initial(WatchSnapshot)
    case unchanged(WatchSnapshot)
    case changed(WatchSnapshot, ChangeDescription)
    case failed(String)
}

/// Beschreibung einer erkannten Änderung. Aktuell nur eine Zusammenfassung;
/// später kommen hier strukturierte Diff-Infos dazu (z. B. welcher Textblock
/// sich geändert hat, welches Keyword verschwunden ist).
public struct ChangeDescription: Sendable, Equatable {
    public var summary: String

    public init(summary: String) {
        self.summary = summary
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
