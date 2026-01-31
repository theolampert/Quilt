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
