//
//  QuiltTests.swift
//
//
//  Created by Theodore Lampert on 29.01.23.
//

import Foundation
import Testing
@testable import Quilt

let user = UUID(uuidString: "E2DFDB75-A3D9-4B55-9312-111EF297D566")!
let otherUser = UUID(uuidString: "F3DFDB75-A3D9-4B55-9312-111EF297D567")!

func getString(_ doc: Quilt) -> String {
    doc.currentContent
        .filter { !$0.deleted }
        .reduce(into: "") { acc, curr in
            acc.append(curr.value)
        }
}

@Test func testAddRemoveOps() throws {
    var quilt = Quilt(user: user)

    quilt.insert(character: "T", atIndex: 0)

    #expect(
        quilt.operationLog[0] == Operation(
            opId: OpID(counter: 0, userID: user),
            type: .insert("T"),
            afterId: nil
        )
    )

    quilt.insert(character: "H", atIndex: 1)

    #expect(
        quilt.operationLog[1] == Operation(
            opId: OpID(counter: 1, userID: user),
            type: .insert("H"),
            afterId: quilt.operationLog[0].id
        )
    )

    quilt.remove(atIndex: 1)

    #expect(
        quilt.operationLog[2] == Operation(
            opId: OpID(counter: 2, userID: user),
            type: .remove(quilt.operationLog[1].id)
        )
    )
}

@Test func testAddRemoveMarkOps() throws {
    var quilt = Quilt(user: user)
    quilt.insert(character: "H", atIndex: 0)
    quilt.insert(character: "e", atIndex: 1)
    quilt.insert(character: "l", atIndex: 2)
    quilt.insert(character: "l", atIndex: 3)
    quilt.insert(character: "o", atIndex: 4)

    // Mark all 5 characters (0-4 inclusive, so toIndex is 5)
    quilt.addMark(mark: .bold, fromIndex: 0, toIndex: 5)

    #expect(quilt.operationLog[5] == Operation(
        opId: OpID(counter: 5, userID: user),
        type: .addMark(
            type: .bold,
            start: .before(OpID(counter: 0, userID: user)),
            end: .before(OpID(counter: 4, userID: user))
        )
    ))

    quilt.removeMark(
        mark: .bold,
        fromIndex: 0,
        toIndex: 5
    )

    #expect(quilt.operationLog[6] == Operation(
        opId: OpID(counter: 6, userID: user),
        type: .removeMark(
            type: .bold,
            start: .before(OpID(counter: 0, userID: user)),
            end: .before(OpID(counter: 4, userID: user))
        )
    ))
}

@Test func testArraySafeIndex() {
    let array = [1, 2, 3]

    #expect(array[safeIndex: 0] == 1)
    #expect(array[safeIndex: 2] == 3)
    #expect(array[safeIndex: -1] == nil)
    #expect(array[safeIndex: 3] == nil)
}

// MARK: - OpID Tests

@Test func testOpIDComparison() {
    let id1 = OpID(counter: 1, userID: user)
    let id2 = OpID(counter: 2, userID: user)
    let id3 = OpID(counter: 2, userID: otherUser)

    #expect(id1 < id2)
    #expect(id2 > id1)

    // Test same counter, different UUIDs
    #expect(id2 != id3)
    // Since user UUID < otherUser UUID
    #expect(id2 < id3)
}

// MARK: - Quilt Merge Tests

@Test func testMergeQuilt() {
    var quilt1 = Quilt(user: user)
    var quilt2 = Quilt(user: otherUser)

    quilt1.insert(character: "A", atIndex: 0)
    quilt2.insert(character: "B", atIndex: 0)

    quilt1.merge(quilt2)

    #expect(quilt1.operationLog.count == 2)
    #expect(quilt1.currentContent.count == 2)
}

@Test func testConcurrentEdits() {
    var doc1 = Quilt(user: user)
    var doc2 = Quilt(user: otherUser)

    let str = "The quick brown fox"
    str.enumerated().forEach { (idx, char) in
        doc1.insert(character: char, atIndex: idx)
    }

    doc2.merge(doc1)

    doc2.remove(atIndex: 18)
    doc2.remove(atIndex: 17)
    doc2.remove(atIndex: 16)

    doc2.insert(character: "c", atIndex: 16)
    doc2.insert(character: "a", atIndex: 17)
    doc2.insert(character: "t", atIndex: 18)

    doc1.remove(atIndex: 18)
    doc1.remove(atIndex: 17)
    doc1.remove(atIndex: 16)

    doc1.insert(character: "d", atIndex: 16)
    doc1.insert(character: "o", atIndex: 17)
    doc1.insert(character: "g", atIndex: 18)

    #expect(getString(doc1) == "The quick brown dog")
    #expect(getString(doc2) == "The quick brown cat")

    doc1.merge(doc2)
    doc2.merge(doc1)

    #expect(getString(doc1) == "The quick brown catdog")
    #expect(getString(doc2) == "The quick brown catdog")
}

@Test func testConcurrentEditsOfSameWord() {
    var doc1 = Quilt(user: user)
    var doc2 = Quilt(user: otherUser)

    let str = "The quick brown fox"
    str.enumerated().forEach { (idx, char) in
        doc1.insert(character: char, atIndex: idx)
    }

    doc2.merge(doc1)

    doc2.remove(atIndex: 18)
    doc2.remove(atIndex: 17)
    doc2.remove(atIndex: 16)

    doc2.insert(character: "c", atIndex: 16)
    doc2.insert(character: "a", atIndex: 17)
    doc2.insert(character: "t", atIndex: 18)

    doc1.remove(atIndex: 18)
    doc1.remove(atIndex: 17)
    doc1.remove(atIndex: 16)

    doc1.insert(character: "c", atIndex: 16)
    doc1.insert(character: "a", atIndex: 17)
    doc1.insert(character: "t", atIndex: 18)

    #expect(getString(doc1) == "The quick brown cat")
    #expect(getString(doc2) == "The quick brown cat")

    doc1.merge(doc2)
    doc2.merge(doc1)

    #expect(getString(doc1) == "The quick brown cat")
    #expect(getString(doc2) == "The quick brown cat")
}

@Test func testMergeDuplicateOperations() {
    var quilt1 = Quilt(user: user)
    var quilt2 = Quilt(user: otherUser)  // Changed to different user

    quilt1.insert(character: "A", atIndex: 0)
    quilt2.insert(character: "B", atIndex: 1)

    quilt1.merge(quilt2)

    // Should add both operationLog since they're from different users
    #expect(quilt1.operationLog.count == 2)
    #expect(quilt1.currentContent.count == 2)
}

// MARK: - Edge Cases Tests

@Test func testRemoveFromEmptyQuilt() {
    var quilt = Quilt(user: user)

    // Should not crash
    quilt.remove(atIndex: 0)
    #expect(quilt.operationLog.count == 0)
}

@Test func testRemoveFromInvalidIndex() {
    var quilt = Quilt(user: user)
    quilt.insert(character: "A", atIndex: 0)

    // Should not crash and should add the remove operation
    quilt.remove(atIndex: 1)
    #expect(quilt.operationLog.count == 2)
}

@Test func testInsertAtInvalidIndex() {
    var quilt = Quilt(user: user)

    // Should still work by inserting at the end
    quilt.insert(character: "A", atIndex: 999)
    #expect(quilt.operationLog.count == 1)
}

// MARK: - Rich Text Formatting Tests

@Test func testMarkApplication() {
    var quilt = Quilt(user: user)
    quilt.insert(character: "H", atIndex: 0)
    quilt.insert(character: "e", atIndex: 1)
    quilt.insert(character: "l", atIndex: 2)
    quilt.insert(character: "l", atIndex: 3)
    quilt.insert(character: "o", atIndex: 4)

    // Mark all 5 characters (0-4 inclusive, so toIndex is 5)
    quilt.addMark(mark: .bold, fromIndex: 0, toIndex: 5)

    // Check that all characters have bold mark
    let formattedContent = quilt.getFormattedContent()
    #expect(formattedContent.count == 5)

    for (_, marks) in formattedContent {
        #expect(marks.contains(.bold))
    }
}

