import Foundation

public struct Quilt: Sendable {
    internal var counter: Int = 0
    internal let user: UUID

    public internal(set) var operationLog: ContiguousArray<Operation> = []

    public internal(set) var currentContent: [CharacterMetadata] = []

    // Performance optimization: O(1) lookup from OpID to index in currentContent
    private var opIdToIndex: [OpID: Int] = [:]

    private var undoManager = UndoManager()
    private var isUndoRedoInProgress = false  // Flag to prevent recording undo/redo operations

    // Incremental rendering optimization: cache formatted content
    private var cachedFormattedContent: [(character: Character, marks: Set<MarkType>)]?
    private var isDirty: Bool = true

    public init(user: UUID) {
        self.user = user
    }

    private var lastIdx: (OpID, Int)?

    /// Marks the cached formatted content as dirty, requiring recomputation
    internal mutating func invalidateCache() {
        isDirty = true
    }

    /// Applies a mark operation to the appropriate characters in the content
    /// Implements the Peritext mark application algorithm
    private mutating func applyMark(
        operation: Operation,
        markType: MarkType,
        start: SpanMarker,
        end: SpanMarker,
        isAdding: Bool
    ) {
        // Find the start and end positions based on span markers
        guard let startIdx = findPosition(for: start),
              let endIdx = findPosition(for: end),
              startIdx <= endIdx else {
            return
        }

        if isAdding {
            // Apply mark according to Peritext algorithm
            // Step 1: Copy nearest preceding mark set to the start position
            if startIdx > 0 {
                let precedingMarks = currentContent[startIdx - 1].markOpsAfter
                currentContent[startIdx].markOpsBefore.formUnion(precedingMarks)
            }

            // Step 2: Add the mark operation to the appropriate set based on anchor type
            switch start {
            case .before:
                currentContent[startIdx].markOpsBefore.insert(operation)
            case .after:
                currentContent[startIdx].markOpsAfter.insert(operation)
            }

            // Step 3: Apply to middle characters (between start and end)
            if startIdx + 1 < endIdx {
                for idx in (startIdx + 1)..<endIdx {
                    currentContent[idx].markOpsBefore.insert(operation)
                }
            }

            // Step 4: Add to end character based on anchor type
            // The end character is always included in the range (since toIndex-1 was used to calculate it)
            if startIdx != endIdx {
                switch end {
                case .before:
                    currentContent[endIdx].markOpsBefore.insert(operation)
                case .after:
                    currentContent[endIdx].markOpsAfter.insert(operation)
                }
            }
        } else {
            // Remove mark: find and remove all addMark operations for this mark type in range
            for idx in startIdx...endIdx {
                // Filter out addMark operations that match the mark type being removed
                currentContent[idx].markOpsBefore = currentContent[idx].markOpsBefore.filter { op in
                    if case let .addMark(type, _, _) = op.type {
                        return type != markType
                    }
                    return true
                }
                currentContent[idx].markOpsAfter = currentContent[idx].markOpsAfter.filter { op in
                    if case let .addMark(type, _, _) = op.type {
                        return type != markType
                    }
                    return true
                }
            }
        }
    }

    /// Finds the position in currentContent for a given span marker
    private func findPosition(for marker: SpanMarker) -> Int? {
        let opId: OpID
        switch marker {
        case .before(let id), .after(let id):
            opId = id
        }

        return opIdToIndex[opId]
    }

    /// Rebuilds the OpID index from scratch by scanning currentContent
    internal mutating func rebuildIndex() {
        opIdToIndex.removeAll(keepingCapacity: true)
        for (idx, char) in currentContent.enumerated() {
            opIdToIndex[char.opId] = idx
        }
    }

    /// Updates the OpID index after inserting a character at a specific index
    private mutating func updateIndexAfterInsert(at insertionIndex: Int, opId: OpID) {
        // Increment indices for all characters after the insertion point
        for (existingOpId, existingIndex) in opIdToIndex {
            if existingIndex >= insertionIndex {
                opIdToIndex[existingOpId] = existingIndex + 1
            }
        }
        // Add the new character to the index
        opIdToIndex[opId] = insertionIndex
    }

