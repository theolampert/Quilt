import Foundation
import Testing
@testable import Quilt

// MARK: - Fuzzing Tests

/// Tests CRDT properties with randomized concurrent operations
@Test func testFuzzConcurrentInserts() {
    let user1 = UUID()
    let user2 = UUID()

    // Run multiple fuzzing iterations
    for _ in 0..<10 {
        var doc1 = Quilt(user: user1)
        var doc2 = Quilt(user: user2)

        // Each user inserts 50 random characters
        let chars = "abcdefghijklmnopqrstuvwxyz"
        for _ in 0..<50 {
            let randomChar = chars.randomElement()!
            let randomPos = Int.random(in: 0...doc1.text.count)
            doc1.insert(character: randomChar, atIndex: randomPos)
        }

        for _ in 0..<50 {
            let randomChar = chars.randomElement()!
            let randomPos = Int.random(in: 0...doc2.text.count)
            doc2.insert(character: randomChar, atIndex: randomPos)
        }

        // Merge and verify convergence
        var doc1Copy = doc1
        var doc2Copy = doc2

        doc1Copy.merge(doc2Copy)
        doc2Copy.merge(doc1)

        // Both should converge to the same state
        #expect(doc1Copy.text == doc2Copy.text)
        #expect(doc1Copy.operationLog.count == doc2Copy.operationLog.count)
    }
}

/// Tests that concurrent insertions and deletions converge correctly
@Test func testFuzzConcurrentInsertsAndDeletes() {
    let user1 = UUID()
    let user2 = UUID()

    for _ in 0..<10 {
        var doc1 = Quilt(user: user1)
        var doc2 = Quilt(user: user2)

        // Start with some initial content
        "Initial".forEach { doc1.insert(character: $0, atIndex: doc1.text.count) }
        "Initial".forEach { doc2.insert(character: $0, atIndex: doc2.text.count) }

        // User 1: random inserts and deletes
        let chars1 = Array("abcdefghijklmnopqrstuvwxyz")
        for _ in 0..<30 {
            if Bool.random() && !doc1.text.isEmpty {
                let randomPos = Int.random(in: 0..<doc1.text.count)
                doc1.remove(atIndex: randomPos)
            } else {
                let randomChar = chars1.randomElement()!
                let randomPos = Int.random(in: 0...doc1.text.count)
                doc1.insert(character: randomChar, atIndex: randomPos)
            }
        }

        // User 2: random inserts and deletes
        let chars2 = Array("abcdefghijklmnopqrstuvwxyz")
        for _ in 0..<30 {
            if Bool.random() && !doc2.text.isEmpty {
                let randomPos = Int.random(in: 0..<doc2.text.count)
                doc2.remove(atIndex: randomPos)
            } else {
                let randomChar = chars2.randomElement()!
                let randomPos = Int.random(in: 0...doc2.text.count)
                doc2.insert(character: randomChar, atIndex: randomPos)
            }
        }

        // Merge and verify convergence
        var doc1Copy = doc1
        var doc2Copy = doc2

        doc1Copy.merge(doc2Copy)
        doc2Copy.merge(doc1)

        // Convergence property: both replicas must have identical state
        #expect(doc1Copy.text == doc2Copy.text)
    }
}

/// Tests that mark operations converge correctly with concurrent edits
@Test func testFuzzConcurrentMarks() {
    let user1 = UUID()
    let user2 = UUID()

    for _ in 0..<5 {
        var doc1 = Quilt(user: user1)
        var doc2 = Quilt(user: user2)

        // Start with shared content
        "TestDocument".forEach { doc1.insert(character: $0, atIndex: doc1.text.count) }
        "TestDocument".forEach { doc2.insert(character: $0, atIndex: doc2.text.count) }

        // User 1: apply random marks
        for _ in 0..<10 {
            let markTypes: [MarkType] = [.bold, .italic, .underline, .color("red")]
            let randomMark = markTypes.randomElement()!
            let start = Int.random(in: 0..<doc1.text.count)
            let end = Int.random(in: (start+1)...doc1.text.count)
            doc1.addMark(mark: randomMark, fromIndex: start, toIndex: end)
        }

        // User 2: apply random marks
        for _ in 0..<10 {
            let markTypes: [MarkType] = [.bold, .italic, .underline, .color("blue")]
            let randomMark = markTypes.randomElement()!
            let start = Int.random(in: 0..<doc2.text.count)
            let end = Int.random(in: (start+1)...doc2.text.count)
            doc2.addMark(mark: randomMark, fromIndex: start, toIndex: end)
        }

        // Merge
        var doc1Copy = doc1
        var doc2Copy = doc2

        doc1Copy.merge(doc2Copy)
        doc2Copy.merge(doc1)

        // Verify convergence
        #expect(doc1Copy.text == doc2Copy.text)
        #expect(doc1Copy.operationLog.count == doc2Copy.operationLog.count)
    }
}