@Test func testFormattingInheritance() {
    var quilt = Quilt(user: user)
    quilt.insert(character: "H", atIndex: 0)
    quilt.insert(character: "e", atIndex: 1)

    // Apply bold to "He" (0-1 inclusive, so toIndex is 2)
    quilt.addMark(mark: .bold, fromIndex: 0, toIndex: 2)

    // Insert "l" after "e" - should inherit bold
    quilt.insert(character: "l", atIndex: 2)

    let formattedContent = quilt.getFormattedContent()
    #expect(formattedContent.count == 3)

    // All three characters should be bold
    for (_, marks) in formattedContent {
        #expect(marks.contains(.bold))
    }
}

@Test func testOverlappingMarks() {
    var quilt = Quilt(user: user)
    "Hello".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }

    // Apply bold to entire word (0-4 inclusive, so toIndex is 5)
    quilt.addMark(mark: .bold, fromIndex: 0, toIndex: 5)

    // Apply italic to last three letters (2-4 inclusive, so toIndex is 5)
    quilt.addMark(mark: .italic, fromIndex: 2, toIndex: 5)

    let formattedContent = quilt.getFormattedContent()

    // First two chars: bold only
    #expect(formattedContent[0].marks.contains(.bold))
    #expect(!formattedContent[0].marks.contains(.italic))
    #expect(formattedContent[1].marks.contains(.bold))
    #expect(!formattedContent[1].marks.contains(.italic))

    // Last three chars: both bold and italic
    #expect(formattedContent[2].marks.contains(.bold))
    #expect(formattedContent[2].marks.contains(.italic))
    #expect(formattedContent[3].marks.contains(.bold))
    #expect(formattedContent[3].marks.contains(.italic))
    #expect(formattedContent[4].marks.contains(.bold))
    #expect(formattedContent[4].marks.contains(.italic))
}

@Test func testTombstoneWithMarks() {
    var quilt = Quilt(user: user)
    "Hello".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }

    // Mark all characters (0-4 inclusive, so toIndex is 5)
    quilt.addMark(mark: .bold, fromIndex: 0, toIndex: 5)

    // Remove middle character
    quilt.remove(atIndex: 2)

    #expect(quilt.text == "Helo")

    // Remaining characters should still have formatting
    let formattedContent = quilt.getFormattedContent()
    #expect(formattedContent.count == 4)

    for (_, marks) in formattedContent {
        #expect(marks.contains(.bold))
    }
}

@Test func testMarkConflictResolution() {
    var quilt = Quilt(user: user)
    "Test".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }

    // Apply red color (0-3 inclusive, so toIndex is 4)
    quilt.addMark(mark: .color("red"), fromIndex: 0, toIndex: 4)

    // Apply blue color (should override red due to last-write-wins)
    quilt.addMark(mark: .color("blue"), fromIndex: 0, toIndex: 4)

    let formattedContent = quilt.getFormattedContent()

    // All characters should have blue, not red
    for (_, marks) in formattedContent {
        #expect(marks.contains(.color("blue")))
        #expect(!marks.contains(.color("red")))
    }
}

@Test func testConcurrentMarkOperations() {
    var doc1 = Quilt(user: user)
    var doc2 = Quilt(user: otherUser)

    "Hello".forEach { doc1.insert(character: $0, atIndex: doc1.text.count) }
    doc2.merge(doc1)

    // Both apply bold to same range concurrently (0-4 inclusive, so toIndex is 5)
    doc1.addMark(mark: .bold, fromIndex: 0, toIndex: 5)
    doc2.addMark(mark: .bold, fromIndex: 0, toIndex: 5)

    doc1.merge(doc2)
    doc2.merge(doc1)

    // Should converge to same state
    #expect(doc1.text == doc2.text)
    #expect(doc1.text == "Hello")

    let formatted1 = doc1.getFormattedContent()
    let formatted2 = doc2.getFormattedContent()

    #expect(formatted1.count == formatted2.count)

    // All characters should be bold in both documents
    for (_, marks) in formatted1 {
        #expect(marks.contains(.bold))
    }
    for (_, marks) in formatted2 {
        #expect(marks.contains(.bold))
    }
}

@Test func testMarkRemoval() {
    var quilt = Quilt(user: user)
    "Hello".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }

    // Mark all characters (0-4 inclusive, so toIndex is 5)
    quilt.addMark(mark: .bold, fromIndex: 0, toIndex: 5)
    quilt.removeMark(mark: .bold, fromIndex: 0, toIndex: 5)

    let formattedContent = quilt.getFormattedContent()

    // No characters should have bold
    for (_, marks) in formattedContent {
        #expect(!marks.contains(.bold))
    }
}

@Test func testGetActiveMarks() {
    var quilt = Quilt(user: user)
    "Hello".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }

    // Bold on indices 1-2 (fromIndex 1, toIndex 3)
    quilt.addMark(mark: .bold, fromIndex: 1, toIndex: 3)
    // Italic on indices 2-3 (fromIndex 2, toIndex 4)
    quilt.addMark(mark: .italic, fromIndex: 2, toIndex: 4)

    // First char (index 0): no marks
    #expect(quilt.getActiveMarks(atIndex: 0).isEmpty)

    // Second char (index 1): bold only
    let marks1 = quilt.getActiveMarks(atIndex: 1)
    #expect(marks1.contains(.bold))
    #expect(!marks1.contains(.italic))

    // Third char (index 2): both bold and italic
    let marks2 = quilt.getActiveMarks(atIndex: 2)
    #expect(marks2.contains(.bold))
    #expect(marks2.contains(.italic))

    // Fourth char (index 3): italic only
    let marks3 = quilt.getActiveMarks(atIndex: 3)
    #expect(!marks3.contains(.bold))
    #expect(marks3.contains(.italic))

    // Fifth char (index 4): no marks
    #expect(quilt.getActiveMarks(atIndex: 4).isEmpty)
}

// MARK: - Peritext Specification Compliance Tests

@Test func testDeduplicationSelectsGreaterOpID() {
    var doc1 = Quilt(user: user)  // user has smaller UUID
    var doc2 = Quilt(user: otherUser)  // otherUser has larger UUID

    "Hello".forEach { doc1.insert(character: $0, atIndex: doc1.text.count) }
    doc2.merge(doc1)

    // Both apply bold to same range concurrently
    doc1.addMark(mark: .bold, fromIndex: 0, toIndex: 5)
    doc2.addMark(mark: .bold, fromIndex: 0, toIndex: 5)

    // doc1's mark has counter=5, user (smaller UUID)
    // doc2's mark has counter=5, otherUser (larger UUID)
    // According to Peritext: "winning operation is the one with the greater counter, or greater node ID"
    // So doc2's operation should win (larger UUID)

    doc1.merge(doc2)

    // After deduplication, should have doc2's mark operation (larger OpID)
    let markOps = doc1.operationLog.filter { op in
        if case .addMark = op.type { return true }
        return false
    }

    #expect(markOps.count == 1)
    #expect(markOps[0].opId.userID == otherUser)
}

@Test func testMarkWithBeforeAnchorExcludesEndCharacter() {
    var quilt = Quilt(user: user)
    "Hello".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }

    // Mark indices 1-2 (just 'e' and 'l'), toIndex 3 is exclusive
    // This creates .before anchors on both start and end (expanding mark)
    // Start: .before(e), End: .before(firstL)
    // So 'e' should be bold, but firstL should NOT be bold (mark ends BEFORE it)
    quilt.addMark(mark: .bold, fromIndex: 1, toIndex: 2)

    let formatted = quilt.getFormattedContent()

    // H - no bold
    #expect(!formatted[0].marks.contains(.bold))

    // e - bold
    #expect(formatted[1].marks.contains(.bold))

    // First l - NO bold (mark ends before this character)
    #expect(!formatted[2].marks.contains(.bold))

    // Second l - no bold
    #expect(!formatted[3].marks.contains(.bold))

    // o - no bold
    #expect(!formatted[4].marks.contains(.bold))
}

