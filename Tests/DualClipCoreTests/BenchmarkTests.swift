import SwiftUI
import XCTest
@testable import DualClipCore

final class BenchmarkTests: XCTestCase {
    @MainActor
    func testBudget() async throws {
        guard ProcessInfo.processInfo.environment["DC_BENCH"] != nil else { return }
        _ = NSApplication.shared
        let b = NSPasteboard.withUniqueName()
        defer { b.releaseGlobally() }
        func footprint() -> UInt64 {
            var info = task_vm_info_data_t()
            var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / 4)
            let result = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                    task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
                }
            }
            XCTAssertEqual(result, KERN_SUCCESS)
            return info.phys_footprint
        }
        let m = ClipboardManager(pasteboard: b, startPolling: false)
        var times = [Double]()
        let now = { ProcessInfo.processInfo.systemUptime }
        for _ in 0..<101 {
            autoreleasepool {
                let start = now()
                let view = NSHostingView(rootView: MenuBarView().environmentObject(m))
                view.setFrameSize(view.fittingSize)
                view.layoutSubtreeIfNeeded()
                view.displayIfNeeded()
                times.append((now()-start)*1000)
            }
        }
        print("BENCH menu cold/p95 ms",times[0],times.dropFirst().sorted()[94])
        let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 3840,
            pixelsHigh: 2160, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        let tiff = try XCTUnwrap(bitmap.tiffRepresentation)
        let rtf = Data(("{\\rtf1 " + String(repeating: "a", count: 5*1024*1024) + "}").utf8)
        var base: UInt64 = 0
        var maxima = [String:Double]()
        for i in 0..<110 {
            autoreleasepool {
                for (type, data) in [(NSPasteboard.PasteboardType.png,png),(.tiff,tiff),(.rtf,rtf),(.fileURL,Data())] {
                    b.clearContents()
                    if type == .fileURL {
                        XCTAssertTrue(b.writeObjects((0..<100).map { NSURL(fileURLWithPath: "/tmp/dc-fixture-\($0)") }))
                    } else { XCTAssertTrue(b.setData(data, forType: type)) }
                    let start = now()
                    m.copyToSlot(.B)
                    maxima[type.rawValue] = max(maxima[type.rawValue] ?? 0, (now()-start)*1000)
                    if i < 10 {
                        XCTAssertTrue(m.slotB.write(to:b))
                        if type != .fileURL { XCTAssertEqual(b.data(forType:type),data) }
                        else { XCTAssertEqual(b.pasteboardItems?.count,100) }
                    }
                    m.clearSlot(.B)
                    b.clearContents()
                }
            }
            await Task.yield()
            if i == 9 { base = footprint() }
        }
        print("BENCH max capture ms", maxima)
        try await Task.sleep(nanoseconds: 60_000_000_000)
        print("BENCH growth MiB", (Double(footprint()) - Double(base))/1048576)
    }
}
