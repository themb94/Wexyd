import Foundation

/// Ergebnis eines einzelnen Checks.
public enum CheckOutcome: Sendable, Equatable {
    /// Erster Abruf überhaupt — es gibt noch keinen Vergleichsstand.
    case initial(WatchSnapshot)
    case unchanged(WatchSnapshot)
    case changed(WatchSnapshot, ChangeDescription)
    case failed(String)
}

/// Beschreibung einer erkannten Änderung: eine Zusammenfassung plus optional
/// ein Vorher/Nachher-Auszug für die „was hat sich geändert"-Anzeige.
public struct ChangeDescription: Sendable, Equatable {
    public var summary: String
    /// Auszug des vorherigen Stands (falls vorhanden).
    public var previousExcerpt: String?
    /// Auszug des aktuellen Stands (falls vorhanden).
    public var currentExcerpt: String?

    public init(summary: String, previousExcerpt: String? = nil, currentExcerpt: String? = nil) {
        self.summary = summary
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