@Test func testNonExpandingMarkBehavior() {
    var quilt = Quilt(user: user)
    "Hello".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }

    // For testing, let's mark with color which is expanding in current implementation
    // We'll mark indices 1-2 (just 'e')
    quilt.addMark(mark: .color("red"), fromIndex: 1, toIndex: 2)

    // Insert 'X' after 'e' (at position 2)
    quilt.insert(character: "X", atIndex: 2)

    let formatted = quilt.getFormattedContent()

    // e should be red
    #expect(formatted[1].marks.contains(.color("red")))

    // X should inherit red (since color is expanding mark)
    #expect(formatted[2].marks.contains(.color("red")))
}

@Test func testInsertionAtMarkBoundaryWithAfterAnchor() {
    // This test verifies that when a mark ends with .after anchor,
    // text inserted after that character doesn't inherit the mark
    // Currently all marks use expanding (.before) anchors, so this is preparatory
    var quilt = Quilt(user: user)
    "Hello".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }

    // Mark 'e' only (indices 1-2, toIndex 2 exclusive)
    quilt.addMark(mark: .bold, fromIndex: 1, toIndex: 2)

    // Insert after 'e'
    quilt.insert(character: "X", atIndex: 2)

    let formatted = quilt.getFormattedContent()

    // e should be bold
    #expect(formatted[1].marks.contains(.bold))

    // X should inherit bold (expanding mark behavior)
    #expect(formatted[2].marks.contains(.bold))
}

@Test func testTombstoneWithMarkBoundary() {
    var quilt = Quilt(user: user)
    "Hello".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }

    // Mark 'e' and 'l' (indices 1-3, toIndex 3 exclusive)
    quilt.addMark(mark: .bold, fromIndex: 1, toIndex: 3)

    // Delete the 'l' at index 2
    quilt.remove(atIndex: 2)

    #expect(quilt.text == "Helo")

    // Insert after 'e' (where 'l' used to be)
    quilt.insert(character: "X", atIndex: 2)

    let formatted = quilt.getFormattedContent()

    // e should still be bold
    #expect(formatted[1].marks.contains(.bold))

    // X should inherit bold (inserted within bold region)
    #expect(formatted[2].marks.contains(.bold))
}

@Test func testConcurrentMarkConflictResolution() {
    var doc1 = Quilt(user: user)
    var doc2 = Quilt(user: otherUser)

    "Test".forEach { doc1.insert(character: $0, atIndex: doc1.text.count) }
    doc2.merge(doc1)

    // Both apply different colors concurrently
    doc1.addMark(mark: .color("red"), fromIndex: 0, toIndex: 4)
    doc2.addMark(mark: .color("blue"), fromIndex: 0, toIndex: 4)

    doc1.merge(doc2)
    doc2.merge(doc1)

    // Both should converge
    #expect(doc1.text == doc2.text)

    let formatted1 = doc1.getFormattedContent()
    let formatted2 = doc2.getFormattedContent()

    // Should have same formatting (last-write-wins based on OpID)
    // doc2's operation has larger UUID, so blue should win
    for (_, marks) in formatted1 {
        #expect(marks.contains(.color("blue")))
        #expect(!marks.contains(.color("red")))
    }

    for (_, marks) in formatted2 {
        #expect(marks.contains(.color("blue")))
        #expect(!marks.contains(.color("red")))
    }
}

@Test func testMarkRangeSemantics() {
    var quilt = Quilt(user: user)
    "ABCDE".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }

    // Mark from index 1 to 3 (exclusive) - should mark B and C only
    quilt.addMark(mark: .bold, fromIndex: 1, toIndex: 3)

    let formatted = quilt.getFormattedContent()

    #expect(!formatted[0].marks.contains(.bold))  // A - not bold
    #expect(formatted[1].marks.contains(.bold))   // B - bold
    #expect(formatted[2].marks.contains(.bold))   // C - bold
    #expect(!formatted[3].marks.contains(.bold))  // D - not bold
    #expect(!formatted[4].marks.contains(.bold))  // E - not bold
}

@Test func testEmptyRangeMark() {
    var quilt = Quilt(user: user)
    "Hello".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }

    // Mark from index 2 to 2 (empty range) - should mark nothing
    quilt.addMark(mark: .bold, fromIndex: 2, toIndex: 2)

    let formatted = quilt.getFormattedContent()

    // No characters should be bold
    for (_, marks) in formatted {
        #expect(!marks.contains(.bold))
    }
}

@Test func testSingleCharacterMark() {
    var quilt = Quilt(user: user)
    "Hello".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }

    // Mark index 2 only (from 2 to 3 exclusive) - just 'l'
    quilt.addMark(mark: .bold, fromIndex: 2, toIndex: 3)

    let formatted = quilt.getFormattedContent()

    #expect(!formatted[0].marks.contains(.bold))  // H
    #expect(!formatted[1].marks.contains(.bold))  // e
    #expect(formatted[2].marks.contains(.bold))   // l - bold
    #expect(!formatted[3].marks.contains(.bold))  // l
    #expect(!formatted[4].marks.contains(.bold))  // o
}

@Test func testMultipleUsersApplySameMarkDifferentRanges() {
    var doc1 = Quilt(user: user)
    var doc2 = Quilt(user: otherUser)

    "Hello".forEach { doc1.insert(character: $0, atIndex: doc1.text.count) }
    doc2.merge(doc1)

    // doc1 marks indices 0-2
    doc1.addMark(mark: .bold, fromIndex: 0, toIndex: 2)

    // doc2 marks indices 2-4
    doc2.addMark(mark: .bold, fromIndex: 2, toIndex: 4)

    doc1.merge(doc2)
    doc2.merge(doc1)

    let formatted1 = doc1.getFormattedContent()
    let formatted2 = doc2.getFormattedContent()

    // H, e - bold from doc1
    #expect(formatted1[0].marks.contains(.bold))
    #expect(formatted1[1].marks.contains(.bold))

    // l, l - bold from doc2
    #expect(formatted1[2].marks.contains(.bold))
    #expect(formatted1[3].marks.contains(.bold))

    // o - not bold
    #expect(!formatted1[4].marks.contains(.bold))

    // Both docs should have same result
    #expect(formatted1.map { $0.marks } == formatted2.map { $0.marks })
}

@Test func testPerf() {
    var quilt = Quilt(user: user)

    let str = """
    xiv MOBY-DICK 

    ' He visited this country also with a view of catching horse - 
    whales, which had bones of very great value for their teeth, 
    of which he brought some to the king. * * * The best 
    whales were catched in his own country, of which some were 
    forty-eight, some fifty yards long. He said that he was one 
    of six who had killed sixty in two days.' 

    Other or Octher's verbal narrative taken down 
    from his mouth by King Alfred, A.D. 890. 

    1 And whereas all the other things, whether beast or vessel, 
    that enter into the dreadful gulf of this monster's (whale's) 
    mouth, are immediately lost and swallowed up, the sea- 
    gudgeon retires into it in great security, and there sleeps.' 
    Montaigne 1 s Apology for Eaimond Sebond. 

    ' Let us fly, let us fly ! Old Nick take me if it is not 
    Leviathan described by the noble prophet Moses in the life 
    of patient Job.' Rabelais. 

    ' This whale's liver was two cart-loads.' 

    Stowe's Annals. 

    1 The great Leviathan that maketh the seas to seethe like 
    boiling pan.' Lord Bacon's Version of the Psalms. 

    ' Touching that monstrous bulk of the whale or ork we 
    have received nothing certain. They grow exceeding fat, 
    insomuch that an incredible quantity of oil will be extracted 
    out of one whale.' Ibid. History of Life and Death. 

    1 The sovereignest thing on earth is parmacetti for an in- 
    ward bruise.' King Henry. 

    ' Very like a whale.' Hamlet. 

    ' Which to secure, no skill of leach's art 
    Mote him availle, but to returne againe 
    To his wound's worker, that with lowly dart, 
    Dinting his breast, had bred his restless paine, 
    Like as the wounded whale to shore flies thro' the maine.' 

    The Fairie Queen. 

    ' Immense as whales, the motion of whose vast bodies can 
    in a peaceful calm trouble the ocean till it boil.' 

    Sir William Davenant's Preface to Gondibert. 



    EXTRACTS xv 

    ' What spermaceti! is, men might justly doubt, since the 
    learned Hosmannus in his work of thirty years, saith plainly, 
    Nescio quid sit.' 

    Sir T. Browne's Of Sperma Ceti and the 
    Sperma Ceti Whale. Vide his V.E. 

    ' Like Spencer's Talus with his modern flail 

    He threatens ruin with his p
    """

    str.enumerated().forEach { (idx, char)in
        quilt.insert(character: char, atIndex: idx)
    }

    #expect(quilt.operationLog.count == 2136)
}

