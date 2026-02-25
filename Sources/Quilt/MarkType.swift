/// Types of text formatting that can be applied
public enum MarkType: Codable, Equatable, Sendable, Hashable {
    case bold
    case italic
    case underline
    case color(String)  // Exclusive mark type - only one color can be active
    case link(String)  // Non-expanding mark with URL metadata
    case fontFamily(String)  // Exclusive mark type for font family
    case fontSize(Double)  // Exclusive mark type for font size
    case highlight(String)  // Exclusive mark type for background/highlight color

    /// Returns whether this mark type should expand when text is inserted at its boundaries
    /// - Returns: true for expanding marks (bold, italic, underline), false for non-expanding marks (links)
    var isExpanding: Bool {
        switch self {
        case .bold, .italic, .underline, .color, .fontFamily, .fontSize, .highlight:
            return true
        case .link:
            return false  // Links should not expand to include newly inserted text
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
        case .fontFamily:
            return "fontFamily"
        case .fontSize:
            return "fontSize"
        case .highlight:
            return "highlight"
        case .bold, .italic, .underline, .link:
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
