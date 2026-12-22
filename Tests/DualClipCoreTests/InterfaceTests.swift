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
            for (key, value) in english {
                for format in ["%@", "%d", "%lld"] {
                    XCTAssertEqual(value.components(separatedBy: format).count,
                                   strings[key]?.components(separatedBy: format).count)
                }
            }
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

    func testDiagnosisAndPrivateLabels() throws {
        let b = NSPasteboard.withUniqueName()
        defer { b.releaseGlobally() }
        let m = ClipboardManager(pasteboard: b, startPolling: false)
        m.slotB.store("PRIVATE_BODY")
        XCTAssertFalse(m.accessibleSlot(.B).contains("PRIVATE_BODY"))
        m.startDiagnosis()
        let token = try XCTUnwrap(m.diagnosisToken)
        XCTAssertTrue(m.intercept(.copy,.B))
        XCTAssertFalse(m.intercept(.paste,.B))
        let text = m.diagnosis
        m.expireDiagnosis(token)
        XCTAssertEqual(m.diagnosis,text)
        m.startDiagnosis()
        m.expireDiagnosis(try XCTUnwrap(m.diagnosisToken))
        XCTAssertNotEqual(m.diagnosis,text)
        XCTAssertNil(m.diagnosisToken)
        for reason: ClipboardQueue.Failure in [.empty(.B),.unavailable,.busy,.timeout,.targetChanged,.io,.conflict,.restore] {
            XCTAssertFalse(m.failureMessage(reason).contains("PRIVATE_BODY"))
        }
    }

    @MainActor
    func testMenuAppearanceMatrix() {
        _ = NSApplication.shared
        let board = NSPasteboard.withUniqueName()
        let suite = UUID().uuidString
        defer {
            board.releaseGlobally()
            UserDefaults.standard.removePersistentDomain(forName: suite)
        }
        let manager = ClipboardManager(pasteboard: board, startPolling: false,
                                       defaults: UserDefaults(suiteName: suite)!)
        manager.setExtraSlots(2)
        manager.rename(.D, String(repeating: "가", count: 24))
        manager.failure = .restore
        for language in ["en","ko","ja","zh-Hans"] {
            for scheme: ColorScheme in [.light,.dark] {
                let view = NSHostingView(rootView: MenuBarView().environmentObject(manager)
                    .environment(\.locale, Locale(identifier: language)).environment(\.colorScheme, scheme))
                XCTAssertEqual(view.fittingSize.width,330,accuracy:1)
                XCTAssertLessThan(view.fittingSize.height,700)
            }
        }
    }

    @MainActor
    func testPreviewReplacementAndCancellation() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let slot = ClipboardSlot()
        let ready = expectation(description: "only current preview")
        ready.assertForOverFulfill = true
        slot.previewChanged = { ready.fulfill() }
        for width in [20, 80] {
            let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width,
                pixelsHigh: 40, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
            board.clearContents()
            board.setData(try XCTUnwrap(bitmap.representation(using: .png, properties: [:])), forType: .png)
            XCTAssertTrue(slot.store(from: board))
        }
        await fulfillment(of: [ready], timeout: 3)
        let size = try XCTUnwrap(slot.imageContent).size
        XCTAssertEqual(size.width, size.height * 2)
        XCTAssertTrue(slot.store(from: board))
        slot.secureWipe()
        await Task.yield()
        XCTAssertNil(slot.imageContent)
    }
}