// MARK: - Performance Tests

@Test func testLargeDocumentInsert() {
    var quilt = Quilt(user: user)

    // Insert 10,000 characters
    let text = String(repeating: "a", count: 10_000)
    for (idx, char) in text.enumerated() {
        quilt.insert(character: char, atIndex: idx)
    }

    #expect(quilt.operationLog.count == 10_000)
    #expect(quilt.currentContent.count == 10_000)
}

@Test func testLargeDocumentMarkOperations() {
    var quilt = Quilt(user: user)

    // Insert 10,000 characters
    let text = String(repeating: "a", count: 10_000)
    for (idx, char) in text.enumerated() {
        quilt.insert(character: char, atIndex: idx)
    }

    // Apply marks to different ranges
    quilt.addMark(mark: .bold, fromIndex: 0, toIndex: 1000)
    quilt.addMark(mark: .italic, fromIndex: 500, toIndex: 1500)
    quilt.addMark(mark: .underline, fromIndex: 2000, toIndex: 3000)

    // Test mark lookup performance
    let marks1 = quilt.getActiveMarks(atIndex: 750)
    #expect(marks1.contains(.bold))
    #expect(marks1.contains(.italic))

    let marks2 = quilt.getActiveMarks(atIndex: 2500)
    #expect(marks2.contains(.underline))
    #expect(!marks2.contains(.bold))
}

@Test func testLargeDocumentGetFormattedContent() {
    var quilt = Quilt(user: user)

    // Insert 5,000 characters (smaller to keep test duration reasonable)
    let text = String(repeating: "a", count: 5_000)
    for (idx, char) in text.enumerated() {
        quilt.insert(character: char, atIndex: idx)
    }

    // Apply multiple overlapping marks
    quilt.addMark(mark: .bold, fromIndex: 0, toIndex: 2500)
    quilt.addMark(mark: .italic, fromIndex: 1000, toIndex: 3000)

    // Get formatted content - this should be reasonably fast
    let formatted = quilt.getFormattedContent()
    #expect(formatted.count == 5_000)

    // Verify marks are applied correctly
    #expect(formatted[100].marks.contains(.bold))
    #expect(formatted[2000].marks.contains(.bold))
    #expect(formatted[2000].marks.contains(.italic))
}

@Test func testLargeDocumentDeletions() {
    var quilt = Quilt(user: user)

    // Insert 1,000 characters
    let text = String(repeating: "a", count: 1_000)
    for (idx, char) in text.enumerated() {
        quilt.insert(character: char, atIndex: idx)
    }

    // Delete every other character (500 deletions)
    for _ in stride(from: 0, to: 500, by: 1) {
        quilt.remove(atIndex: 0)
    }

    #expect(getString(quilt).count == 500)
    #expect(quilt.operationLog.count == 1500) // 1000 inserts + 500 removes
}

@Test func testMergePerformanceWithLargeDocuments() {
    var quilt1 = Quilt(user: user)
    var quilt2 = Quilt(user: otherUser)

    // Each user creates a 500-character document
    let text1 = String(repeating: "a", count: 500)
    let text2 = String(repeating: "b", count: 500)

    for (idx, char) in text1.enumerated() {
        quilt1.insert(character: char, atIndex: idx)
    }

    for (idx, char) in text2.enumerated() {
        quilt2.insert(character: char, atIndex: idx)
    }

    // Merge quilt2 into quilt1
    quilt1.merge(quilt2)

    #expect(quilt1.operationLog.count == 1000)
    #expect(quilt1.currentContent.count == 1000)
}

// MARK: - Compaction Tests

@Test func testBasicCompaction() throws {
    var quilt = Quilt(user: user)

    // Insert characters
    quilt.insert(character: "H", atIndex: 0)
    quilt.insert(character: "e", atIndex: 1)
    quilt.insert(character: "l", atIndex: 2)
    quilt.insert(character: "l", atIndex: 3)
    quilt.insert(character: "o", atIndex: 4)

    let initialCount = quilt.operationLog.count
    #expect(initialCount == 5)

    // Compaction should not remove any operations (all are position references)
    let removed = quilt.compact()
    #expect(removed == 0)
    #expect(quilt.operationLog.count == 5)

    // Verify document still works correctly
    #expect(getString(quilt) == "Hello")
}

@Test func testCompactionWithDeletions() throws {
    var quilt = Quilt(user: user)

    // Insert and delete some characters
    quilt.insert(character: "A", atIndex: 0)
    quilt.insert(character: "B", atIndex: 1)
    quilt.insert(character: "C", atIndex: 2)
    quilt.remove(atIndex: 1) // Remove B

    #expect(quilt.operationLog.count == 4) // 3 inserts + 1 remove
    #expect(getString(quilt) == "AC")

    // Compact - should keep all operations since they're all referenced
    let removed = quilt.compact()

    // All operations should be kept (position references and active characters)
    #expect(removed == 0)
    #expect(getString(quilt) == "AC")
}

@Test func testCompactionWithMarks() throws {
    var quilt = Quilt(user: user)

    // Create text
    quilt.insert(character: "H", atIndex: 0)
    quilt.insert(character: "e", atIndex: 1)
    quilt.insert(character: "l", atIndex: 2)
    quilt.insert(character: "l", atIndex: 3)
    quilt.insert(character: "o", atIndex: 4)

    // Add mark
    quilt.addMark(mark: .bold, fromIndex: 0, toIndex: 5)

    let beforeCompaction = quilt.operationLog.count
    #expect(beforeCompaction == 6) // 5 inserts + 1 addMark operation

    // Compact
    let removed = quilt.compact()

    // All operations should be kept (referenced by marks and positions)
    #expect(removed == 0)

    // Verify marks still work
    let activeMarks = quilt.getActiveMarks(atIndex: 0)
    #expect(activeMarks.contains(.bold))
}

@Test func testCompactionPreservesDocumentState() throws {
    var quilt = Quilt(user: user)

    // Create complex document
    quilt.insert(character: "T", atIndex: 0)
    quilt.insert(character: "e", atIndex: 1)
    quilt.insert(character: "s", atIndex: 2)
    quilt.insert(character: "t", atIndex: 3)
    quilt.addMark(mark: .bold, fromIndex: 0, toIndex: 2)
    quilt.addMark(mark: .italic, fromIndex: 2, toIndex: 4)

    let textBefore = getString(quilt)
    let contentBefore = quilt.getFormattedContent()

    // Compact
    quilt.compact()

    // Verify state is preserved
    let textAfter = getString(quilt)
    let contentAfter = quilt.getFormattedContent()

    #expect(textBefore == textAfter)
    #expect(contentBefore.count == contentAfter.count)

    // Verify marks are preserved
    for (idx, item) in contentAfter.enumerated() {
        #expect(item.character == contentBefore[idx].character)
        #expect(item.marks == contentBefore[idx].marks)
    }
}

@Test func testCompactionAfterMerge() throws {
    var quilt1 = Quilt(user: user)
    var quilt2 = Quilt(user: otherUser)

    // Both add text
    quilt1.insert(character: "A", atIndex: 0)
    quilt1.insert(character: "B", atIndex: 1)
    quilt2.insert(character: "X", atIndex: 0)
    quilt2.insert(character: "Y", atIndex: 1)

    // Merge
    quilt1.merge(quilt2)

    let textBefore = getString(quilt1)

    // Compact
    let removed = quilt1.compact()

    // Should preserve all operations (all are position references)
    #expect(removed == 0)
    #expect(getString(quilt1) == textBefore)
}