// MARK: - Property-Based Tests

/// Tests the commutativity property: A+B = B+A for CRDT operations
@Test func testPropertyCommutativity() {
    let user1 = UUID()
    let user2 = UUID()

    // Test multiple scenarios
    for _ in 0..<20 {
        var docA = Quilt(user: user1)
        var docB = Quilt(user: user2)

        // Apply random operations to each document
        let charsA = Array("abcdefghijklmnopqrstuvwxyz")
        for _ in 0..<10 {
            let char = charsA.randomElement()!
            docA.insert(character: char, atIndex: Int.random(in: 0...docA.text.count))
        }

        let charsB = Array("0123456789")
        for _ in 0..<10 {
            let char = charsB.randomElement()!
            docB.insert(character: char, atIndex: Int.random(in: 0...docB.text.count))
        }

        // Test commutativity: A+B should equal B+A
        var docAB = docA
        docAB.merge(docB)

        var docBA = docB
        docBA.merge(docA)

        // Commutativity property
        #expect(docAB.text == docBA.text)
        #expect(docAB.operationLog.count == docBA.operationLog.count)
    }
}

/// Tests the associativity property: (A+B)+C = A+(B+C)
@Test func testPropertyAssociativity() {
    let user1 = UUID()
    let user2 = UUID()
    let user3 = UUID()

    for _ in 0..<10 {
        var docA = Quilt(user: user1)
        var docB = Quilt(user: user2)
        var docC = Quilt(user: user3)

        // Create distinct content for each document
        "AAA".forEach { docA.insert(character: $0, atIndex: docA.text.count) }
        "BBB".forEach { docB.insert(character: $0, atIndex: docB.text.count) }
        "CCC".forEach { docC.insert(character: $0, atIndex: docC.text.count) }

        // Test (A+B)+C
        var docAB = docA
        docAB.merge(docB)
        var docABC1 = docAB
        docABC1.merge(docC)

        // Test A+(B+C)
        var docBC = docB
        docBC.merge(docC)
        var docABC2 = docA
        docABC2.merge(docBC)

        // Associativity property
        #expect(docABC1.text == docABC2.text)
        #expect(docABC1.operationLog.count == docABC2.operationLog.count)
    }
}

/// Tests the idempotence property: A+A = A (merging with self is no-op)
@Test func testPropertyIdempotence() {
    let user = UUID()

    for _ in 0..<10 {
        var doc = Quilt(user: user)

        // Add content
        "TestContent".forEach { doc.insert(character: $0, atIndex: doc.text.count) }

        let originalText = doc.text
        let originalOpCount = doc.operationLog.count

        // Merge with itself (copy before merge to avoid mutating the copy)
        let docCopy = doc
        doc.merge(docCopy)

        // Idempotence property: merging with self doesn't change state
        // All operations from the copy are already in doc, so deduplication should keep count the same
        #expect(doc.text == originalText)
        #expect(doc.operationLog.count == originalOpCount)
    }
}