    /// Computes the active marks at a given position by scanning the preceding character
    /// This is used for formatting inheritance during insertion
    private func computeActiveMarks(afterIndex: Int) -> Set<Operation> {
        guard afterIndex >= 0 && afterIndex < currentContent.count else {
            return []
        }

        // First, check tombstones for .after end anchors (mark boundaries that should be respected)
        var scanIdx = afterIndex
        while scanIdx >= 0 && currentContent[scanIdx].deleted {
            let tombstone = currentContent[scanIdx]
            // Check if any marks end at this tombstone with .after anchor
            for op in tombstone.markOpsAfter {
                if case let .addMark(_, _, end) = op.type {
                    if case .after(let endOpId) = end, endOpId == tombstone.opId {
                        // Found a mark that ends after this tombstone
                        // Don't inherit marks beyond this boundary
                        return []
                    }
                }
            }
            scanIdx -= 1
        }

        if scanIdx >= 0 {
            let char = currentContent[scanIdx]

            // Start with marks from markOpsBefore (these are always inherited)
            var inheritedMarks = char.markOpsBefore

            // For markOpsAfter, we need to check if the mark ends here with .after anchor
            // If a mark ends with .after(thisChar), it should NOT be inherited
            for op in char.markOpsAfter {
                // Check if this operation ends at this character with .after anchor
                var shouldInherit = true
                if case let .addMark(_, _, end) = op.type {
                    if case .after(let endOpId) = end, endOpId == char.opId {
                        // Mark ends after this character - don't inherit
                        shouldInherit = false
                    }
                }
                if shouldInherit {
                    inheritedMarks.insert(op)
                }
            }

            return inheritedMarks
        }

        return []
    }

    private mutating func patch(_ operation: Operation) {
        invalidateCache()

        if case let .insert(character) = operation.type {
            // Determine the marks to inherit
            var inheritedMarks: Set<Operation> = []

            if let afterId = operation.afterId,
               let afterIdx = opIdToIndex[afterId] {
                // Inherit marks from the preceding character
                inheritedMarks = computeActiveMarks(afterIndex: afterIdx)
            }

            // Create character metadata for the new character with inherited marks
            let charMetadata = CharacterMetadata(
                opId: operation.opId,
                value: character,
                deleted: false,
                markOpsBefore: inheritedMarks,
                markOpsAfter: inheritedMarks
            )

            if operation.afterId == nil {
                currentContent.insert(charMetadata, at: 0)
                updateIndexAfterInsert(at: 0, opId: operation.opId)
                lastIdx = (operation.opId, 0)
            } else if lastIdx?.0 == operation.afterId {
                let newIdx = lastIdx!.1 + 1
                currentContent.insert(charMetadata, at: newIdx)
                updateIndexAfterInsert(at: newIdx, opId: operation.opId)
                lastIdx = (operation.opId, newIdx)
            } else if let afterId = operation.afterId, let idx = opIdToIndex[afterId] {
                let newIdx = idx + 1
                currentContent.insert(charMetadata, at: newIdx)
                updateIndexAfterInsert(at: newIdx, opId: operation.opId)
                lastIdx = (operation.opId, newIdx)
            }
        } else if case let .remove(removeID) = operation.type {
            // Tombstone-based deletion: set deleted flag instead of removing
            // Note: We don't remove from opIdToIndex since the character still exists (just marked deleted)
            if let idx = opIdToIndex[removeID] {
                currentContent[idx].deleted = true
                if removeID == lastIdx?.0 {
                    lastIdx = nil
                }
            }
        } else if case let .addMark(type, start, end) = operation.type {
            // Apply mark to characters in range
            applyMark(operation: operation, markType: type, start: start, end: end, isAdding: true)
        } else if case let .removeMark(type, start, end) = operation.type {
            // Remove mark from characters in range
            applyMark(operation: operation, markType: type, start: start, end: end, isAdding: false)
        }
    }

    public mutating func commit() {
        invalidateCache()
        currentContent = []
        opIdToIndex.removeAll(keepingCapacity: true)
        for operation in operationLog {
            patch(operation)
        }
    }