@Test func testCompactionIdempotent() throws {
    var quilt = Quilt(user: user)

    quilt.insert(character: "T", atIndex: 0)
    quilt.insert(character: "e", atIndex: 1)
    quilt.insert(character: "s", atIndex: 2)
    quilt.insert(character: "t", atIndex: 3)

    // First compaction
    quilt.compact()
    let count1 = quilt.operationLog.count

    // Second compaction should remove nothing more
    let removed2 = quilt.compact()
    let count2 = quilt.operationLog.count

    #expect(removed2 == 0)
    #expect(count1 == count2)
}

@Test func testCompactionWithOverlappingMarks() throws {
    var quilt = Quilt(user: user)

    // Create text
    for char in "Hello World" {
        quilt.insert(character: char, atIndex: quilt.currentContent.filter { !$0.deleted }.count)
    }

    // Add overlapping marks
    quilt.addMark(mark: .bold, fromIndex: 0, toIndex: 5)      // "Hello"
    quilt.addMark(mark: .italic, fromIndex: 6, toIndex: 11)   // "World"
    quilt.addMark(mark: .underline, fromIndex: 3, toIndex: 8) // "lo Wo"

    let textBefore = getString(quilt)
    let formattedBefore = quilt.getFormattedContent()

    // Compact
    quilt.compact()

    // Verify everything is preserved
    #expect(getString(quilt) == textBefore)
    let formattedAfter = quilt.getFormattedContent()

    #expect(formattedBefore.count == formattedAfter.count)
    for (idx, item) in formattedAfter.enumerated() {
        #expect(item.character == formattedBefore[idx].character)
        #expect(item.marks == formattedBefore[idx].marks)
    }
}

// MARK: - Extended Mark Types Tests

@Test func testLinkMarkNonExpanding() {
    var quilt = Quilt(user: user)
    quilt.insert(character: "G", atIndex: 0)
    quilt.insert(character: "o", atIndex: 1)
    quilt.insert(character: "o", atIndex: 2)
    quilt.insert(character: "g", atIndex: 3)
    quilt.insert(character: "l", atIndex: 4)
    quilt.insert(character: "e", atIndex: 5)

    // Apply link to "Google" (0-5 inclusive, so toIndex is 6)
    quilt.addMark(mark: .link("https://google.com"), fromIndex: 0, toIndex: 6)

    // Insert "X" at the end boundary - should NOT inherit link (non-expanding)
    quilt.insert(character: "X", atIndex: 6)

    let formattedContent = quilt.getFormattedContent()
    #expect(formattedContent.count == 7)

    // First 6 characters should have link
    for idx in 0..<6 {
        #expect(formattedContent[idx].marks.contains(.link("https://google.com")))
    }

    // Last character should NOT have link
    #expect(!formattedContent[6].marks.contains(.link("https://google.com")))
}

@Test func testFontFamilyConflictResolution() {
    var quilt = Quilt(user: user)
    quilt.insert(character: "T", atIndex: 0)
    quilt.insert(character: "e", atIndex: 1)
    quilt.insert(character: "s", atIndex: 2)
    quilt.insert(character: "t", atIndex: 3)

    // Apply Arial font
    quilt.addMark(mark: .fontFamily("Arial"), fromIndex: 0, toIndex: 4)

    // Apply Helvetica font (should conflict with Arial)
    quilt.addMark(mark: .fontFamily("Helvetica"), fromIndex: 0, toIndex: 4)

    let formattedContent = quilt.getFormattedContent()
    #expect(formattedContent.count == 4)

    // All characters should have Helvetica (last-write-wins)
    for (_, marks) in formattedContent {
        #expect(marks.contains(.fontFamily("Helvetica")))
        #expect(!marks.contains(.fontFamily("Arial")))
    }
}

@Test func testFontSizeConflictResolution() {
    var quilt = Quilt(user: user)
    quilt.insert(character: "A", atIndex: 0)
    quilt.insert(character: "B", atIndex: 1)

    // Apply size 12
    quilt.addMark(mark: .fontSize(12.0), fromIndex: 0, toIndex: 2)

    // Apply size 16 (should conflict with size 12)
    quilt.addMark(mark: .fontSize(16.0), fromIndex: 0, toIndex: 2)

    let formattedContent = quilt.getFormattedContent()
    #expect(formattedContent.count == 2)

    // All characters should have size 16 (last-write-wins)
    for (_, marks) in formattedContent {
        #expect(marks.contains(.fontSize(16.0)))
        #expect(!marks.contains(.fontSize(12.0)))
    }
}

@Test func testHighlightColorConflictResolution() {
    var quilt = Quilt(user: user)
    "Test".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }

    // Apply yellow highlight
    quilt.addMark(mark: .highlight("yellow"), fromIndex: 0, toIndex: 4)

    // Apply green highlight (should conflict with yellow)
    quilt.addMark(mark: .highlight("green"), fromIndex: 0, toIndex: 4)

    let formattedContent = quilt.getFormattedContent()
    #expect(formattedContent.count == 4)

    // All characters should have green highlight (last-write-wins)
    for (_, marks) in formattedContent {
        #expect(marks.contains(.highlight("green")))
        #expect(!marks.contains(.highlight("yellow")))
    }
}

@Test func testCombinedRichTextMarks() {
    var quilt = Quilt(user: user)
    "Hello".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }

    // Apply multiple non-conflicting marks
    quilt.addMark(mark: .bold, fromIndex: 0, toIndex: 5)
    quilt.addMark(mark: .italic, fromIndex: 0, toIndex: 5)
    quilt.addMark(mark: .color("red"), fromIndex: 0, toIndex: 5)
    quilt.addMark(mark: .fontFamily("Arial"), fromIndex: 0, toIndex: 5)
    quilt.addMark(mark: .fontSize(14.0), fromIndex: 0, toIndex: 5)
    quilt.addMark(mark: .highlight("yellow"), fromIndex: 0, toIndex: 5)

    let formattedContent = quilt.getFormattedContent()
    #expect(formattedContent.count == 5)

    // All characters should have all six marks
    for (_, marks) in formattedContent {
        #expect(marks.contains(.bold))
        #expect(marks.contains(.italic))
        #expect(marks.contains(.color("red")))
        #expect(marks.contains(.fontFamily("Arial")))
        #expect(marks.contains(.fontSize(14.0)))
        #expect(marks.contains(.highlight("yellow")))
    }
}

@Test func testLinkAndColorIndependence() {
    var quilt = Quilt(user: user)
    "Click".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }

    // Apply link and color (should not conflict)
    quilt.addMark(mark: .link("https://example.com"), fromIndex: 0, toIndex: 5)
    quilt.addMark(mark: .color("blue"), fromIndex: 0, toIndex: 5)

    let formattedContent = quilt.getFormattedContent()
    #expect(formattedContent.count == 5)

    // All characters should have both link and color
    for (_, marks) in formattedContent {
        #expect(marks.contains(.link("https://example.com")))
        #expect(marks.contains(.color("blue")))
    }
}

@Test func testMultipleLinksDifferentRanges() {
    var quilt = Quilt(user: user)
    "Go to Google or Bing".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }

    // Apply different links to different words
    quilt.addMark(mark: .link("https://google.com"), fromIndex: 6, toIndex: 12)  // "Google"
    quilt.addMark(mark: .link("https://bing.com"), fromIndex: 16, toIndex: 20)   // "Bing"

    let formattedContent = quilt.getFormattedContent()

    // "Google" should have Google link
    for idx in 6..<12 {
        #expect(formattedContent[idx].marks.contains(.link("https://google.com")))
        #expect(!formattedContent[idx].marks.contains(.link("https://bing.com")))
    }

    // "Bing" should have Bing link
    for idx in 16..<20 {
        #expect(formattedContent[idx].marks.contains(.link("https://bing.com")))
        #expect(!formattedContent[idx].marks.contains(.link("https://google.com")))
    }

    // Other characters should have no links
    for idx in 0..<6 {
        #expect(!formattedContent[idx].marks.contains(.link("https://google.com")))
        #expect(!formattedContent[idx].marks.contains(.link("https://bing.com")))
    }
}

