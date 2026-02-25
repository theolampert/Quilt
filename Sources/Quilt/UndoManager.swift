import Foundation

/// Represents an undoable action in the Quilt document
public struct UndoableAction: Sendable {
    let operation: Operation
    let visibleIndex: Int  // The visible index at the time of the operation
    let visibleRange: (from: Int, to: Int)?  // For mark operations

    init(operation: Operation, visibleIndex: Int) {
        self.operation = operation
        self.visibleIndex = visibleIndex
        self.visibleRange = nil
    }

    init(operation: Operation, visibleRange: (from: Int, to: Int)) {
        self.operation = operation
        self.visibleIndex = 0
        self.visibleRange = visibleRange
    }
}

/// Manages undo and redo functionality for Quilt documents
/// Uses compensating operations to maintain CRDT correctness
public struct UndoManager: Sendable {
    private var undoStack: [UndoableAction] = []
    private var redoStack: [UndoableAction] = []

    public init() {}

    /// Records an action that can be undone
    mutating func recordAction(_ action: UndoableAction) {
        undoStack.append(action)
        // Clear redo stack when a new action is performed
        redoStack.removeAll()
    }

    /// Returns true if there are actions available to undo
    public var canUndo: Bool {
        !undoStack.isEmpty
    }

    /// Returns true if there are actions available to redo
    public var canRedo: Bool {
        !redoStack.isEmpty
    }

    /// Prepares to undo the last action and returns the action to apply
    /// Returns nil if there's nothing to undo
    mutating func prepareUndo() -> UndoableAction? {
        guard let action = undoStack.popLast() else {
            return nil
        }
        redoStack.append(action)
        return action
    }

    /// Prepares to redo the last undone action and returns the action to apply
    /// Returns nil if there's nothing to redo
    mutating func prepareRedo() -> UndoableAction? {
        guard let action = redoStack.popLast() else {
            return nil
        }
        undoStack.append(action)
        return action
    }

    /// Clears all undo and redo history
    public mutating func clear() {
        undoStack.removeAll()
        redoStack.removeAll()
    }
}
