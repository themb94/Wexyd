import Foundation

/// Reduziert HTML auf den sichtbaren Text — die Grundlage für alle
/// textbasierten Regeln (Keyword erscheint/verschwindet) und später für die
/// automatische Erkennung mit Rauschfilter.
///
/// Bewusst ohne HTML-Parser-Dependency: Für "steht das Keyword im sichtbaren
/// Text?" reicht Tag-Stripping völlig. Sobald CSS-Selektoren kommen, wird
/// hier ein echter Parser (SwiftSoup, pures Swift, Linux-fähig) angedockt.
public enum HTMLTextExtractor {
    public static func visibleText(from html: String) -> String {
        var text = html
        // Erst unsichtbare Blöcke komplett entfernen (inkl. <head>, damit
        // Keywords in Meta-Tags keine falschen Treffer erzeugen) …
        let invisibleBlocks = [
            "(?is)<!--.*?-->",
            "(?is)<script\\b[^>]*>.*?</script>",
            "(?is)<style\\b[^>]*>.*?</style>",
            "(?is)<noscript\\b[^>]*>.*?</noscript>",
            "(?is)<template\\b[^>]*>.*?</template>",
            "(?is)<head\\b[^>]*>.*?</head>",
        ]
        for pattern in invisibleBlocks {
            text = text.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
        }
        // … dann alle übrigen Tags durch Leerzeichen ersetzen (trennt Blöcke),
        // Entities dekodieren und Whitespace normalisieren.
        text = text.replacingOccurrences(of: "(?s)<[^>]+>", with: " ", options: .regularExpression)
        text = decodeEntities(text)
        text = text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Enthält der sichtbare Text das Keyword (ohne Groß-/Kleinschreibung)?
    public static func containsKeyword(_ keyword: String, in html: String) -> Bool {
        visibleText(from: html).range(of: keyword, options: [.caseInsensitive]) != nil
    }

    /// Block-Level-Tags, an deren Grenzen der sichtbare Text in getrennte
    /// Blöcke zerfällt (im Gegensatz zu Inline-Tags wie `<b>`/`<span>`).
    private static let blockTagPattern =
        #"(?i)</?(p|div|section|article|header|footer|main|aside|nav|ul|ol|li|dl|dt|dd|table|thead|tbody|tfoot|tr|th|td|h[1-6]|br|hr|blockquote|pre|figure|figcaption|form|fieldset|address)\b[^>]*>"#

    /// Zerlegt HTML in sichtbare Textblöcke. Grundlage für die automatische
    /// Erkennung: An Block-Level-Tags wird ein Umbruch eingefügt, danach wie
    /// bei `visibleText` bereinigt und in Zeilen aufgeteilt. Leere Blöcke
    /// werden verworfen.
    public static func visibleBlocks(from html: String) -> [String] {
        var text = html
        let invisibleBlocks = [
            "(?is)<!--.*?-->",
            "(?is)<script\\b[^>]*>.*?</script>",
            "(?is)<style\\b[^>]*>.*?</style>",
            "(?is)<noscript\\b[^>]*>.*?</noscript>",
            "(?is)<template\\b[^>]*>.*?</template>",
            "(?is)<head\\b[^>]*>.*?</head>",
        ]
        for pattern in invisibleBlocks {
            text = text.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
        }
        // Block-Level-Tags in Umbrüche verwandeln, damit Blockgrenzen erhalten
        // bleiben; alle übrigen (Inline-)Tags dann durch Leerzeichen ersetzen.
        text = text.replacingOccurrences(of: blockTagPattern, with: "\n", options: .regularExpression)
        text = text.replacingOccurrences(of: "(?s)<[^>]+>", with: " ", options: .regularExpression)
        text = decodeEntities(text)

        return text
            .split(separator: "\n")
            .map { line in
                line
                    .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter { !$0.isEmpty }
    }

    // MARK: - Entities

    private static let namedEntities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'",
        "nbsp": "\u{00A0}",
        "auml": "ä", "ouml": "ö", "uuml": "ü",
        "Auml": "Ä", "Ouml": "Ö", "Uuml": "Ü", "szlig": "ß",
        "eacute": "é", "egrave": "è", "agrave": "à",
        "ndash": "–", "mdash": "—", "hellip": "…", "euro": "€",
    ]

    static func decodeEntities(_ input: String) -> String {
        guard input.contains("&") else { return input }
        var result = ""
        result.reserveCapacity(input.count)
        var index = input.startIndex
        while index < input.endIndex {
            let character = input[index]
            guard character == "&" else {
                result.append(character)
                index = input.index(after: index)
                continue
            }
            // Bis zum ";" lesen (Entity-Namen sind kurz; alles andere ist
            // ein nacktes "&" und bleibt stehen).
            var nameEnd = input.index(after: index)
            var name = ""
            var terminated = false
            while nameEnd < input.endIndex, name.count < 10 {
                let c = input[nameEnd]
                if c == ";" {
                    terminated = true
                    break
                }
                name.append(c)
                nameEnd = input.index(after: nameEnd)
            }
            if terminated, let decoded = decodeEntity(named: name) {
                result.append(decoded)
                index = input.index(after: nameEnd)
            } else {
                result.append(character)
                index = input.index(after: index)
            }
        }
        return result
    }

    private static func decodeEntity(named name: String) -> String? {
        if name.hasPrefix("#") {
            let numeric = name.dropFirst()
            let value: UInt32?
            if numeric.hasPrefix("x") || numeric.hasPrefix("X") {
                value = UInt32(numeric.dropFirst(), radix: 16)
            } else {
                value = UInt32(numeric)
            }
            guard let value, let scalar = Unicode.Scalar(value) else { return nil }
            return String(Character(scalar))
        }
        return namedEntities[name]
    }
}