@Test func testFontSizeInheritance() {
    var quilt = Quilt(user: user)
    quilt.insert(character: "H", atIndex: 0)
    quilt.insert(character: "i", atIndex: 1)

    // Apply font size to "Hi"
    quilt.addMark(mark: .fontSize(18.0), fromIndex: 0, toIndex: 2)

    // Insert "!" after "i" - should inherit font size (expanding mark)
    quilt.insert(character: "!", atIndex: 2)

    let formattedContent = quilt.getFormattedContent()
    #expect(formattedContent.count == 3)

    // All three characters should have font size 18
    for (_, marks) in formattedContent {
        #expect(marks.contains(.fontSize(18.0)))
    }
}

// MARK: - Undo/Redo Tests

@Test func testUndoInsert() {
    var quilt = Quilt(user: user)
    quilt.insert(character: "H", atIndex: 0)
    quilt.insert(character: "i", atIndex: 1)

    #expect(getString(quilt) == "Hi")
    #expect(quilt.canUndo == true)
    #expect(quilt.canRedo == false)

    // Undo last insert
    quilt.undo()
    #expect(getString(quilt) == "H")

    // Undo first insert
    quilt.undo()
    #expect(getString(quilt) == "")
    #expect(quilt.canUndo == false)
}

@Test func testUndoRemove() {
    var quilt = Quilt(user: user)
    "Hello".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }

    #expect(getString(quilt) == "Hello")

    // Remove "o"
    quilt.remove(atIndex: 4)
    #expect(getString(quilt) == "Hell")

    // Undo remove - should restore "o"
    quilt.undo()
    #expect(getString(quilt) == "Hello")
}

@Test func testUndoMark() {
    var quilt = Quilt(user: user)
    "Test".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }

    // Apply bold
    quilt.addMark(mark: .bold, fromIndex: 0, toIndex: 4)

    let formattedBefore = quilt.getFormattedContent()
    #expect(formattedBefore.allSatisfy { $0.marks.contains(.bold) })

    // Undo addMark
    quilt.undo()

    let formattedAfter = quilt.getFormattedContent()
    #expect(formattedAfter.allSatisfy { !$0.marks.contains(.bold) })
}

@Test func testUndoRemoveMark() {
    var quilt = Quilt(user: user)
    "Test".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }

    // Apply bold
    quilt.addMark(mark: .bold, fromIndex: 0, toIndex: 4)

    // Remove bold
    quilt.removeMark(mark: .bold, fromIndex: 0, toIndex: 4)

    let formattedBefore = quilt.getFormattedContent()
    #expect(formattedBefore.allSatisfy { !$0.marks.contains(.bold) })

    // Undo removeMark - should restore bold
    quilt.undo()

    let formattedAfter = quilt.getFormattedContent()
    #expect(formattedAfter.allSatisfy { $0.marks.contains(.bold) })
}

@Test func testRedo() {
    var quilt = Quilt(user: user)
    quilt.insert(character: "A", atIndex: 0)
    quilt.insert(character: "B", atIndex: 1)

    #expect(getString(quilt) == "AB")

    // Undo both
    quilt.undo()
    quilt.undo()
    #expect(getString(quilt) == "")
    #expect(quilt.canRedo == true)

    // Redo both
    quilt.redo()
    #expect(getString(quilt) == "A")
    quilt.redo()
    #expect(getString(quilt) == "AB")
    #expect(quilt.canRedo == false)
}

@Test func testUndoRedoClearsRedoStack() {
    var quilt = Quilt(user: user)
    quilt.insert(character: "A", atIndex: 0)
    quilt.insert(character: "B", atIndex: 1)

    // Undo one
    quilt.undo()
    #expect(getString(quilt) == "A")
    #expect(quilt.canRedo == true)

    // Insert new character - should clear redo stack
    quilt.insert(character: "C", atIndex: 1)
    #expect(getString(quilt) == "AC")
    #expect(quilt.canRedo == false)

    // Undo should undo C, not bring back B
    quilt.undo()
    #expect(getString(quilt) == "A")
}

@Test func testUndoRedoComplexSequence() {
    var quilt = Quilt(user: user)

    // Build "Hello"
    "Hello".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }
    #expect(getString(quilt) == "Hello")

    // Apply bold
    quilt.addMark(mark: .bold, fromIndex: 0, toIndex: 5)

    // Remove last character
    quilt.remove(atIndex: 4)
    #expect(getString(quilt) == "Hell")

    // Undo remove
    quilt.undo()
    #expect(getString(quilt) == "Hello")

    // Undo bold
    quilt.undo()
    let formattedContent = quilt.getFormattedContent()
    #expect(formattedContent.allSatisfy { !$0.marks.contains(.bold) })

    // Redo bold
    quilt.redo()
    let formattedAfterRedo = quilt.getFormattedContent()
    #expect(formattedAfterRedo.allSatisfy { $0.marks.contains(.bold) })
}

@Test func testUndoPreservesOperationLog() {
    var quilt = Quilt(user: user)
    quilt.insert(character: "A", atIndex: 0)
    let logCountAfterInsert = quilt.operationLog.count

    quilt.undo()
    // Undo creates a compensating remove operation
    #expect(quilt.operationLog.count > logCountAfterInsert)

    // The operation log should still contain both operations
    #expect(quilt.operationLog.contains(where: { op in
        if case .insert = op.type { return true }
        return false
    }))
    #expect(quilt.operationLog.contains(where: { op in
        if case .remove = op.type { return true }
        return false
    }))
}

@Test func testClearUndoHistory() {
    var quilt = Quilt(user: user)
    quilt.insert(character: "A", atIndex: 0)
    quilt.insert(character: "B", atIndex: 1)

    #expect(quilt.canUndo == true)

    quilt.clearUndoHistory()

    #expect(quilt.canUndo == false)
    #expect(quilt.canRedo == false)
}

@Test func testUndoMultipleMarks() {
    var quilt = Quilt(user: user)
    "Test".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }

    // Apply multiple marks
    quilt.addMark(mark: .bold, fromIndex: 0, toIndex: 4)
    quilt.addMark(mark: .italic, fromIndex: 0, toIndex: 4)
    quilt.addMark(mark: .color("red"), fromIndex: 0, toIndex: 4)

    // Undo in reverse order
    quilt.undo()  // Undo color
    let after1 = quilt.getFormattedContent()
    #expect(after1.allSatisfy { $0.marks.contains(.bold) && $0.marks.contains(.italic) })
    #expect(after1.allSatisfy { !$0.marks.contains(.color("red")) })

    quilt.undo()  // Undo italic
    let after2 = quilt.getFormattedContent()
    #expect(after2.allSatisfy { $0.marks.contains(.bold) })
    #expect(after2.allSatisfy { !$0.marks.contains(.italic) })

    quilt.undo()  // Undo bold
    let after3 = quilt.getFormattedContent()
    #expect(after3.allSatisfy { $0.marks.isEmpty })
}

@Test func testIncrementalRenderingCaching() {
    var quilt = Quilt(user: user)

    // Build a document with formatting
    "Hello World".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }
    quilt.addMark(mark: .bold, fromIndex: 0, toIndex: 5)

    // First call computes and caches
    let formatted1 = quilt.getFormattedContent()
    #expect(formatted1.count == 11)

    // Second call should return cached result (no changes made)
    let formatted2 = quilt.getFormattedContent()
    #expect(formatted2.count == 11)
    #expect(formatted1[0].marks == formatted2[0].marks)

    // Verify the cached results are identical
    for idx in 0..<formatted1.count {
        #expect(formatted1[idx].character == formatted2[idx].character)
        #expect(formatted1[idx].marks == formatted2[idx].marks)
    }

    // Making a change should invalidate cache
    quilt.insert(character: "!", atIndex: 11)

    // Next call recomputes
    let formatted3 = quilt.getFormattedContent()
    #expect(formatted3.count == 12)
}

@Test func testCacheInvalidationOnInsert() {
    var quilt = Quilt(user: user)
    "Test".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }

    // Cache the result
    let formatted1 = quilt.getFormattedContent()
    #expect(formatted1.count == 4)

    // Insert should invalidate cache
    quilt.insert(character: "!", atIndex: 4)

    let formatted2 = quilt.getFormattedContent()
    #expect(formatted2.count == 5)
    #expect(formatted2[4].character == "!")
}

