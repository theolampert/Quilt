import Foundation

/// Represents a persisted snapshot of a Quilt document
/// Includes version information for future migration support
public struct QuiltSnapshot: Codable, Sendable {
    /// The version of the snapshot format (for future migration)
    public let version: Int

    /// The user ID associated with this document
    public let user: UUID

    /// The counter value for operation IDs
    public let counter: Int

    /// The operation log
    public let operationLog: [Operation]

    /// The current content (character metadata)
    public let currentContent: [CharacterMetadata]

    /// Initializes a snapshot from a Quilt document
    init(from quilt: Quilt) {
        self.version = 1  // Current snapshot format version
        self.user = quilt.user
        self.counter = quilt.counter
        self.operationLog = Array(quilt.operationLog)
        self.currentContent = quilt.currentContent
    }
}

/// Extension to add persistence capabilities to Quilt
extension Quilt {
    /// Current snapshot format version
    private static let currentVersion = 1

    /// Creates a Quilt document from a snapshot
    /// - Parameter snapshot: The snapshot to restore from
    /// - Returns: A Quilt document with the state from the snapshot
    public static func from(snapshot: QuiltSnapshot) -> Quilt {
        var quilt = Quilt(user: snapshot.user)
        quilt.counter = snapshot.counter
        quilt.operationLog = ContiguousArray(snapshot.operationLog)
        quilt.currentContent = snapshot.currentContent

        // Rebuild transient state
        quilt.rebuildIndex()
        quilt.invalidateCache()

        return quilt
    }

    /// Creates a snapshot of the current document state
    /// - Returns: A snapshot that can be persisted
    public func snapshot() -> QuiltSnapshot {
        QuiltSnapshot(from: self)
    }

    /// Saves the document to JSON data
    /// - Returns: JSON data representing the document
    /// - Throws: Encoding errors
    public func toJSON() throws -> Data {
        let snapshot = self.snapshot()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(snapshot)
    }

    /// Loads a document from JSON data
    /// - Parameter data: JSON data to decode
    /// - Returns: A Quilt document
    /// - Throws: Decoding errors
    public static func fromJSON(_ data: Data) throws -> Quilt {
        let decoder = JSONDecoder()
        let snapshot = try decoder.decode(QuiltSnapshot.self, from: data)
        return from(snapshot: snapshot)
    }

    /// Saves the document to binary data (more compact than JSON)
    /// - Returns: Binary data representing the document
    /// - Throws: Encoding errors
    public func toBinary() throws -> Data {
        let snapshot = self.snapshot()
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        return try encoder.encode(snapshot)
    }

    /// Loads a document from binary data
    /// - Parameter data: Binary data to decode
    /// - Returns: A Quilt document
    /// - Throws: Decoding errors
    public static func fromBinary(_ data: Data) throws -> Quilt {
        let decoder = PropertyListDecoder()
        let snapshot = try decoder.decode(QuiltSnapshot.self, from: data)
        return from(snapshot: snapshot)
    }
}