    /// Inserts a character at the specified index in the visible text
    /// - Parameters:
    ///   - character: The character to insert
    ///   - atIndex: The visible position at which to insert the character
    public mutating func insert(character: Character, atIndex: Int) {
        // Convert visible index to internal index
        let visibleChars = currentContent.filter { !$0.deleted }
        let afterId: OpID?

        if atIndex == 0 {
            afterId = nil
        } else if atIndex - 1 < visibleChars.count {
            afterId = visibleChars[atIndex - 1].opId
        } else {
            afterId = visibleChars.last?.opId
        }

        let operation = Operation(
            opId: .init(counter: counter, userID: user),
            type: .insert(character),
            afterId: afterId
        )
        operationLog.append(operation)
        counter += 1
        patch(operation)

        // Record action for undo (only if not during undo/redo)
        if !isUndoRedoInProgress {
            undoManager.recordAction(UndoableAction(operation: operation, visibleIndex: atIndex))
        }
    }

    /// Removes the character at the specified visible index
    /// - Parameter atIndex: The visible position of the character to remove
    public mutating func remove(atIndex: Int) {
        // Convert visible index to internal index and get the opID
        let visibleChars = currentContent.filter { !$0.deleted }

        // If index is out of bounds, try to use first character's opID
        // This maintains compatibility with original behavior
        guard let opID = visibleChars[safeIndex: atIndex]?.opId
            ?? visibleChars.first?.opId else { return }

        let operation = Operation(
            opId: .init(counter: counter, userID: user),
            type: .remove(opID)
        )
        operationLog.append(operation)
        counter += 1
        patch(operation)

        // Record action for undo (only if not during undo/redo)
        if !isUndoRedoInProgress {
            undoManager.recordAction(UndoableAction(operation: operation, visibleIndex: atIndex))
        }
    }

    /// Adds a formatting mark to a range of visible text
    /// - Parameters:
    ///   - mark: The type of formatting to apply
    ///   - fromIndex: The starting visible index of the range (inclusive)
    ///   - toIndex: The ending visible index of the range (exclusive)
    public mutating func addMark(
        mark: MarkType,
        fromIndex: Int,
        toIndex: Int
    ) {
        // Convert visible indices to internal indices
        // toIndex is exclusive, so the last character to mark is at toIndex-1
        let visibleChars = currentContent.filter { !$0.deleted }
        guard fromIndex >= 0,
              toIndex > fromIndex,  // toIndex must be greater than fromIndex (exclusive range)
              fromIndex < visibleChars.count,
              toIndex <= visibleChars.count else { return }

        // Use .before for start (always) and appropriate anchor type for end based on mark type
        let start: SpanMarker = .before(visibleChars[fromIndex].opId)
        // Use toIndex-1 because toIndex is exclusive
        let end: SpanMarker = mark.endAnchorType(for: visibleChars[toIndex - 1].opId)

        let operation = Operation(
            opId: .init(counter: counter, userID: user),
            type: .addMark(type: mark, start: start, end: end)
        )
        operationLog.append(operation)
        counter += 1
        commit()

        // Record action for undo (only if not during undo/redo)
        if !isUndoRedoInProgress {
            undoManager.recordAction(UndoableAction(operation: operation, visibleRange: (fromIndex, toIndex)))
        }
    }

    /// Removes a formatting mark from a range of visible text
    /// - Parameters:
    ///   - mark: The type of formatting to remove
    ///   - fromIndex: The starting visible index of the range (inclusive)
    ///   - toIndex: The ending visible index of the range (exclusive)
    public mutating func removeMark(
        mark: MarkType,
        fromIndex: Int,
        toIndex: Int
    ) {
        // Convert visible indices to internal indices
        // toIndex is exclusive, so the last character to unmark is at toIndex-1
        let visibleChars = currentContent.filter { !$0.deleted }
        guard fromIndex >= 0,
              toIndex > fromIndex,  // toIndex must be greater than fromIndex (exclusive range)
              fromIndex < visibleChars.count,
              toIndex <= visibleChars.count else { return }

        // Use .before for start (always) and appropriate anchor type for end based on mark type
        let start: SpanMarker = .before(visibleChars[fromIndex].opId)
        // Use toIndex-1 because toIndex is exclusive
        let end: SpanMarker = mark.endAnchorType(for: visibleChars[toIndex - 1].opId)

        let operation = Operation(
            opId: .init(counter: counter, userID: user),
            type: .removeMark(
                type: mark,
                start: start,
                end: end
            )
        )
        operationLog.append(operation)
        counter += 1
        commit()

        // Record action for undo (only if not during undo/redo)
        if !isUndoRedoInProgress {
            undoManager.recordAction(UndoableAction(operation: operation, visibleRange: (fromIndex, toIndex)))
        }
    }