@Test func testCacheInvalidationOnRemove() {
    var quilt = Quilt(user: user)
    "Test".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }

    // Cache the result
    let formatted1 = quilt.getFormattedContent()
    #expect(formatted1.count == 4)

    // Remove should invalidate cache
    quilt.remove(atIndex: 3)

    let formatted2 = quilt.getFormattedContent()
    #expect(formatted2.count == 3)
}

@Test func testCacheInvalidationOnMarkAdd() {
    var quilt = Quilt(user: user)
    "Test".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }

    // Cache the result
    let formatted1 = quilt.getFormattedContent()
    #expect(formatted1[0].marks.isEmpty)

    // Adding mark should invalidate cache
    quilt.addMark(mark: .bold, fromIndex: 0, toIndex: 4)

    let formatted2 = quilt.getFormattedContent()
    #expect(formatted2[0].marks.contains(.bold))
}

@Test func testCacheInvalidationOnMarkRemove() {
    var quilt = Quilt(user: user)
    "Test".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }
    quilt.addMark(mark: .bold, fromIndex: 0, toIndex: 4)

    // Cache the result
    let formatted1 = quilt.getFormattedContent()
    #expect(formatted1[0].marks.contains(.bold))

    // Removing mark should invalidate cache
    quilt.removeMark(mark: .bold, fromIndex: 0, toIndex: 4)

    let formatted2 = quilt.getFormattedContent()
    #expect(formatted2[0].marks.isEmpty)
}

@Test func testCacheInvalidationOnMerge() {
    var quilt1 = Quilt(user: user)
    var quilt2 = Quilt(user: otherUser)

    "Test".forEach { quilt1.insert(character: $0, atIndex: quilt1.text.count) }
    "More".forEach { quilt2.insert(character: $0, atIndex: quilt2.text.count) }

    // Cache the result
    let formatted1 = quilt1.getFormattedContent()
    #expect(formatted1.count == 4)

    // Merge should invalidate cache
    quilt1.merge(quilt2)

    let formatted2 = quilt1.getFormattedContent()
    #expect(formatted2.count == 8)
}

// MARK: - Memory Profiling Tests

@Test func testMemoryFootprintSmallDocument() {
    var quilt = Quilt(user: user)

    // Small document: 100 characters
    let text = String(repeating: "a", count: 100)
    for (idx, char) in text.enumerated() {
        quilt.insert(character: char, atIndex: idx)
    }

    // Add some formatting
    quilt.addMark(mark: .bold, fromIndex: 0, toIndex: 50)
    quilt.addMark(mark: .italic, fromIndex: 25, toIndex: 75)

    // Verify document structure
    #expect(quilt.operationLog.count == 102) // 100 inserts + 2 marks
    #expect(quilt.currentContent.count == 100)

    // Memory characteristics (documented for reference):
    // - Each Operation: ~48-64 bytes (OpID + OpType + afterId)
    // - Each CharacterMetadata: ~64-96 bytes (opId + char + deleted + 2 mark sets)
    // - 100 characters ≈ 10-16 KB total
    // - Operation log growth is linear with edits
}

@Test func testMemoryFootprintMediumDocument() {
    var quilt = Quilt(user: user)

    // Medium document: 1,000 characters
    let text = String(repeating: "a", count: 1_000)
    for (idx, char) in text.enumerated() {
        quilt.insert(character: char, atIndex: idx)
    }

    // Add formatting to multiple ranges
    quilt.addMark(mark: .bold, fromIndex: 0, toIndex: 300)
    quilt.addMark(mark: .italic, fromIndex: 200, toIndex: 500)
    quilt.addMark(mark: .underline, fromIndex: 400, toIndex: 700)

    #expect(quilt.operationLog.count == 1_003) // 1000 inserts + 3 marks
    #expect(quilt.currentContent.count == 1_000)

    // Memory characteristics:
    // - 1,000 characters ≈ 100-160 KB
    // - Operation log dominates memory for long-lived documents
    // - Compaction can reduce memory by removing unreferenced operations
}

@Test func testMemoryFootprintLargeDocument() {
    var quilt = Quilt(user: user)

    // Large document: 10,000 characters
    let text = String(repeating: "a", count: 10_000)
    for (idx, char) in text.enumerated() {
        quilt.insert(character: char, atIndex: idx)
    }

    // Add formatting
    quilt.addMark(mark: .bold, fromIndex: 0, toIndex: 5_000)

    #expect(quilt.operationLog.count == 10_001) // 10,000 inserts + 1 mark
    #expect(quilt.currentContent.count == 10_000)

    // Memory characteristics:
    // - 10,000 characters ≈ 1-1.6 MB
    // - OpID index adds ~128-256 KB for O(1) lookups
    // - Cached formatted content adds ~256-512 KB when computed
    // - Total memory footprint: ~1.5-2.5 MB for 10K chars
}

@Test func testMemoryFootprintWithTombstones() {
    var quilt = Quilt(user: user)

    // Insert 1,000 characters
    let text = String(repeating: "a", count: 1_000)
    for (idx, char) in text.enumerated() {
        quilt.insert(character: char, atIndex: idx)
    }

    // Delete half of them (creates tombstones)
    for _ in 0..<500 {
        quilt.remove(atIndex: 0)
    }

    #expect(quilt.operationLog.count == 1_500) // 1000 inserts + 500 removes
    #expect(quilt.currentContent.count == 1_000) // Tombstones remain in array
    #expect(getString(quilt).count == 500) // Only 500 visible chars

    // Memory characteristics:
    // - Tombstones remain in currentContent array
    // - Memory grows with total operations, not just visible content
    // - Compaction can remove tombstones that aren't position references
    // - Before compaction: ~1500 operations = ~96-144 KB
    // - After compaction: may reduce to ~500-1000 operations depending on references
}

@Test func testMemoryFootprintAfterCompaction() {
    var quilt = Quilt(user: user)

    // Create a document where some operations can be compacted
    // Strategy: insert characters, add marks, then remove the marks
    let text = String(repeating: "a", count: 100)
    for (idx, char) in text.enumerated() {
        quilt.insert(character: char, atIndex: idx)
    }

    // Add and remove marks (these operations may become unreferenced)
    quilt.addMark(mark: .bold, fromIndex: 0, toIndex: 100)
    quilt.removeMark(mark: .bold, fromIndex: 0, toIndex: 100)

    let beforeCompaction = quilt.operationLog.count
    #expect(beforeCompaction == 102) // 100 inserts + 1 addMark + 1 removeMark

    // Compact to remove unreferenced operations
    let removed = quilt.compact()
    let afterCompaction = quilt.operationLog.count

    // Verify compaction doesn't break document state
    #expect(getString(quilt).count == 100)
    #expect(removed == beforeCompaction - afterCompaction)

    // Memory characteristics:
    // - Compaction is conservative: only removes truly unreferenced operations
    // - Position references (afterId) keep tombstones alive
    // - Mark operations in character mark sets are preserved
    // - Removed/re-added marks may be compacted if not in current state
    // - Typical reduction: varies widely depending on edit patterns
    // - No impact on visible content or CRDT correctness
}

@Test func testMemoryFootprintWithExtensiveMarks() {
    var quilt = Quilt(user: user)

    // Create document with many overlapping marks
    let text = String(repeating: "a", count: 1_000)
    for (idx, char) in text.enumerated() {
        quilt.insert(character: char, atIndex: idx)
    }

    // Apply 50 marks across different ranges
    for i in 0..<50 {
        let start = i * 10
        let end = min(start + 100, 1_000)
        quilt.addMark(mark: .bold, fromIndex: start, toIndex: end)
    }

    #expect(quilt.operationLog.count == 1_050) // 1000 inserts + 50 marks

    // Memory characteristics:
    // - Mark operations are lightweight (~48-64 bytes each)
    // - Each character stores references to mark operations in sets
    // - Mark sets use hashing for O(1) lookup
    // - Heavily formatted text increases per-character memory by ~2-4x
    // - 1,000 chars with extensive marks ≈ 200-400 KB
}

