import Foundation

/// Maskiert „rauschende" Textbestandteile, die sich bei jedem Abruf ändern,
/// ohne dass sich inhaltlich etwas Relevantes tut: Zeitstempel, Uhrzeiten,
/// Datumsangaben, Prozentwerte, Zähler/Zahlen und session-artige IDs.
///
/// Jede Rauschklasse wird durch einen eigenen Platzhalter ersetzt (nicht durch
/// denselben), damit z. B. ein Datum nie zufällig mit einer Zahl kollidiert.
/// Die Reihenfolge ist wichtig: spezifischere Muster (Zeitstempel, Datum) vor
/// allgemeineren (nackte Zahlen), sonst würde die Zahl-Regel Teile eines Datums
/// wegfressen.
public enum NoiseFilter {
    private struct Rule {
        let pattern: String
        let placeholder: String
    }

    private static let rules: [Rule] = [
        // ISO-Zeitstempel: 2026-07-15T10:00:00Z / 2026-07-15 10:00
        Rule(pattern: #"\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}(:\d{2})?(Z|[+-]\d{2}:?\d{2})?"#, placeholder: "⟨ts⟩"),
        // Numerische Datumsangaben: 2026-07-15, 15.07.2026, 07/15/2026
        Rule(pattern: #"\d{4}[-/]\d{1,2}[-/]\d{1,2}"#, placeholder: "⟨date⟩"),
        Rule(pattern: #"\d{1,2}[./]\d{1,2}[./]\d{2,4}"#, placeholder: "⟨date⟩"),
        // Uhrzeiten: 10:00, 09:15:42
        Rule(pattern: #"\d{1,2}:\d{2}(:\d{2})?"#, placeholder: "⟨time⟩"),
        // Prozentwerte: 12 %, 3,5%
        Rule(pattern: #"\d+([.,]\d+)?\s*%"#, placeholder: "⟨pct⟩"),
        // Lange Hex-/Token-artige IDs (Session-IDs, Cache-Buster, CSRF-Token)
        Rule(pattern: #"\b[0-9a-fA-F]{16,}\b"#, placeholder: "⟨id⟩"),
        Rule(pattern: #"\b[A-Za-z0-9_-]{24,}\b"#, placeholder: "⟨id⟩"),
        // Übrige freistehende Zahlen/Zähler (Views, Restzeit-Sekunden, Preise)
        Rule(pattern: #"\d+([.,]\d+)?"#, placeholder: "⟨num⟩"),
    ]

    /// Ersetzt alle Rauschklassen durch ihre Platzhalter und normalisiert
    /// anschließend die Whitespaces.
    public static func normalize(_ text: String) -> String {
        var result = text
        for rule in rules {
            result = result.replacingOccurrences(
                of: rule.pattern,
                with: rule.placeholder,
                options: .regularExpression
            )
        }
        result = result.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Enthält ein Block nach dem Maskieren noch „echten" Inhalt, oder besteht
    /// er nur aus Platzhaltern, Satzzeichen und Leerraum? Solche reinen
    /// Rausch-Blöcke fliegen aus dem Vergleich, damit ein tickender Countdown
    /// keine Änderung vortäuscht.
    public static func hasMeaningfulContent(_ normalizedBlock: String) -> Bool {
        var stripped = normalizedBlock
        for rule in rules {
            stripped = stripped.replacingOccurrences(of: rule.placeholder, with: "")
        }
        // Buchstaben sind das Signal; bleiben nach dem Entfernen der Platzhalter
        // nur Satzzeichen/Symbole übrig, ist der Block Rauschen.
        return stripped.contains { $0.isLetter }
    }
}
