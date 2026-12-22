import AppKit
import XCTest

@testable import DualClipCore

/// Exercises the same manager for the entire run. No global keys, general pasteboard or forced sleep.
final class EnduranceTests: XCTestCase {
  @MainActor
  func testExtendedSession() async throws {
    guard let duration = Double(ProcessInfo.processInfo.environment["DC_SESSION_SECONDS"] ?? ""),
      duration > 0
    else { return }
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let manager = ClipboardManager(pasteboard: board)
    let data = Data(("{\\rtf1 " + String(repeating: "x", count: 5 * 1024 * 1024) + "}").utf8)
    var pending: (() -> Void)?
    let queue = ClipboardQueue(
      manager: manager, target: { 1 },
      send: { action in
        if action == .copy {
          board.clearContents()
          return board.setData(data, forType: .rtf)
        }
        return board.data(forType: .rtf) == data
      }, delay: { pending = $0 })
    queue.failed = { XCTFail("transfer failed") }
    defer { queue.stop() }
    let start = ProcessInfo.processInfo.systemUptime
    var cycle = 0
    repeat {
      try autoreleasepool {
        board.clearContents()
        XCTAssertTrue(board.setString("base", forType: .string))
        queue.enqueue(.copy, .B)
        queue.enqueue(.paste, .B)
        try XCTUnwrap(pending)()
        pending = nil
        XCTAssertEqual(board.string(forType: .string), "base")
        XCTAssertFalse(manager.isPollingPaused)
        manager.clearAllSlots()
      }
      cycle += 1
      let elapsed = ProcessInfo.processInfo.systemUptime - start
      var info = task_vm_info_data_t()
      var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / 4)
      let result = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
          task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
      }
      XCTAssertEqual(result, KERN_SUCCESS)
      let line = "cycle=\(cycle) uptime=\(Int(elapsed)) bytes=\(info.phys_footprint)\n"
      FileHandle.standardOutput.write(Data(line.utf8))
      try await Task.sleep(nanoseconds: UInt64(max(0, min(60, duration - elapsed)) * 1e9))
    } while ProcessInfo.processInfo.systemUptime - start < duration
  }
}
