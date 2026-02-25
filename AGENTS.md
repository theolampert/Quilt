# AGENTS.md - AI Agent Guide for Quilt

This document provides context for AI agents (like Claude Code) working with the Quilt codebase.

> **📋 For detailed Peritext implementation specification, see [specs/peritext-implementation.md](specs/peritext-implementation.md)**

## Project Overview

**Quilt** is an operation-based Conflict-free Replicated Data Type (CRDT) library for rich text editing in Swift. It enables collaborative editing where multiple users can make concurrent edits that automatically merge without conflicts while preserving formatting intent.

Quilt implements the **Peritext CRDT** as described in the [Ink & Switch paper](https://www.inkandswitch.com/peritext/), providing sophisticated rich-text formatting with intent preservation.

### Key Concepts

- **Operation-based CRDT**: Each edit is an immutable `Operation` that gets replicated across all document instances
- **Operation Log**: Linear history of all operations, enabling replay and merge
- **OpID**: Unique identifier combining counter (sequence number) + user UUID for deterministic ordering
- **Intent Preservation**: The merge algorithm deduplicates identical concurrent operations to maintain formatting intent

### Tech Stack

- **Language**: Swift 6.0+
- **Package Manager**: Swift Package Manager (SPM)
- **Testing**: Swift Testing framework (0.99.0+)
- **Platforms**: iOS 15+, macOS 12+, tvOS 13+, watchOS 7+
- **Code Quality**: SwiftLint, SwiftFormat

## Architecture

### Core Types

All core types are in `/Sources/Quilt/`:

1. **`Quilt.swift`** - Main document class
   - `operationLog: [Operation]` - Complete history of operations
   - `currentContent: [CharacterMetadata]` - Current text state with rich metadata (derived from operations)
   - `counter: Int` - Local operation sequence number
   - `userId: UUID` - Unique identifier for this document instance
   - Key methods: `insert()`, `remove()`, `addMark()`, `removeMark()`, `merge()`, `commit()`, `getActiveMarks()`, `getFormattedContent()`

1a. **`CharacterMetadata.swift`** - Character with formatting metadata (Peritext)
   - `opId: OpID` - Unique identifier for this character
   - `value: Character` - The actual character
   - `deleted: Bool` - Tombstone flag for deletions
   - `markOpsBefore: Set<Operation>` - Mark operations starting/ending before this character
   - `markOpsAfter: Set<Operation>` - Mark operations starting/ending after this character

2. **`Operation.swift`** - Individual change representation
   - `opId: OpID` - Unique operation identifier
   - `type: OpType` - What kind of operation (insert, remove, addMark, removeMark)
   - `afterId: OpID?` - Position reference for insert operations
   - Conforms to: `Identifiable`, `Codable`, `Equatable`, `Sendable`, `Hashable`

3. **`OpID.swift`** - Operation identifier with deterministic ordering
   - `counter: Int` - Lamport-style sequence number
   - `uuid: UUID` - User identifier for tie-breaking
   - Ordering: counter first, then UUID string comparison

4. **`OpType.swift`** - Operation types enum
   - `.insert(Character)` - Add a character
   - `.remove(OpID)` - Remove a character by reference
   - `.addMark(MarkType, SpanMarker, SpanMarker)` - Apply formatting
   - `.removeMark(MarkType, SpanMarker, SpanMarker)` - Remove formatting

5. **`MarkType.swift`** - Formatting options
   - `.bold`, `.italic`, `.underline` - Expanding marks (grow when text inserted at boundaries)
   - `.color(String)` - Exclusive mark (conflicts resolved by last-write-wins)

6. **`SpanMarker.swift`** - Range boundary markers
   - `.before(OpID)`, `.after(OpID)` - Position relative to operations

### Data Flow

```
User Action → Create Operation → Add to operationLog → Apply via patch() → Increment counter
```

### Merge Algorithm

Located in `Quilt.swift:merge()`:
1. Identify new operations from remote document
2. Combine operation logs
3. Deduplicate operations (identical insert ops with same character and afterId)
4. Sort by OpID for deterministic ordering
5. Recompute `currentContent` by replaying all operations via `commit()`

## Code Organization

```
Quilt/
├── Sources/Quilt/
│   ├── Quilt.swift              # Main document class
│   ├── CharacterMetadata.swift # Character with formatting metadata
│   ├── Operation.swift          # Operation model
│   ├── OpID.swift              # Operation identifier
│   ├── OpType.swift            # Operation types enum
│   ├── MarkType.swift          # Formatting types
│   ├── SpanMarker.swift        # Range markers
│   ├── Array+safeIndex.swift  # Safe array indexing utility
│   └── Character+Codable.swift # Character serialization
├── Tests/QuiltTests/
│   └── QuiltTests.swift        # Comprehensive test suite (20 tests)
├── specs/
│   └── peritext-implementation.md # Detailed Peritext implementation spec
├── Package.swift               # SPM package definition
├── .swiftlint.yml             # Linting rules
├── agents.md                   # AI agent guide (this file)
└── .github/workflows/test.yml # CI configuration
```

## Development Practices

### Code Style

- **Max line width**: 120 characters
- **Formatting**: Enforced by SwiftFormat
- **Linting**: SwiftLint with strict rules (see `.swiftlint.yml`)
- **Naming**: Standard Swift conventions (camelCase for properties/methods, PascalCase for types)

### Key Design Principles

1. **Immutability**: Operations are never modified after creation
2. **Determinism**: Same operation log always produces same content
3. **Type Safety**: Leverage Swift's type system (Sendable, Codable, etc.)
4. **Crash Safety**: Use safe array indexing, handle edge cases
5. **Performance**: Consider operation log size for large documents

### Common Patterns

- Use `opId` to reference character positions (not array indices)
- Always call `commit()` after modifying `operationLog` to update `currentContent`
- Operations use `afterId` to maintain position independence
- Merge operations are commutative and associative

## Testing

### Test Location
`/Tests/QuiltTests/QuiltTests.swift`

### Test Categories

1. **Basic Operations**: Insert, remove, formatting
2. **OpID Ordering**: Deterministic comparison
3. **Merge Scenarios**: Concurrent edits, identical edits, deduplication
4. **Edge Cases**: Empty documents, invalid indices, bounds checking
5. **Performance**: Large text operations

### Running Tests

```bash
swift test                          # Run all tests
swift test --enable-code-coverage  # Run with coverage
swift test --filter testMergeQuilt # Run specific test
```

### CI/CD

GitHub Actions runs tests on Linux (Ubuntu) for every push to main and all PRs.

## Common Tasks

### Adding a New Operation Type

1. Add case to `OpType` enum in `OpType.swift`
2. Add corresponding method to `Quilt` class in `Quilt.swift`
3. Update `patch()` method in `Quilt.swift` to handle the new type
4. Add tests in `QuiltTests.swift`

### Adding a New Mark Type

1. Add case to `MarkType` enum in `MarkType.swift`
2. No other changes needed (uses existing addMark/removeMark infrastructure)
3. Add tests for the new mark type

### Modifying Merge Behavior

The merge algorithm is in `Quilt.swift:merge()`. Key considerations:
- Operation deduplication logic (currently handles identical inserts)
- Sorting must remain deterministic
- `commit()` must be called to apply changes
- Add tests for new merge scenarios

## Important Gotchas

1. **Don't use array indices directly**: Use OpID for position references to handle concurrent operations
2. **Always call commit()**: After modifying `operationLog`, call `commit()` to update `currentContent`
3. **OpID ordering matters**: Counter-first comparison ensures determinism; don't change this without careful consideration
4. **Immutable operations**: Never modify an operation after creation; create a new one
5. **Safe indexing**: Use `Array.subscript(safeIndex:)` extension to avoid crashes
6. **Deduplication**: The merge algorithm deduplicates based on character AND position; changing this affects intent preservation
7. **Visible vs Internal indices**: Public APIs use visible indices (exclude tombstones), internal methods use internal indices (include tombstones)
8. **Tombstones stay in memory**: Deleted characters remain as tombstones; not removed until compaction (not yet implemented)
9. **toIndex is exclusive**: In `addMark(fromIndex:toIndex:)`, toIndex is exclusive (standard range semantics)
10. **Mark inheritance**: Newly inserted characters inherit formatting from context automatically
11. **Conflict resolution**: Last-write-wins for exclusive marks (e.g., colors); determined by OpID ordering

## Current Development Status

**Branch:** `improvements`

**Recently Completed (2026-01-31):**
- ✅ Full Peritext implementation with character metadata
- ✅ Tombstone-based deletion for stable position references
- ✅ Mark application algorithm with anchor type support
- ✅ Formatting inheritance for inserted characters
- ✅ Mark conflict resolution (last-write-wins)
- ✅ Mark operation deduplication in merge
- ✅ Rendering APIs: `getActiveMarks()`, `getFormattedContent()`
- ✅ Comprehensive test suite (20 tests, all passing)

**Next Steps:**
- Operation log compaction/garbage collection
- Additional mark types (links, fonts, highlights)
- Performance optimizations for large documents
- Persistence layer

## Resources

### Documentation
- **[specs/peritext-implementation.md](specs/peritext-implementation.md)** - Detailed implementation specification
  - Character metadata structure
  - Tombstone mechanism
  - Mark application algorithm
  - Formatting inheritance
  - Conflict resolution
  - API reference with examples

### References
- **Peritext** (Ink & Switch): The academic foundation for this implementation
  - Essay: https://www.inkandswitch.com/peritext/
- **CRDTs**: Conflict-free Replicated Data Types overview
  - https://crdt.tech/

### Key Files to Understand
1. Start with **[specs/peritext-implementation.md](specs/peritext-implementation.md)** - comprehensive spec
2. Then `Quilt.swift` - core logic implementation
3. Then `CharacterMetadata.swift` - character structure with formatting
4. Then `Operation.swift` and `OpID.swift` - data model
5. Then `QuiltTests.swift` - see examples in action
6. Finally `OpType.swift`, `MarkType.swift`, `SpanMarker.swift` - supporting types

## Questions to Ask When Working on This Code

1. Does this change maintain deterministic operation ordering?
2. Will concurrent operations merge correctly with this change?
3. Does this preserve user formatting intent?
4. Are there edge cases with empty documents or invalid positions?
5. Does this work correctly across multiple replicas?
6. Is the operation log growing unboundedly? (Consider future compaction)
7. Are new types Codable, Sendable, and Hashable where appropriate?

## Future Considerations

Potential areas for expansion (not yet implemented):
- **Operation log compaction/garbage collection** - Remove redundant operations, compress tombstones
- **Undo/redo support** - Leverage operation log for history navigation
- **Additional mark types** - Links, font families, font sizes, highlights, nested marks
- **Performance optimization** - Incremental rendering for very large documents
- **Persistence layer** - Serialize/deserialize with efficient encoding
- **Network synchronization protocol** - Real-time collaboration over network
- **Collaborative cursors** - Track and display multiple user cursors
- **Rich text selection** - Handle selections that span multiple marks
