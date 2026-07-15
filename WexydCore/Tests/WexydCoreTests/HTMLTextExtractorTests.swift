import XCTest
@testable import WexydCore

final class HTMLTextExtractorTests: XCTestCase {
    func testStripsTagsAndNormalizesWhitespace() {
        let html = """
        <html><body>
          <div class="stock">
            <h1>Produkt</h1>
            <p>Leider   <b>ausverkauft</b>!</p>
          </div>
        </body></html>
        """
        XCTAssertEqual(HTMLTextExtractor.visibleText(from: html), "Produkt Leider ausverkauft !")
    }

    func testIgnoresInvisibleBlocks() {
        let html = """
        <html>
        <head><meta name="description" content="jetzt verfügbar"><title>verfügbar?</title></head>
        <body>
          <script>var status = "verfügbar";</script>
          <style>.available { color: green; }</style>
          <!-- verfügbar ab morgen -->
          <noscript>verfügbar ohne JS</noscript>
          <p>ausverkauft</p>
        </body>
        </html>
        """
        let text = HTMLTextExtractor.visibleText(from: html)
        XCTAssertEqual(text, "ausverkauft")
        XCTAssertFalse(HTMLTextExtractor.containsKeyword("verfügbar", in: html))
        XCTAssertTrue(HTMLTextExtractor.containsKeyword("ausverkauft", in: html))
    }

    func testDecodesEntities() {
        XCTAssertEqual(HTMLTextExtractor.decodeEntities("Gr&ouml;&szlig;e &amp; Preis: 9&#8364; &#x21;"), "Größe & Preis: 9€ !")
        // Nacktes "&" ohne Entity bleibt erhalten.
        XCTAssertEqual(HTMLTextExtractor.decodeEntities("Fisch & Chips"), "Fisch & Chips")
    }

    func testKeywordMatchIsCaseInsensitive() {
        let html = "<p>AUSVERKAUFT</p>"
        XCTAssertTrue(HTMLTextExtractor.containsKeyword("ausverkauft", in: html))
    }
}
