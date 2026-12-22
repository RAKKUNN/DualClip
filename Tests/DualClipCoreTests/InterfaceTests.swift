import SwiftUI
import XCTest
@testable import DualClipCore

final class InterfaceTests: XCTestCase {
    @MainActor
    func testMenuAndSettingsWithOptionalSlots() async throws {
        _ = NSApplication.shared
        let board = NSPasteboard.withUniqueName()
        let suite = UUID().uuidString
        defer {
            board.releaseGlobally()
            UserDefaults.standard.removePersistentDomain(forName: suite)
        }
        let manager = ClipboardManager(pasteboard: board, startPolling: false,
                                       defaults: UserDefaults(suiteName: suite)!)
        let menu = NSHostingView(rootView: MenuBarView().environmentObject(manager))
        let initial = menu.fittingSize
        XCTAssertEqual(initial.width, 330, accuracy: 1)
        manager.setExtraSlots(2)
        manager.rename(.E, "한국어 · 日本語 · 中文")
        board.setString("Example", forType: .string)
        manager.copyToSlot(.E)
        await Task.yield()
        let expanded = menu.fittingSize
        XCTAssertGreaterThan(expanded.height, initial.height)
        XCTAssertEqual(expanded.width, initial.width, accuracy: 1)
        let settings = NSHostingView(rootView: SettingsView().environmentObject(manager))
        XCTAssertEqual(settings.fittingSize, NSSize(width: 500, height: 460))
        manager.clearAllSlots()
        manager.setExtraSlots(0)
        await Task.yield()
        XCTAssertEqual(menu.fittingSize, initial)
    }

    func testLocalizedResourcesMatchEnglish() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Resources")
        func load(_ locale: String) throws -> [String: String] {
            let url = root.appendingPathComponent(locale + ".lproj/Localizable.strings")
            return try XCTUnwrap(NSDictionary(contentsOf: url) as? [String: String])
        }
        let english = try load("en")
        for locale in ["ko", "ja", "zh-Hans"] {
            let strings = try load(locale)
            XCTAssertEqual(Set(english.keys), Set(strings.keys))
            XCTAssertTrue(strings.values.allSatisfy { !$0.isEmpty })
            XCTAssertTrue(strings["%d files"]?.contains("%d") == true)
        }
    }

    func testLargeImageRoundTripKeepsOnlyThumbnailForDisplay() throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 3840,
            pixelsHigh: 2160, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        let bytes = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        board.setData(bytes, forType: .png)
        let slot = ClipboardSlot()
        XCTAssertTrue(slot.store(from: board))
        let preview = try XCTUnwrap(slot.imageContent)
        XCTAssertLessThanOrEqual(preview.size.width, 96)
        XCTAssertGreaterThan(preview.size.height, 0)
        XCTAssertTrue(slot.write(to: board))
        XCTAssertEqual(board.data(forType: .png), bytes)
    }
}
