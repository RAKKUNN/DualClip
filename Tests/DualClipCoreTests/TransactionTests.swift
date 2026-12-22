import AppKit
import XCTest
@testable import DualClipCore

final class TransactionTests: XCTestCase {
    private let board = NSPasteboard.withUniqueName()
    private lazy var manager = ClipboardManager(pasteboard: board, startPolling: false)
    private func put(_ text: String) {
        board.clearContents()
        board.setString(text, forType: .string)
    }
    override func setUp() {
        put("original")
        manager.slotB.store("B")
    }
    override func tearDown() { board.releaseGlobally() }

    func testExternalChangesAndStaleCopyCallbacks() {
        for ms in [10,100,500,599,600,650] {
            var tick = 0.0
            var callback: ((Bool) -> Void)?
            let q = ClipboardQueue(manager: manager, target: { 1 }, send: { _ in true },
                selection: { _ in "selected" }, now: { tick }, wait: { _,_,done in callback = done })
            var reports = [ClipboardQueue.Failure?]()
            q.report = { reports.append($0) }
            q.enqueue(.copy, .B)
            tick = Double(ms)/1000
            let old = callback
            put("external-\(ms)")
            old?(ms < 600)
            q.enqueue(.copy, .B)
            old?(true)
            XCTAssertTrue(manager.isPollingPaused)
            callback?(false)
            XCTAssertEqual(reports, [ms < 600 ? .conflict : .timeout,.timeout])
            XCTAssertEqual(manager.slotB.textContent, "B")
            XCTAssertEqual(manager.slotA.textContent, "external-\(ms)")
            XCTAssertFalse(manager.isPollingPaused)
        }
    }

    func testContextExpiryAndDuplicateCompletion() {
        for i in 0..<100 {
            var context: ClipboardTarget? = ClipboardTarget(pid: 1, document: 1)
            var now = 0.0
            var done: (() -> Void)?
            var keys = 0
            let q = ClipboardQueue(manager: manager, send: { _ in keys += 1; return true },
                delay: { done = $0 }, context: { context }, now: { now })
            q.enqueue(.paste,.B)
            q.enqueue(.paste,.B)
            switch i % 4 {
            case 0: context?.document = 2
            case 1: now = 2.1
            case 2: context = nil
            default: context?.canQueue = false
            }
            done?()
            done?()
            XCTAssertEqual(keys,1)
            XCTAssertFalse(manager.isPollingPaused)
        }
    }

    func testRestoreFailureDropsBacklog() {
        var done: (() -> Void)?
        var keys = 0
        let q = ClipboardQueue(manager: manager, target: {1}, send: { _ in keys += 1; return true },
                               delay: { done = $0 }, restore: { _ in false })
        var failures = [ClipboardQueue.Failure]()
        q.failed = {}
        q.report = { if let error = $0 { failures.append(error) } }
        for _ in 0..<10 { q.enqueue(.paste,.B) }
        done?()
        XCTAssertEqual(failures,[.busy,.restore])
        XCTAssertEqual(keys,1)
        XCTAssertFalse(manager.isPollingPaused)
    }

    func testEmptySelectionAndMultiWrite() {
        var expected = ""
        let q = ClipboardQueue(manager: manager, target: {1}, send: { [self] _ in
            put("external"); put("selected"); return true
        }, selection: { _ in expected })
        q.enqueue(.copy,.B)
        XCTAssertEqual(board.string(forType:.string),"original")
        expected = "selected"
        q.enqueue(.copy,.B)
        XCTAssertEqual(board.string(forType:.string),"selected")
        XCTAssertEqual(manager.slotB.textContent,"B")
    }

    func testSeededSequences() {
        var state: UInt64 = 150
        var finish: (() -> Void)?
        var sends = 0
        var reports = 0
        let q = ClipboardQueue(manager: manager, target: {1}, send: { _ in sends += 1; return true },
                               delay: { finish = $0 })
        q.report = { _ in reports += 1 }
        var expected = "original"
        let count = Int(ProcessInfo.processInfo.environment["DC_ITERATIONS"] ?? "") ?? 100
        for i in 1...count {
            autoreleasepool {
                state = state &* 6364136223846793005 &+ 1
                let stale = finish
                q.enqueue(.paste,.B)
                if state & 32 != 0 { stale?() }
                if state & 128 != 0 { expected = "external-\(i)"; put(expected) }
                finish?()
                if state & 512 != 0 { finish?() }
                XCTAssertEqual(board.string(forType:.string),expected)
                XCTAssertEqual(sends,i)
                XCTAssertEqual(reports,i)
                XCTAssertFalse(manager.isPollingPaused)
            }
        }
    }

    func testOverlappingKeysSettleBeforeTemporaryWrite() {
        var busy = true
        var work: [() -> Void] = []
        var deliveries: [String] = []
        let q = ClipboardQueue(manager: manager, target: { 1 }, send: { [self] _ in
            deliveries.append(board.string(forType: .string) ?? "")
            return true
        }, delay: { $0() }, inputBusy: { busy }, schedule: { work.append($0) })
        manager.slotC.store("C")
        q.enqueue(.paste, .B)
        q.enqueue(.paste, .C)
        work.removeFirst()()
        XCTAssertEqual(board.string(forType: .string), "original")
        XCTAssertTrue(deliveries.isEmpty)
        busy = false
        while !work.isEmpty { work.removeFirst()() }
        XCTAssertEqual(deliveries, ["B", "C"])
        XCTAssertEqual(board.string(forType: .string), "original")
    }

    func testPromisedContentsArriveAfterOwnershipChange() throws {
        var retry: (() -> Void)?
        var keys = 0
        let q = ClipboardQueue(manager: manager, target: { 1 }, send: { [self] _ in
            keys += 1
            board.clearContents()
            return true
        }, selection: { _ in "late" }, schedule: { retry = $0 })
        q.enqueue(.copy, .B)
        XCTAssertTrue(board.setString("late", forType: .string))
        try XCTUnwrap(retry)()
        XCTAssertEqual(keys, 1)
        XCTAssertEqual(manager.slotB.textContent, "late")
        XCTAssertEqual(board.string(forType: .string), "original")
    }

    func testRestoreChecksActualBytes() throws {
        let tx = try XCTUnwrap(ClipboardTransaction(board))
        XCTAssertTrue(tx.install { manager.writeSlotToSystemClipboard(.B) })
        XCTAssertFalse(tx.restore { _ in put("wrong"); return true })
        XCTAssertNil(tx.restoredBaseline)
    }
}