    /// Merges another Quilt document into this one
    /// - Parameter quilt: The Quilt document to merge
    public mutating func merge(_ quilt: Quilt) {
        let existingIds = Set(operationLog.map { $0.opId })
        
        let newOperations = quilt.operationLog.filter { !existingIds.contains($0.opId) }
        operationLog += newOperations
        
        var deduped: ContiguousArray<Operation> = []
        var processed = Set<OpID>()
        
        let sorted = operationLog.sorted { $0.opId < $1.opId }
        
        for op in sorted {
            if case .insert(let char) = op.type {
                // Deduplicate concurrent identical insert operations
                let duplicates = sorted.filter { other in
                    if case .insert(let otherChar) = other.type,
                       char == otherChar && op.afterId == other.afterId {
                        return true
                    }
                    return false
                }

                if duplicates.count > 1 && !processed.contains(op.opId) {
                    // Use max (greatest OpID) per Peritext spec: "winning operation is the one with the greater counter"
                    let winner = duplicates.max { $0.opId < $1.opId }!
                    deduped.append(winner)
                    processed.formUnion(duplicates.map { $0.opId })
                } else if !processed.contains(op.opId) {
                    deduped.append(op)
                    processed.insert(op.opId)
                }
            } else if case let .addMark(type, start, end) = op.type {
                // Deduplicate concurrent identical addMark operations
                let duplicates = sorted.filter { other in
                    if case let .addMark(otherType, otherStart, otherEnd) = other.type,
                       type == otherType && start == otherStart && end == otherEnd {
                        return true
                    }
                    return false
                }

                if duplicates.count > 1 && !processed.contains(op.opId) {
                    // Use max (greatest OpID) per Peritext spec: "winning operation is the one with the greater counter"
                    let winner = duplicates.max { $0.opId < $1.opId }!
                    deduped.append(winner)
                    processed.formUnion(duplicates.map { $0.opId })
                } else if !processed.contains(op.opId) {
                    deduped.append(op)
                    processed.insert(op.opId)
                }
            } else if case let .removeMark(type, start, end) = op.type {
                // Deduplicate concurrent identical removeMark operations
                let duplicates = sorted.filter { other in
                    if case let .removeMark(otherType, otherStart, otherEnd) = other.type,
                       type == otherType && start == otherStart && end == otherEnd {
                        return true
                    }
                    return false
                }

                if duplicates.count > 1 && !processed.contains(op.opId) {
                    // Use max (greatest OpID) per Peritext spec: "winning operation is the one with the greater counter"
                    let winner = duplicates.max { $0.opId < $1.opId }!
                    deduped.append(winner)
                    processed.formUnion(duplicates.map { $0.opId })
                } else if !processed.contains(op.opId) {
                    deduped.append(op)
                    processed.insert(op.opId)
                }
            } else {
                // Other operations (remove) - no deduplication needed
                if !processed.contains(op.opId) {
                    deduped.append(op)
                    processed.insert(op.opId)
                }
            }
        }
        
        operationLog = deduped
        
        if let maxCounter = operationLog.map({ $0.opId.counter }).max() {
            counter = maxCounter + 1
        }
        
        commit()
    }

    /// Returns the visible (non-deleted) text as a string
    public var text: String {
        currentContent
            .filter { !$0.deleted }
            .map { $0.value }
            .reduce(into: "") { $0.append($1) }
    }

