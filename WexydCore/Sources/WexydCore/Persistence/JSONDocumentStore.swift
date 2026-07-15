import Foundation

public enum StoreError: Error, Equatable {
    /// Die Datei stammt von einer neueren App-Version.
    case incompatibleSchema(found: Int, supported: Int)
}

/// Minimaler dateibasierter Speicher: ein Codable-Wert pro JSON-Datei,
/// verpackt in einen versionierten Umschlag. Kein Datenbanksystem — bewusst.
///
/// Schreiben ist atomar (temporäre Datei + Rename via `.atomic`), damit ein
/// Absturz mitten im Schreiben nie eine halbe Datei hinterlässt.
public struct JSONDocumentStore<Value: Codable> {
    private struct Envelope: Codable {
        var schemaVersion: Int
        var payload: Value
    }

    public let fileURL: URL
    public let schemaVersion: Int

    public init(fileURL: URL, schemaVersion: Int = 1) {
        self.fileURL = fileURL
        self.schemaVersion = schemaVersion
    }

    /// Lädt den Wert; `nil`, wenn die Datei (noch) nicht existiert.
    public func load() throws -> Value? {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return nil
        }
        let data = try Data(contentsOf: fileURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let envelope = try decoder.decode(Envelope.self, from: data)
        guard envelope.schemaVersion <= schemaVersion else {
            throw StoreError.incompatibleSchema(found: envelope.schemaVersion, supported: schemaVersion)
        }
        return envelope.payload
    }

    public func save(_ value: Value) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(Envelope(schemaVersion: schemaVersion, payload: value))
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: fileURL, options: .atomic)
    }
}
