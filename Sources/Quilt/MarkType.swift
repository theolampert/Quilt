/// Types of text formatting that can be applied
public enum MarkType: Codable, Equatable, Sendable, Hashable {
    case bold
    case italic
    case underline
    case color(String)  // Exclusive mark type - only one color can be active

    /// Returns whether this mark type should expand when text is inserted at its boundaries
    /// - Returns: true for expanding marks (bold, italic, underline), false for non-expanding marks (would be links, etc.)
    var isExpanding: Bool {
        switch self {
        case .bold, .italic, .underline, .color:
            return true
        }
    }

    /// Returns the appropriate anchor type for the end of this mark
    /// - Returns: .before for expanding marks, .after for non-expanding marks
    func endAnchorType(for opId: OpID) -> SpanMarker {
        return isExpanding ? .before(opId) : .after(opId)
    }

    /// Returns the conflict group for this mark type
    /// Marks in the same conflict group are mutually exclusive (only the last one wins)
    var conflictGroup: String? {
        switch self {
        case .color:
            return "color"
        case .bold, .italic, .underline:
            return nil  // Non-conflicting marks
        }
    }

    /// Returns whether this mark type conflicts with another
    func conflicts(with other: MarkType) -> Bool {
        guard let group = self.conflictGroup,
              let otherGroup = other.conflictGroup else {
            return false
        }
        return group == otherGroup
    }
}