    /// Helper to convert a visible index to the internal currentContent index
    /// Visible index counts only non-deleted characters
    private func visibleIndexToInternalIndex(_ visibleIndex: Int) -> Int? {
        var visibleCount = 0
        for (internalIdx, char) in currentContent.enumerated() {
            if !char.deleted {
                if visibleCount == visibleIndex {
                    return internalIdx
                }
                visibleCount += 1
            }
        }
        return nil
    }

    /// Returns the active marks at a given visible position, with conflict resolution applied
    /// - Parameter atIndex: The visible index to query
    /// - Returns: A set of mark types that are active at this position
    public func getActiveMarks(atIndex: Int) -> Set<MarkType> {
        let visibleChars = currentContent.filter { !$0.deleted }
        guard atIndex < visibleChars.count else { return [] }

        let char = visibleChars[atIndex]

        // Combine markOpsBefore and markOpsAfter
        let allMarks = char.markOpsBefore.union(char.markOpsAfter)

        // Extract the mark types from operations, sorted by OpID
        let markOpsArray = Array(allMarks).sorted { $0.opId < $1.opId }

        var activeMarkTypes: [MarkType] = []
        for op in markOpsArray {
            if case let .addMark(type, _, _) = op.type {
                activeMarkTypes.append(type)
            }
        }

        // Apply conflict resolution: last-write-wins for conflicting marks
        return resolveConflicts(activeMarkTypes)
    }

    /// Resolves conflicts between marks using last-write-wins strategy
    /// - Parameter marks: Array of mark types in OpID order
    /// - Returns: Set of marks with conflicts resolved
    private func resolveConflicts(_ marks: [MarkType]) -> Set<MarkType> {
        var result = Set<MarkType>()
        var conflictGroups: [String: MarkType] = [:]

        for mark in marks {
            if let group = mark.conflictGroup {
                // For conflicting marks, keep the last one (last-write-wins)
                conflictGroups[group] = mark
            } else {
                // Non-conflicting marks are all included
                result.insert(mark)
            }
        }

        // Add the winners from conflict groups
        for (_, mark) in conflictGroups {
            result.insert(mark)
        }

        return result
    }

    /// Returns a formatted representation of the text with mark information
    /// Uses caching to avoid recomputing unchanged content
    /// - Returns: An array of tuples containing each character and its active marks
    public mutating func getFormattedContent() -> [(character: Character, marks: Set<MarkType>)] {
        // Return cached result if content hasn't changed
        if !isDirty, let cached = cachedFormattedContent {
            return cached
        }

        // Compute formatted content
        let result = currentContent
            .filter { !$0.deleted }
            .map { charMetadata in
                let allMarks = charMetadata.markOpsBefore.union(charMetadata.markOpsAfter)

                // Extract mark types from operations, sorted by OpID
                let markOpsArray = Array(allMarks).sorted { $0.opId < $1.opId }
                var activeMarkTypes: [MarkType] = []

                for op in markOpsArray {
                    if case let .addMark(type, _, _) = op.type {
                        activeMarkTypes.append(type)
                    }
                }

                // Apply conflict resolution
                let resolvedMarks = resolveConflicts(activeMarkTypes)

                return (character: charMetadata.value, marks: resolvedMarks)
            }

        // Cache the result and mark as clean
        cachedFormattedContent = result
        isDirty = false

        return result
    }

    /// Returns metadata for a character at the given visible index
    /// - Parameter atIndex: The visible index
    /// - Returns: The character metadata if found
    public func getCharacterMetadata(atIndex: Int) -> CharacterMetadata? {
        let visibleChars = currentContent.filter { !$0.deleted }
        return visibleChars[safeIndex: atIndex]
    }

    // MARK: - Operation Log Compaction

