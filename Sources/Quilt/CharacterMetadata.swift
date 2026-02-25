import Foundation

/// Represents a character in the Quilt document with rich metadata for formatting
/// This is the core data structure that enables Peritext's intent preservation
public struct CharacterMetadata: Sendable, Equatable, Hashable, Codable {
    /// Unique identifier for this character
    public let opId: OpID

    /// The actual character value
    public let value: Character

    /// Tombstone flag - true if this character has been deleted
    /// Deleted characters remain in the document to maintain stable position references
    public var deleted: Bool

    /// Mark operations that start or end before this character
    /// Used to track formatting boundaries at the start of this character position
    public var markOpsBefore: Set<Operation>

    /// Mark operations that start or end after this character
    /// Used to track formatting boundaries at the end of this character position
    public var markOpsAfter: Set<Operation>

    public init(
        opId: OpID,
        value: Character,
        deleted: Bool = false,
        markOpsBefore: Set<Operation> = [],
        markOpsAfter: Set<Operation> = []
    ) {
        self.opId = opId
        self.value = value
        self.deleted = deleted
        self.markOpsBefore = markOpsBefore
        self.markOpsAfter = markOpsAfter
    }
}
