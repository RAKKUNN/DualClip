import AppKit
import XCTest
@testable import DualClipCore

final class ClipboardQueueTests: XCTestCase {
    private var board: NSPasteboard!
    private var manager: ClipboardManager!
    private var queue: ClipboardQueue!
    private var completions: [() -> Void] = []
    private var values: [String] = []
    private var pid: pid_t? = 1
    private var suite = UUID().uuidString

    override func setUp() {
        board = .withUniqueName()
        write("original")
        manager = ClipboardManager(pasteboard: board, startPolling: false,
                                   defaults: UserDefaults(suiteName: suite)!)
        manager.slotB.store("B")
        manager.slotC.store("C")
        queue = ClipboardQueue(manager: manager, target: { [unowned self] in pid },
            send: { [unowned self] action in
                if action == .copy { write("selection") }
                else { values.append(board.string(forType: .string) ?? "missing") }
                return true
            }, delay: { [unowned self] in completions.append($0) })
        queue.failed = { XCTFail("Unexpected clipboard failure") }
    }

    override func tearDown() {
        queue.stop()
        board.releaseGlobally()
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    private func write(_ text: String) {
        board.clearContents()
        board.setString(text, forType: .string)
    }

    private func advance() {
        guard !completions.isEmpty else { return XCTFail("No pending paste") }
        completions.removeFirst()()
    }

    func testInterleavedShortcuts() {
        queue.enqueue(.paste, .B)
        queue.enqueue(.paste, .C)
        queue.enqueue(.copy, .B)
        queue.enqueue(.paste, .B)
        XCTAssertEqual(values, ["B"])
        advance()
        advance()
        advance()
        XCTAssertEqual(values, ["B", "C", "selection"])
        XCTAssertEqual(board.string(forType: .string), "original")
        XCTAssertFalse(manager.isPollingPaused)
    }

    func testEmptyRestoreAndExternalClear() {
        board.clearContents()
        manager.checkForChanges()
        XCTAssertTrue(manager.slotA.isEmpty)
        queue.enqueue(.paste, .B)
        advance()
        XCTAssertNil(board.string(forType: .string))
        queue.enqueue(.copy, .C)
        XCTAssertEqual(manager.slotC.textContent, "selection")
        XCTAssertTrue(manager.slotA.isEmpty)
    }

    func testNewExternalCopySurvivesQueuedPastes() {
        queue.enqueue(.paste, .B)
        queue.enqueue(.paste, .C)
        write("external")
        advance()
        advance()
        XCTAssertEqual(board.string(forType: .string), "external")
        XCTAssertEqual(manager.slotA.textContent, "external")
    }

    func testFocusChangeOrRevocationCancelsQueuedKeys() {
        queue.enqueue(.paste, .B)
        queue.enqueue(.paste, .C)
        pid = 2
        advance()
        pid = nil
        queue.enqueue(.copy, .B)
        XCTAssertEqual(values, ["B"])
        XCTAssertEqual(manager.slotB.textContent, "B")
    }

    func testQuitRestoresAndDropsBacklog() {
        queue.enqueue(.paste, .B)
        queue.enqueue(.paste, .C)
        queue.stop()
        advance()
        XCTAssertEqual(board.string(forType: .string), "original")
        XCTAssertEqual(values, ["B"])
    }

    func testFailedWriteAfterClearNeverSendsPaste() {
        let q = ClipboardQueue(manager: manager, write: { [unowned self] _ in
            board.clearContents()
            return false
        }, target: { 1 }, send: { _ in XCTFail("Unexpected keystroke"); return true })
        var errors = 0
        q.failed = { errors += 1 }
        q.enqueue(.paste, .C)
        XCTAssertEqual(errors, 1)
        XCTAssertEqual(board.string(forType: .string), "original")
        XCTAssertFalse(manager.isPollingPaused)
    }

    func testSendFailureRestores() {
        let failed = ClipboardQueue(manager: manager, target: { 1 }, send: { _ in false })
        var count = 0
        failed.failed = { count += 1 }
        failed.enqueue(.paste, .C)
        XCTAssertEqual(count, 1)
        XCTAssertEqual(board.string(forType: .string), "original")
        XCTAssertFalse(manager.isPollingPaused)
    }

    func testOptionalSlotsPersistNamesOnly() {
        XCTAssertEqual(manager.visibleSlots, [.A, .B, .C])
        manager.setExtraSlots(2)
        manager.rename(.E, "Source")
        queue.enqueue(.copy, .E)
        let next = ClipboardManager(pasteboard: board, startPolling: false,
                                    defaults: UserDefaults(suiteName: suite)!)
        XCTAssertEqual(next.name(.E), "Source")
        XCTAssertTrue(next.slot(for: .E).isEmpty)
        manager.setExtraSlots(0)
        XCTAssertTrue(manager.slot(for: .E).isEmpty)
    }

    func testCopyTimeoutPreservesSlotAndAvoidsRewrite() {
        let q = ClipboardQueue(manager: manager, target: { 1 }, send: { _ in true })
        let count = board.changeCount
        q.enqueue(.copy, .C)
        let idle = expectation(description: "timeout")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) { idle.fulfill() }
        wait(for: [idle], timeout: 2)
        XCTAssertFalse(manager.isPollingPaused)
        XCTAssertEqual(manager.slotC.textContent, "C")
        XCTAssertEqual(board.changeCount, count)
    }

    func testHidingSlotsOnlyWarnsForContentBeingRemoved() {
        manager.setExtraSlots(2)
        XCTAssertFalse(manager.wouldClearContent(0))
        manager.slot(for: .D).store("keep")
        XCTAssertFalse(manager.wouldClearContent(1))
        XCTAssertTrue(manager.wouldClearContent(0))
        manager.slot(for: .E).store("also keep")
        XCTAssertTrue(manager.wouldClearContent(1))
        XCTAssertFalse(manager.wouldClearContent(2))
    }

    func testStoppedQueueCannotBeRestartedByDelayedInput() {
        queue.stop()
        queue.enqueue(.paste, .B)
        XCTAssertTrue(values.isEmpty)
        XCTAssertFalse(manager.isPollingPaused)
    }

    func testClipboardLoad() {
        let seconds = Double(ProcessInfo.processInfo.environment["DUALCLIP_SOAK_SECONDS"] ?? "") ?? 0
        let start = ProcessInfo.processInfo.systemUptime
        let cpu = clock()
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        let initial = usage.ru_maxrss
        var iterations = 0
        repeat {
            autoreleasepool {
                queue.enqueue(.paste, .B)
                queue.enqueue(.paste, .C)
                advance()
                advance()
                XCTAssertEqual(values, ["B", "C"])
                values.removeAll()
                XCTAssertEqual(board.string(forType: .string), "original")
                XCTAssertFalse(manager.isPollingPaused)
            }
            iterations += 1
            if seconds > 0 { Thread.sleep(forTimeInterval: 0.02) }
        } while iterations < 100 || ProcessInfo.processInfo.systemUptime - start < seconds
        getrusage(RUSAGE_SELF, &usage)
        let growth = usage.ru_maxrss - initial
        let elapsedCPU = Double(clock() - cpu) / Double(CLOCKS_PER_SEC)
        print("pastes=\(iterations * 2) cpuSeconds=\(elapsedCPU) peakGrowthBytes=\(growth)")
        XCTAssertLessThan(growth, 64 * 1024 * 1024)
        XCTAssertLessThan(elapsedCPU / Double(iterations), 0.02)
    }
}