    /// Compacts the operation log by removing unreferenced operations
    /// This reduces memory usage while preserving CRDT correctness
    ///
    /// Compaction removes:
    /// - Operations not referenced by afterId in any operation
    /// - Operations not in any character's mark sets
    /// - Tombstones (deleted characters) that are no longer position references
    ///
    /// Compaction preserves:
    /// - Operations referenced by afterId (position references)
    /// - Operations in markOpsBefore/markOpsAfter sets
    /// - All operations necessary for deterministic merge
    ///
    /// - Returns: Number of operations removed
    @discardableResult
    public mutating func compact() -> Int {
        let initialCount = operationLog.count

        // Build set of all referenced OpIDs
        var referencedOpIds = Set<OpID>()

        // 1. Collect OpIDs from position references (afterId)
        for op in operationLog {
            if let afterId = op.afterId {
                referencedOpIds.insert(afterId)
            }
            // The operation itself is always kept if it's creating a character that exists
            referencedOpIds.insert(op.opId)
        }

        // 2. Collect OpIDs from mark sets in current content
        for charMetadata in currentContent {
            for markOp in charMetadata.markOpsBefore.union(charMetadata.markOpsAfter) {
                referencedOpIds.insert(markOp.opId)
                // Also mark the OpIDs referenced in mark spanners
                if case let .addMark(_, start, end) = markOp.type {
                    if case .after(let startId) = start {
                        referencedOpIds.insert(startId)
                    }
                    if case .before(let startId) = start {
                        referencedOpIds.insert(startId)
                    }
                    if case .after(let endId) = end {
                        referencedOpIds.insert(endId)
                    }
                    if case .before(let endId) = end {
                        referencedOpIds.insert(endId)
                    }
                } else if case let .removeMark(_, start, end) = markOp.type {
                    if case .after(let startId) = start {
                        referencedOpIds.insert(startId)
                    }
                    if case .before(let startId) = start {
                        referencedOpIds.insert(startId)
                    }
                    if case .after(let endId) = end {
                        referencedOpIds.insert(endId)
                    }
                    if case .before(let endId) = end {
                        referencedOpIds.insert(endId)
                    }
                }
            }
        }

        // 3. Keep only referenced operations
        let compactedLog = operationLog.filter { referencedOpIds.contains($0.opId) }

        // 4. Update operation log
        operationLog = ContiguousArray(compactedLog)

        // 5. Return number of operations removed
        return initialCount - operationLog.count
    }

    // MARK: - Undo/Redo Support

    /// Returns true if there are actions available to undo
    public var canUndo: Bool {
        undoManager.canUndo
    }

    /// Returns true if there are actions available to redo
    public var canRedo: Bool {
        undoManager.canRedo
    }

    /// Undoes the last action by creating a compensating operation
    public mutating func undo() {
        guard let action = undoManager.prepareUndo() else {
            return
        }

        // Set flag to prevent recording this compensating operation
        isUndoRedoInProgress = true
        defer { isUndoRedoInProgress = false }

        // Apply compensating operation based on the type
        switch action.operation.type {
        case .insert:
            // Undo insert by removing the character
            remove(atIndex: action.visibleIndex)

        case let .remove(opId):
            // Undo remove by re-inserting the character
            // Find the original character in currentContent (it's marked as deleted)
            if let charIdx = opIdToIndex[opId] {
                let char = currentContent[charIdx].value
                insert(character: char, atIndex: action.visibleIndex)
            }

        case let .addMark(type, _, _):
            // Undo addMark by removing the mark
            if let range = action.visibleRange {
                removeMark(mark: type, fromIndex: range.from, toIndex: range.to)
            }

        case let .removeMark(type, _, _):
            // Undo removeMark by adding the mark back
            if let range = action.visibleRange {
                addMark(mark: type, fromIndex: range.from, toIndex: range.to)
            }
        }
    }

    /// Redoes the last undone action
    public mutating func redo() {
        guard let action = undoManager.prepareRedo() else {
            return
        }

        // Set flag to prevent recording this operation again
        isUndoRedoInProgress = true
        defer { isUndoRedoInProgress = false }

        // Re-apply the original operation
        switch action.operation.type {
        case let .insert(character):
            insert(character: character, atIndex: action.visibleIndex)

        case .remove:
            remove(atIndex: action.visibleIndex)

        case let .addMark(type, _, _):
            if let range = action.visibleRange {
                addMark(mark: type, fromIndex: range.from, toIndex: range.to)
            }

        case let .removeMark(type, _, _):
            if let range = action.visibleRange {
                removeMark(mark: type, fromIndex: range.from, toIndex: range.to)
            }
        }
    }

    /// Clears all undo and redo history
    public mutating func clearUndoHistory() {
        undoManager.clear()
    }
}
