import AppKit
import XCTest
@testable import SSH_Keys_Manager

final class SSHKeyFileActionsTests: XCTestCase {
    private var pasteboards: [NSPasteboard] = []

    override func tearDown() {
        for pasteboard in pasteboards {
            pasteboard.clearContents()
        }

        pasteboards.removeAll()
        super.tearDown()
    }

    func testSensitiveCopyClearsPasteboardAfterTimeout() throws {
        let pasteboard = try makePasteboard()
        let actions = SSHKeyFileActions(pasteboard: pasteboard)

        XCTAssertTrue(actions.copySensitiveToPasteboard("PRIVATE_KEY", clearAfter: 0.05))

        wait(for: 0.12)
        XCTAssertNil(pasteboard.string(forType: .string))
    }

    func testSensitiveCopyDoesNotClearDifferentClipboardContent() throws {
        let pasteboard = try makePasteboard()
        let actions = SSHKeyFileActions(pasteboard: pasteboard)

        XCTAssertTrue(actions.copySensitiveToPasteboard("PRIVATE_KEY", clearAfter: 0.08))
        pasteboard.clearContents()
        pasteboard.setString("new clipboard value", forType: .string)

        wait(for: 0.15)
        XCTAssertEqual(pasteboard.string(forType: .string), "new clipboard value")
    }

    func testConsecutiveSensitiveCopiesCancelFirstClear() throws {
        let pasteboard = try makePasteboard()
        let actions = SSHKeyFileActions(pasteboard: pasteboard)

        XCTAssertTrue(actions.copySensitiveToPasteboard("FIRST_PRIVATE_KEY", clearAfter: 0.05))
        wait(for: 0.02)
        XCTAssertTrue(actions.copySensitiveToPasteboard("SECOND_PRIVATE_KEY", clearAfter: 0.15))

        wait(for: 0.08)
        XCTAssertEqual(pasteboard.string(forType: .string), "SECOND_PRIVATE_KEY")

        wait(for: 0.12)
        XCTAssertNil(pasteboard.string(forType: .string))
    }

    func testSensitiveCopyWithZeroClearDelayLeavesPasteboardUnchanged() throws {
        let pasteboard = try makePasteboard()
        let actions = SSHKeyFileActions(pasteboard: pasteboard)

        XCTAssertTrue(actions.copySensitiveToPasteboard("PRIVATE_KEY", clearAfter: 0))

        wait(for: 0.08)
        XCTAssertEqual(pasteboard.string(forType: .string), "PRIVATE_KEY")
    }

    func testFailedWriteDoesNotScheduleClear() {
        let pasteboard = TestKeyPasteboard(writeSucceeds: false)
        let actions = SSHKeyFileActions(pasteboard: pasteboard)

        XCTAssertFalse(actions.copySensitiveToPasteboard("PRIVATE_KEY", clearAfter: 0.05))

        wait(for: 0.12)
        XCTAssertEqual(pasteboard.clearCount, 1)
    }

    func testSensitiveCopyPreservesOwnershipChangeDuringWrite() {
        let pasteboard = TestKeyPasteboard(writeSucceeds: true, replacedDuringWrite: true)
        let actions = SSHKeyFileActions(pasteboard: pasteboard)

        XCTAssertTrue(actions.copySensitiveToPasteboard("PRIVATE_KEY", clearAfter: 0.05))

        wait(for: 0.12)
        XCTAssertEqual(pasteboard.clearCount, 1)
    }

    private func makePasteboard() throws -> NSPasteboard {
        let pasteboard = try XCTUnwrap(
            NSPasteboard(name: NSPasteboard.Name("test-\(UUID().uuidString)"))
        )
        pasteboards.append(pasteboard)
        return pasteboard
    }

    private func wait(for seconds: TimeInterval) {
        let expectation = expectation(description: "Wait \(seconds)s")
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: seconds + 1)
    }
}

final class TestKeyPasteboard: KeyPasteboard {
    private let writeSucceeds: Bool
    private let replacedDuringWrite: Bool
    private(set) var changeCount = 0
    private(set) var clearCount = 0

    init(writeSucceeds: Bool, replacedDuringWrite: Bool = false) {
        self.writeSucceeds = writeSucceeds
        self.replacedDuringWrite = replacedDuringWrite
    }

    func clearContents() -> Int {
        clearCount += 1
        changeCount += 1
        return changeCount
    }

    func setString(_ string: String, forType type: NSPasteboard.PasteboardType) -> Bool {
        if replacedDuringWrite {
            changeCount += 1
        }
        return writeSucceeds
    }
}
