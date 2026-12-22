import AppKit
import XCTest
@testable import DualClipCore

final class TransferMatrixTests: XCTestCase {
    private let board = NSPasteboard.withUniqueName()
    private let suite = UUID().uuidString
    private lazy var manager = ClipboardManager(
        pasteboard: board, startPolling: false, defaults: UserDefaults(suiteName: suite)!
    )

    override func setUp() {
        put("original")
        manager.slotB.store("B")
    }

    override func tearDown() {
        board.releaseGlobally()
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    private func put(_ value: String) {
        board.clearContents()
        XCTAssertTrue(board.setString(value, forType: .string))
    }

    func testBinaryCopyPasteRestore() throws {
        let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 320,
            pixelsHigh: 240, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        let rtf = Data("{\\rtf1\\ansi Styled \\b text}".utf8)
        for (type, bytes) in [(NSPasteboard.PasteboardType.png, png), (.rtf, rtf)] {
            var sent = 0
            let queue = ClipboardQueue(manager: manager, target: { 1 }, send: { [self] action in
                sent += 1
                if action == .copy {
                    board.clearContents()
                    return board.setData(bytes, forType: type)
                }
                XCTAssertEqual(board.data(forType: type), bytes)
                return true
            }, delay: { $0() })
            queue.failed = { XCTFail("transfer failed") }
            for _ in 0..<10 {
                queue.enqueue(.copy, .B)
                XCTAssertEqual(board.string(forType: .string), "original")
                queue.enqueue(.paste, .B)
                XCTAssertEqual(board.string(forType: .string), "original")
                XCTAssertEqual(manager.slotA.textContent, "original")
            }
            XCTAssertEqual(sent, 20)
        }
    }

    func testExternalWritesWithRealWaiter() {
        for ms in [10, 100, 500, 650] {
            let queue = ClipboardQueue(manager: manager, target: { 1 }, send: { _ in true },
                                       selection: { _ in "selection" })
            let complete = expectation(description: "request")
            let write = expectation(description: "external write")
            queue.report = { result in
                XCTAssertEqual(result, ms > 600 ? .timeout : .conflict)
                complete.fulfill()
            }
            queue.enqueue(.copy, .B)
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(ms)) { [self] in
                put("external-\(ms)")
                write.fulfill()
            }
            wait(for: [complete, write], timeout: 3)
            manager.checkForChanges()
            XCTAssertEqual(manager.slotB.textContent, "B")
            XCTAssertEqual(manager.slotA.textContent, "external-\(ms)")
            XCTAssertFalse(manager.isPollingPaused)
        }
    }

    func testFocusLostAfterInstallRestoresWithoutSending() {
        var pid: pid_t? = 1
        let queue = ClipboardQueue(manager: manager, write: { [self] id in
            pid = nil
            return manager.writeSlotToSystemClipboard(id)
        }, target: { pid }, send: { _ in XCTFail("unexpected key"); return true })
        queue.enqueue(.paste, .B)
        XCTAssertFalse(manager.isPollingPaused)
        XCTAssertEqual(board.string(forType: .string), "original")
    }

    func testHiddenSlotAndLateCallbackAfterStop() {
        var complete: ((Bool) -> Void)?
        manager.setExtraSlots(1)
        let queue = ClipboardQueue(manager: manager, target: { 1 }, send: { _ in true },
                                   wait: { _, _, done in complete = done })
        queue.enqueue(.copy, .D)
        manager.setExtraSlots(0)
        put("external")
        complete?(true)
        XCTAssertFalse(manager.hasContent(for: .D))
        queue.enqueue(.copy, .B)
        queue.stop()
        put("later")
        complete?(true)
        XCTAssertFalse(manager.isPollingPaused)
        XCTAssertEqual(board.string(forType: .string), "later")
        XCTAssertEqual(manager.slotB.textContent, "B")
    }

    func testNoIdentityCannotQueue() {
        var count = 0
        var finish: (() -> Void)?
        let q = ClipboardQueue(manager: manager, send: { _ in count += 1; return true },
                               delay: { finish = $0 }, context: { ClipboardTarget(pid: 1, canQueue: false) })
        q.enqueue(.paste, .B)
        q.enqueue(.paste, .B)
        finish?()
        XCTAssertEqual(count, 1)
        XCTAssertFalse(manager.isPollingPaused)
    }
}