/// Tests determinism: same operations in same order produce same result
@Test func testPropertyDeterminism() {
    let user = UUID()

    // Generate a random sequence of operations
    var operations: [(type: String, char: Character?, index: Int)] = []
    let opChars = Array("abc")
    for _ in 0..<50 {
        if Bool.random() {
            operations.append((type: "insert", char: opChars.randomElement()!, index: 0))
        } else {
            operations.append((type: "remove", char: nil, index: 0))
        }
    }

    // Apply operations twice to two separate documents
    var doc1 = Quilt(user: user)
    var doc2 = Quilt(user: user)

    for op in operations {
        if op.type == "insert", let char = op.char {
            let pos = min(op.index, doc1.text.count)
            doc1.insert(character: char, atIndex: pos)
            doc2.insert(character: char, atIndex: pos)
        } else {
            if !doc1.text.isEmpty && !doc2.text.isEmpty {
                doc1.remove(atIndex: 0)
                doc2.remove(atIndex: 0)
            }
        }
    }

    // Determinism property: same operations = same result
    #expect(doc1.text == doc2.text)
    #expect(doc1.operationLog.count == doc2.operationLog.count)
}

// MARK: - Stress Tests

/// Stress test with thousands of sequential operations
@Test func testStressSequentialOperations() {
    var doc = Quilt(user: UUID())

    // Insert 2000 characters
    for i in 0..<2000 {
        doc.insert(character: Character("a"), atIndex: i)
    }

    #expect(doc.text.count == 2000)
    #expect(doc.operationLog.count == 2000)

    // Delete half of them
    for _ in 0..<1000 {
        doc.remove(atIndex: 0)
    }

    #expect(doc.text.count == 1000)
}

/// Stress test with many concurrent users
@Test func testStressManyUsers() {
    // Simulate 10 users making concurrent edits
    var users: [Quilt] = []
    for _ in 0..<10 {
        users.append(Quilt(user: UUID()))
    }

    // Each user creates 20 characters
    for i in 0..<users.count {
        for j in 0..<20 {
            users[i].insert(character: Character("\(i)"), atIndex: j)
        }
    }

    // Merge all into first document
    var merged = users[0]
    for i in 1..<users.count {
        merged.merge(users[i])
    }

    // Verify all operations are present
    #expect(merged.operationLog.count == 200)  // 10 users * 20 ops each
}

/// Stress test with extensive mark operations
@Test func testStressExtensiveMarks() {
    var doc = Quilt(user: UUID())

    // Create a document with 500 characters
    for i in 0..<500 {
        doc.insert(character: Character("a"), atIndex: i)
    }

    // Apply 100 marks to various ranges
    for _ in 0..<100 {
        let start = Int.random(in: 0..<250)
        let end = Int.random(in: (start+1)...500)
        doc.addMark(mark: .bold, fromIndex: start, toIndex: end)
    }

    #expect(doc.operationLog.count == 600)  // 500 inserts + 100 marks

    // Verify document is still functional
    doc.insert(character: "!", atIndex: 500)
    #expect(doc.text.count == 501)
}

/// Stress test: rapid merge cycles
@Test func testStressRapidMergeCycles() {
    var doc1 = Quilt(user: UUID())
    var doc2 = Quilt(user: UUID())

    // Perform 50 cycles of edit and merge
    for _ in 0..<50 {
        doc1.insert(character: "A", atIndex: doc1.text.count)
        doc2.insert(character: "B", atIndex: doc2.text.count)

        // Merge back and forth
        doc1.merge(doc2)
        doc2.merge(doc1)

        // After merge, both should be identical
        #expect(doc1.text == doc2.text)
    }

    // Both documents should have all operations
    #expect(doc1.operationLog.count == 100)  // 50 from each user
    #expect(doc2.operationLog.count == 100)
}

/// Stress test: compaction under heavy load
@Test func testStressCompactionUnderLoad() {
    var doc = Quilt(user: UUID())

    // Insert 1000 characters
    for i in 0..<1000 {
        doc.insert(character: "x", atIndex: i)
    }

    // Delete 800 of them
    for _ in 0..<800 {
        doc.remove(atIndex: 0)
    }

    let beforeCompaction = doc.operationLog.count
    #expect(beforeCompaction == 1800)

    // Compact
    _ = doc.compact()

    // Verify compaction didn't break document
    #expect(doc.text.count == 200)

    // Verify we can still edit
    doc.insert(character: "!", atIndex: 0)
    #expect(doc.text.count == 201)
}
