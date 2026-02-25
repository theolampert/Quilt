# Peritext Implementation Specification

**Version:** 1.0
**Last Updated:** 2026-01-31
**Status:** Implemented

## Table of Contents

1. [Overview](#overview)
2. [Character Metadata Structure](#character-metadata-structure)
3. [Tombstone-Based Deletion](#tombstone-based-deletion)
4. [Mark Application Algorithm](#mark-application-algorithm)
5. [Anchor Type Differentiation](#anchor-type-differentiation)
6. [Formatting Inheritance](#formatting-inheritance)
7. [Mark Conflict Resolution](#mark-conflict-resolution)
8. [Mark Operation Deduplication](#mark-operation-deduplication)
9. [Rendering and Queries](#rendering-and-queries)
10. [API Reference](#api-reference)
11. [Implementation Notes](#implementation-notes)

---

## Overview

This document specifies Quilt's implementation of the Peritext CRDT as described in the [Ink & Switch Peritext paper](https://www.inkandswitch.com/peritext/). Peritext extends operation-based CRDTs with sophisticated rich-text formatting that preserves user intent during collaborative editing.

### Key Innovations

The Peritext implementation transforms Quilt from a plain-text CRDT into a full rich-text collaborative editor by:

1. **Character Metadata**: Each character maintains rich metadata including formatting information
2. **Tombstones**: Deleted characters remain as tombstones to maintain stable references
3. **Intent Preservation**: Mark application and inheritance algorithms preserve formatting intent
4. **Conflict-free Formatting**: Deterministic resolution of conflicting formatting operations

### Design Goals

- **Convergence**: All replicas converge to identical states after applying the same operations
- **Causality**: Operations maintain causal relationships through OpID ordering
- **Intent Preservation**: User formatting intent is preserved across concurrent edits
- **Performance**: Efficient mark application and queries for real-time editing

---

## Character Metadata Structure

### Overview

The fundamental change from plain-text to rich-text is the character representation. Instead of storing plain `Character` values, we store `CharacterMetadata` structs containing the character and its formatting information.

### Type Definition

```swift
public struct CharacterMetadata: Sendable, Equatable, Hashable {
    public let opId: OpID
    public let value: Character
    public var deleted: Bool
    public var markOpsBefore: Set<Operation>
    public var markOpsAfter: Set<Operation>
}
```

### Fields

#### `opId: OpID`
- Unique identifier for this character
- Created when the character is inserted
- Never changes (immutable)
- Used for position references and mark anchors

#### `value: Character`
- The actual Unicode character
- Immutable after insertion

#### `deleted: Bool`
- Tombstone flag indicating if this character has been deleted
- Mutable (changes when character is removed)
- Deleted characters remain in `currentContent` but are filtered from visible text

#### `markOpsBefore: Set<Operation>`
- Set of mark operations that start or end **before** this character
- Used to track formatting boundaries at the character's leading edge
- Operations where the mark anchor is `.before(this.opId)`

#### `markOpsAfter: Set<Operation>`
- Set of mark operations that start or end **after** this character
- Used to track formatting boundaries at the character's trailing edge
- Operations where the mark anchor is `.after(this.opId)`

### Storage

The main document stores an array of `CharacterMetadata`:

```swift
public private(set) var currentContent: [CharacterMetadata] = []
```

This replaces the previous `[Operation]` storage, providing direct access to character formatting.

### Internal vs Visible Indices

**Important distinction:**

- **Internal index**: Position in `currentContent` array (includes tombstones)
- **Visible index**: Position in visible text (excludes tombstones)

All public APIs use **visible indices**. Internal methods convert between representations as needed.

---

## Tombstone-Based Deletion

### Overview

Unlike traditional text editors that physically remove deleted characters, Peritext maintains deleted characters as "tombstones" to preserve stable position references for concurrent operations.

### Deletion Behavior

When a character is deleted:

```swift
// OLD: currentContent.remove(at: idx)
// NEW:
currentContent[idx].deleted = true
```

The character remains in `currentContent` but with `deleted = true`.

### Rationale

**Problem:** If characters are physically removed, position references (OpIDs) can become invalid:

1. User A deletes character at position 5
2. User B (concurrently) inserts at position 6 (after character 5's OpID)
3. When merged, position 6 no longer exists → insertion fails or occurs at wrong position

**Solution:** Tombstones maintain stable references:

1. User A marks character 5 as deleted
2. User B inserts after character 5's OpID
3. When merged, character 5 still exists (as tombstone), so insertion succeeds at correct position

### Visible Text Computation

To get visible text, filter out tombstones:

```swift
public var text: String {
    currentContent
        .filter { !$0.deleted }
        .map { $0.value }
        .reduce(into: "") { $0.append($1) }
}
```

### Formatting with Tombstones

When inserting at a position after a deleted character, the algorithm scans backward to find the nearest non-deleted character for formatting inheritance:

```swift
var scanIdx = afterIndex
while scanIdx >= 0 && currentContent[scanIdx].deleted {
    scanIdx -= 1
}
```

This ensures formatting doesn't "leak" from deleted text.

---

## Mark Application Algorithm

### Overview

Mark application is the core algorithm that applies formatting to characters. It implements the Peritext specification for how marks propagate through the document.

### Algorithm Steps

When applying a mark operation with `start` and `end` span markers:

1. **Find positions**: Locate the internal indices for start and end OpIDs
2. **Copy preceding marks**: Copy `markOpsAfter` from the preceding character to `markOpsBefore` of the start character
3. **Add mark to start**: Add operation to `markOpsBefore` or `markOpsAfter` of start character based on anchor type
4. **Propagate through range**: Add operation to `markOpsBefore` of all middle characters
5. **Add mark to end**: Add operation to appropriate set on end character based on anchor type

### Code Implementation

```swift
private mutating func applyMark(
    operation: Operation,
    markType: MarkType,
    start: SpanMarker,
    end: SpanMarker,
    isAdding: Bool
) {
    guard let startIdx = findPosition(for: start),
          let endIdx = findPosition(for: end) else {
        return
    }

    if isAdding {
        // Step 1: Copy preceding marks
        if startIdx > 0 {
            let precedingMarks = currentContent[startIdx - 1].markOpsAfter
            currentContent[startIdx].markOpsBefore.formUnion(precedingMarks)
        }

        // Step 2: Add to start based on anchor type
        switch start {
        case .before:
            currentContent[startIdx].markOpsBefore.insert(operation)
        case .after:
            currentContent[startIdx].markOpsAfter.insert(operation)
        }

        // Step 3: Propagate through middle characters
        for idx in (startIdx + 1)..<endIdx {
            currentContent[idx].markOpsBefore.insert(operation)
        }

        // Step 4: Add to end based on anchor type
        if startIdx != endIdx {
            switch end {
            case .before:
                currentContent[endIdx].markOpsBefore.insert(operation)
            case .after:
                currentContent[endIdx].markOpsAfter.insert(operation)
            }
        }
    }
}
```

### Mark Removal

Mark removal finds all `addMark` operations matching the mark type and filters them out:

```swift
// Filter out addMark operations matching the mark type
currentContent[idx].markOpsBefore = currentContent[idx].markOpsBefore.filter { op in
    if case let .addMark(type, _, _) = op.type {
        return type != markType
    }
    return true
}
```

### Example

Consider marking "Hello" with bold from index 1 to 3:

```
Before: H e l l o
After:  H [e l] l o  (brackets = bold)

Mark operation: addMark(.bold, .before(e.opId), .before(l.opId))

Result:
- 'e': markOpsBefore contains bold operation
- 'l': markOpsBefore contains bold operation
```

---

## Anchor Type Differentiation

### Overview

Different types of formatting have different "growth behaviors" when text is inserted at their boundaries. Peritext uses `.before` and `.after` anchor types to specify this behavior.

### Anchor Types

#### `.before(OpID)`
- Mark boundary is **before** the character
- Inserting text before this character **includes** it in the mark
- Used for **start** of all marks
- Used for **end** of expanding marks (bold, italic)

#### `.after(OpID)`
- Mark boundary is **after** the character
- Inserting text after this character **excludes** it from the mark
- Used for **end** of non-expanding marks (links)

### Growth Behavior

#### Expanding Marks (Bold, Italic, Underline)

Use `.before` on both start and end:

```swift
addMark(.bold, fromIndex: 1, toIndex: 3)
// Creates: .before(chars[1].opId), .before(chars[2].opId)
```

**Example:**
```
Text:      H e l l o
Bold:        [e l]
Insert 'X' after 'l': H e l X l o
Result:      [e l X] l o    ← Bold expands to include X
```

#### Non-Expanding Marks (Links)

Use `.before` on start, `.after` on end:

```swift
addMark(.link, fromIndex: 1, toIndex: 3)
// Creates: .before(chars[1].opId), .after(chars[2].opId)
```

**Example:**
```
Text:      H e l l o
Link:        [e l]
Insert 'X' after 'l': H e l X l o
Result:      [e l] X l o    ← Link does NOT expand to include X
```

### Implementation

Mark types specify their anchor behavior:

```swift
extension MarkType {
    var isExpanding: Bool {
        switch self {
        case .bold, .italic, .underline:
            return true
        case .color:
            return true
        // Non-expanding marks would return false
        }
    }

    func endAnchorType(for opId: OpID) -> SpanMarker {
        return isExpanding ? .before(opId) : .after(opId)
    }
}
```

---

## Formatting Inheritance

### Overview

When text is inserted within or adjacent to formatted text, it should inherit that formatting. This is a key aspect of intent preservation.

### Inheritance Rules

1. **Insertion in middle of formatted text**: Inherits formatting
2. **Insertion at boundary of formatted text**: Depends on anchor type (`.before` vs `.after`)
3. **Insertion after deleted text**: Scans backward to find nearest non-deleted character

### Algorithm

```swift
private func computeActiveMarks(afterIndex: Int) -> Set<Operation> {
    guard afterIndex >= 0 && afterIndex < currentContent.count else {
        return []
    }

    // Scan backward past tombstones
    var scanIdx = afterIndex
    while scanIdx >= 0 && currentContent[scanIdx].deleted {
        scanIdx -= 1
    }

    if scanIdx >= 0 {
        // Combine both markOpsBefore and markOpsAfter
        let allMarks = currentContent[scanIdx].markOpsBefore
            .union(currentContent[scanIdx].markOpsAfter)
        return allMarks
    }

    return []
}
```

### Application During Insertion

When inserting a character:

```swift
let inheritedMarks = computeActiveMarks(afterIndex: afterIdx)

var charMetadata = CharacterMetadata(
    opId: operation.opId,
    value: character,
    deleted: false,
    markOpsBefore: inheritedMarks,
    markOpsAfter: inheritedMarks
)
```

The newly inserted character starts with both `markOpsBefore` and `markOpsAfter` set to the inherited marks.

### Example

```
Initial:  H [e l] l o  (brackets = bold)
Insert 'X' at index 2 (after 'e'):

1. Find afterIndex = internal index of 'e'
2. Compute active marks at 'e' → {bold operation}
3. Create 'X' with markOpsBefore = {bold}, markOpsAfter = {bold}

Result:   H [e X l] l o  (X inherits bold)
```

---

## Mark Conflict Resolution

### Overview

Some mark types are mutually exclusive (e.g., a character can't be both red and blue). Peritext uses **last-write-wins** (LWW) based on OpID ordering to resolve conflicts.

### Conflict Groups

Marks are grouped by conflict domains:

```swift
extension MarkType {
    var conflictGroup: String? {
        switch self {
        case .color:
            return "color"
        case .bold, .italic, .underline:
            return nil  // Non-conflicting
        }
    }
}
```

Marks with the same `conflictGroup` are mutually exclusive.

### Resolution Algorithm

```swift
private func resolveConflicts(_ marks: [MarkType]) -> Set<MarkType> {
    var result = Set<MarkType>()
    var conflictGroups: [String: MarkType] = [:]

    for mark in marks {
        if let group = mark.conflictGroup {
            // Last one wins (marks are sorted by OpID)
            conflictGroups[group] = mark
        } else {
            // Non-conflicting marks all included
            result.insert(mark)
        }
    }

    // Add winners from conflict groups
    for (_, mark) in conflictGroups {
        result.insert(mark)
    }

    return result
}
```

### Example

```
Operations (sorted by OpID):
1. addMark(.color("red"), 0, 5)    OpID: (counter:10, user:A)
2. addMark(.color("blue"), 0, 5)   OpID: (counter:11, user:A)

Resolution:
- Both operations in "color" conflict group
- OpID (11, A) > OpID (10, A)
- Winner: .color("blue")

Result: All characters are blue
```

### Determinism

The resolution is deterministic because:
1. Operations are sorted by OpID (counter first, then UUID)
2. Last operation in sorted order wins
3. All replicas sort identically → same winner

---

## Mark Operation Deduplication

### Overview

When multiple users concurrently apply the same formatting to the same range, the merge algorithm deduplicates these identical operations to avoid redundancy.

### Deduplication Criteria

Two `addMark` operations are considered duplicates if:
1. Same `MarkType`
2. Same `start` span marker
3. Same `end` span marker

Two `removeMark` operations use the same criteria.

### Algorithm

During merge, after sorting operations:

```swift
for op in sorted {
    if case let .addMark(type, start, end) = op.type {
        let duplicates = sorted.filter { other in
            if case let .addMark(otherType, otherStart, otherEnd) = other.type,
               type == otherType && start == otherStart && end == otherEnd {
                return true
            }
            return false
        }

        if duplicates.count > 1 && !processed.contains(op.opId) {
            let winner = duplicates.min { $0.opId < $1.opId }!
            deduped.append(winner)
            processed.formUnion(duplicates.map { $0.opId })
        }
        // ...
    }
}
```

### Winner Selection

Among duplicates, the operation with the **greatest OpID** wins (deterministic tie-breaking). This follows the Peritext specification: "the winning operation is the one with the greater counter, or the one with the greater node ID if the counters are the same."

### Example

```
User A and User B both apply bold to "Hello" at indices 0-5:

Op1: addMark(.bold, .before(H.opId), .before(o.opId))  OpID: (5, user:A)
Op2: addMark(.bold, .before(H.opId), .before(o.opId))  OpID: (3, user:B)

Deduplication:
- Operations are duplicates (same type, start, end)
- OpID (5, A) > OpID (3, B)
- Winner: Op1 (User A's operation has greater counter)
- Result: Only Op1 is kept in operation log
```

---

## Rendering and Queries

### Overview

The implementation provides APIs to query which marks are active on characters and retrieve formatted content for rendering.

### Active Marks Query

Query marks at a specific visible index:

```swift
public func getActiveMarks(atIndex: Int) -> Set<MarkType>
```

**Algorithm:**
1. Convert visible index to internal index
2. Combine `markOpsBefore` and `markOpsAfter` for that character
3. Extract mark types from operations
4. Sort operations by OpID
5. Apply conflict resolution
6. Return resulting mark types

**Example:**
```swift
let marks = quilt.getActiveMarks(atIndex: 2)
// Returns: {.bold, .italic}
```

### Formatted Content

Retrieve all visible text with formatting information:

```swift
public func getFormattedContent() -> [(character: Character, marks: Set<MarkType>)]
```

**Returns:** Array of tuples, each containing a character and its active marks.

**Algorithm:**
1. Filter `currentContent` to non-deleted characters
2. For each character:
   - Combine `markOpsBefore` and `markOpsAfter`
   - Extract and sort mark operations
   - Apply conflict resolution
   - Create tuple with character and marks
3. Return array

**Example:**
```swift
let content = quilt.getFormattedContent()
// [
//   (character: 'H', marks: {}),
//   (character: 'e', marks: {.bold}),
//   (character: 'l', marks: {.bold, .italic}),
//   ...
// ]
```

### Character Metadata Access

Direct access to character metadata (for advanced use cases):

```swift
public func getCharacterMetadata(atIndex: Int) -> CharacterMetadata?
```

---

## API Reference

### Public Methods

#### Insertion

```swift
public mutating func insert(character: Character, atIndex: Int)
```

Inserts a character at the specified **visible index**.

- Automatically inherits formatting from context
- `atIndex`: Visible position (0-based, excludes deleted characters)

#### Deletion

```swift
public mutating func remove(atIndex: Int)
```

Marks a character as deleted (tombstone).

- `atIndex`: Visible position of character to delete

#### Add Formatting

```swift
public mutating func addMark(
    mark: MarkType,
    fromIndex: Int,
    toIndex: Int
)
```

Applies formatting to a range of text.

- `fromIndex`: Start of range (inclusive)
- `toIndex`: End of range (**exclusive**)
- Uses appropriate anchor types based on mark type

**Example:**
```swift
quilt.addMark(mark: .bold, fromIndex: 0, toIndex: 3)
// Marks characters at visible indices 0, 1, 2 (NOT 3)
```

#### Remove Formatting

```swift
public mutating func removeMark(
    mark: MarkType,
    fromIndex: Int,
    toIndex: Int
)
```

Removes formatting from a range.

- Parameters same as `addMark`
- `toIndex` is exclusive

#### Query Marks

```swift
public func getActiveMarks(atIndex: Int) -> Set<MarkType>
```

Returns the marks active at a visible position.

#### Get Formatted Content

```swift
public func getFormattedContent() -> [(character: Character, marks: Set<MarkType>)]
```

Returns all visible text with formatting metadata.

#### Get Text

```swift
public var text: String { get }
```

Returns the visible text as a plain string (no formatting).

#### Merge

```swift
public mutating func merge(_ quilt: Quilt)
```

Merges another document's operations.

- Deduplicates identical operations
- Maintains deterministic ordering
- Automatically calls `commit()` to apply changes

### Index Semantics

**Important:** All public API indices are **visible indices** (exclude deleted characters).

- `fromIndex`: Inclusive
- `toIndex`: **Exclusive** (standard range semantics)

**Example:**
```
Text:     H e l l o
Indices:  0 1 2 3 4

addMark(.bold, fromIndex: 1, toIndex: 3)
Marks:      [e l]      (indices 1 and 2, NOT 3)
```

---

## Implementation Notes

### Performance Considerations

1. **Mark Queries**: O(m) where m = number of marks on character (typically small)
2. **Formatted Content**: O(n × m) where n = number of characters
3. **Mark Application**: O(n) where n = length of marked range
4. **Merge**: O(n log n) where n = total operations (dominated by sorting)

### Memory Usage

- Each character stores two sets of operations (`markOpsBefore`, `markOpsAfter`)
- Tombstones remain in memory until compaction (not yet implemented)
- Operation log grows linearly with edits (compaction planned for future)

### Thread Safety

All types are `Sendable`, but `Quilt` itself uses `mutating` methods and is not thread-safe. Use external synchronization (locks, actors) for concurrent access.

### Codability

`CharacterMetadata` is not currently `Codable` because it contains `Set<Operation>`. To serialize:
1. Serialize the `operationLog` (which is `Codable`)
2. Reconstruct `currentContent` via `commit()` after deserialization

### Testing

Comprehensive test suite in `Tests/QuiltTests/QuiltTests.swift`:

- 20 tests covering all major functionality
- Tests for concurrent edits, mark operations, inheritance, conflicts
- Edge cases: empty documents, tombstones, invalid indices
- Performance test with 2000+ character document

Run tests:
```bash
swift test
```

### Future Enhancements

Potential improvements not yet implemented:

1. **Operation Log Compaction**: Remove redundant operations and compress tombstones
2. **More Mark Types**: Links, font sizes, font families, highlights
3. **Nested Marks**: Tree-structured marks for complex formatting
4. **Undo/Redo**: Leverage operation log for history navigation
5. **Incremental Rendering**: Efficient updates for large documents
6. **Collaborative Cursors**: Track and display multiple user cursors

### References

- **Peritext Paper**: [Ink & Switch - Peritext](https://www.inkandswitch.com/peritext/)
- **CRDT Overview**: [crdt.tech](https://crdt.tech/)
- **Automerge**: Reference CRDT implementation (inspiration)

---

## Revision History

| Version | Date       | Changes |
|---------|------------|---------|
| 1.0     | 2026-01-31 | Initial specification document |

---

*This specification describes the implemented Peritext CRDT in Quilt v1.0. For implementation details, see the source code in `Sources/Quilt/`.*