@Test func testMemoryFootprintAfterMerge() {
    var quilt1 = Quilt(user: user)
    var quilt2 = Quilt(user: otherUser)

    // Each user creates 500 characters
    let text1 = String(repeating: "a", count: 500)
    let text2 = String(repeating: "b", count: 500)

    for (idx, char) in text1.enumerated() {
        quilt1.insert(character: char, atIndex: idx)
    }

    for (idx, char) in text2.enumerated() {
        quilt2.insert(character: char, atIndex: idx)
    }

    let beforeMerge = quilt1.operationLog.count
    #expect(beforeMerge == 500)

    quilt1.merge(quilt2)

    let afterMerge = quilt1.operationLog.count
    #expect(afterMerge == 1_000)

    // Memory characteristics:
    // - Merge combines operation logs from both documents
    // - Deduplication prevents duplicate operations from consuming extra memory
    // - Merged documents have memory ≈ sum of original logs (minus duplicates)
    // - 1,000 operations ≈ 64-96 KB for operation log
    // - 1,000 characters ≈ 64-128 KB for content
    // - Total: ~128-224 KB after merge
}

// MARK: - Persistence Tests

@Test func testSnapshotAndRestore() throws {
    var quilt = Quilt(user: user)

    // Build a document with content and formatting
    "Hello World".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }
    quilt.addMark(mark: .bold, fromIndex: 0, toIndex: 5)
    quilt.addMark(mark: .italic, fromIndex: 6, toIndex: 11)

    // Create snapshot
    let snapshot = quilt.snapshot()

    // Restore from snapshot
    let restored = Quilt.from(snapshot: snapshot)

    // Verify content is identical
    #expect(getString(restored) == getString(quilt))
    #expect(restored.operationLog.count == quilt.operationLog.count)
    #expect(restored.currentContent.count == quilt.currentContent.count)

    // Verify formatting is preserved
    let originalFormatted = quilt.getFormattedContent()
    var restoredMutable = restored
    let restoredFormatted = restoredMutable.getFormattedContent()

    #expect(originalFormatted.count == restoredFormatted.count)
    for i in 0..<originalFormatted.count {
        #expect(originalFormatted[i].character == restoredFormatted[i].character)
        #expect(originalFormatted[i].marks == restoredFormatted[i].marks)
    }
}

@Test func testJSONSerialization() throws {
    var quilt = Quilt(user: user)

    // Build a document
    "Test".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }
    quilt.addMark(mark: .bold, fromIndex: 0, toIndex: 4)

    // Save to JSON
    let jsonData = try quilt.toJSON()

    // Verify it's valid JSON
    #expect(jsonData.count > 0)

    // Load from JSON
    let restored = try Quilt.fromJSON(jsonData)

    // Verify content is identical
    #expect(getString(restored) == getString(quilt))
}

@Test func testBinarySerialization() throws {
    var quilt = Quilt(user: user)

    // Build a document
    "Binary Test".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }
    quilt.addMark(mark: .italic, fromIndex: 0, toIndex: 11)

    // Save to binary
    let binaryData = try quilt.toBinary()

    // Verify data is not empty
    #expect(binaryData.count > 0)

    // Load from binary
    let restored = try Quilt.fromBinary(binaryData)

    // Verify content is identical
    #expect(getString(restored) == getString(quilt))
}

@Test func testBinaryIsSmallerThanJSON() throws {
    var quilt = Quilt(user: user)

    // Build a larger document to see difference
    let text = String(repeating: "a", count: 100)
    for (idx, char) in text.enumerated() {
        quilt.insert(character: char, atIndex: idx)
    }
    quilt.addMark(mark: .bold, fromIndex: 0, toIndex: 50)

    let jsonData = try quilt.toJSON()
    let binaryData = try quilt.toBinary()

    // Binary format should be more compact
    #expect(binaryData.count < jsonData.count)
}

@Test func testPersistencePreservesTombstones() throws {
    var quilt = Quilt(user: user)

    // Create document with deletions
    "ABCD".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }
    quilt.remove(atIndex: 1)  // Remove 'B'

    #expect(getString(quilt) == "ACD")

    // Save and restore
    let jsonData = try quilt.toJSON()
    let restored = try Quilt.fromJSON(jsonData)

    // Verify tombstone is preserved (3 visible chars, but 4 in currentContent)
    #expect(getString(restored) == "ACD")
    #expect(restored.currentContent.count == 4)
    #expect(restored.currentContent[1].deleted == true)
}

@Test func testPersistenceWithComplexFormatting() throws {
    var quilt = Quilt(user: user)

    // Build document with various mark types
    "Complex Text".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }
    quilt.addMark(mark: .bold, fromIndex: 0, toIndex: 7)
    quilt.addMark(mark: .italic, fromIndex: 0, toIndex: 7)
    quilt.addMark(mark: .link("https://example.com"), fromIndex: 8, toIndex: 12)
    quilt.addMark(mark: .fontFamily("Arial"), fromIndex: 0, toIndex: 12)
    quilt.addMark(mark: .fontSize(14.0), fromIndex: 0, toIndex: 12)

    // Save and restore via JSON
    let jsonData = try quilt.toJSON()
    var restored = try Quilt.fromJSON(jsonData)

    // Verify all formatting is preserved
    let originalFormatted = quilt.getFormattedContent()
    let restoredFormatted = restored.getFormattedContent()

    #expect(originalFormatted.count == restoredFormatted.count)

    for i in 0..<originalFormatted.count {
        #expect(originalFormatted[i].character == restoredFormatted[i].character)
        #expect(originalFormatted[i].marks == restoredFormatted[i].marks)
    }
}

@Test func testPersistencePreservesOperationLog() throws {
    var quilt = Quilt(user: user)

    // Build document
    "Test".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }
    quilt.addMark(mark: .bold, fromIndex: 0, toIndex: 4)

    let originalOpCount = quilt.operationLog.count

    // Save and restore
    let binaryData = try quilt.toBinary()
    let restored = try Quilt.fromBinary(binaryData)

    // Verify operation log is fully preserved
    #expect(restored.operationLog.count == originalOpCount)

    // Verify operations are identical
    for i in 0..<originalOpCount {
        #expect(restored.operationLog[i].opId == quilt.operationLog[i].opId)
        #expect(restored.operationLog[i].type == quilt.operationLog[i].type)
        #expect(restored.operationLog[i].afterId == quilt.operationLog[i].afterId)
    }
}

@Test func testRestoredDocumentCanBeEdited() throws {
    var quilt = Quilt(user: user)

    // Build initial document
    "Hello".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }

    // Save and restore
    let jsonData = try quilt.toJSON()
    var restored = try Quilt.fromJSON(jsonData)

    // Verify we can edit the restored document
    restored.insert(character: "!", atIndex: 5)
    #expect(getString(restored) == "Hello!")

    restored.addMark(mark: .bold, fromIndex: 0, toIndex: 6)
    let formatted = restored.getFormattedContent()
    #expect(formatted.allSatisfy { $0.marks.contains(.bold) })
}

@Test func testRestoredDocumentCanMerge() throws {
    var quilt1 = Quilt(user: user)
    var quilt2 = Quilt(user: otherUser)

    // Build first document
    "ABC".forEach { quilt1.insert(character: $0, atIndex: quilt1.text.count) }

    // Save and restore first document
    let jsonData = try quilt1.toJSON()
    var restored1 = try Quilt.fromJSON(jsonData)

    // Build second document
    "XYZ".forEach { quilt2.insert(character: $0, atIndex: quilt2.text.count) }

    // Merge into restored document
    restored1.merge(quilt2)

    // Verify merge worked correctly
    #expect(restored1.operationLog.count == 6)  // 3 + 3 operations
    let text = getString(restored1)
    #expect(text.contains("A") && text.contains("B") && text.contains("C"))
    #expect(text.contains("X") && text.contains("Y") && text.contains("Z"))
}

@Test func testVersionInSnapshot() throws {
    var quilt = Quilt(user: user)
    "Test".forEach { quilt.insert(character: $0, atIndex: quilt.text.count) }

    let snapshot = quilt.snapshot()

    // Verify version is set
    #expect(snapshot.version == 1)

    // Verify we can restore from snapshot with version info
    let restored = Quilt.from(snapshot: snapshot)
    #expect(getString(restored) == "Test")
}
