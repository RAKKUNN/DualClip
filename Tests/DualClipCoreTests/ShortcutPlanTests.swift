import XCTest
@testable import DualClipCore

final class ShortcutPlanTests: XCTestCase {
    private let key = ShortcutPlan.Key(.c, modifiers: [.option, .command])
    private let basic: [SlotIdentifier] = [.A, .B, .C]

    func testHiddenSlotCannotUnregisterVisibleShortcut() {
        let hidden = SlotIdentifier.D.shortcuts.copy
        let bindings: [ShortcutPlan.Name: ShortcutPlan.Key] = [.copyB: key, hidden: key]
        let plan = ShortcutPlan(slots: basic) { bindings[$0] }
        XCTAssertEqual(plan.enabled, [.copyB])
        XCTAssertTrue(plan.blocked.isEmpty)
        XCTAssertTrue(plan.unregister.isEmpty)
    }

    func testVisibleDuplicateHasExactlyOneOwner() {
        let d = SlotIdentifier.D.shortcuts.copy
        var bindings: [ShortcutPlan.Name: ShortcutPlan.Key] = [.copyB: key, d: key, .pasteC: key]
        var plan = ShortcutPlan(slots: basic + [.D]) { bindings[$0] }
        XCTAssertEqual(plan.enabled, [.copyB])
        XCTAssertEqual(plan.blocked[d], .duplicate(.copyB))
        XCTAssertEqual(plan.blocked[.pasteC], .duplicate(.copyB))
        bindings[.copyB] = nil
        plan = ShortcutPlan(slots: basic + [.D]) { bindings[$0] }
        XCTAssertEqual(plan.enabled, [.pasteC])
        XCTAssertEqual(plan.blocked[d], .duplicate(.pasteC))
    }

    func testHiddenUniqueKeyUnregisteredUntilVisible() {
        let d = SlotIdentifier.D.shortcuts.paste
        let hidden = ShortcutPlan(slots: basic) { $0 == d ? key : nil }
        XCTAssertEqual(hidden.unregister, [d])
        XCTAssertTrue(hidden.enabled.isEmpty)
        let shown = ShortcutPlan(slots: basic + [.D]) { $0 == d ? key : nil }
        XCTAssertEqual(shown.enabled, [d])
        XCTAssertTrue(shown.unregister.isEmpty)
    }

    func testSystemKeysCannotTriggerRecursiveActions() {
        let bindings: [ShortcutPlan.Name: ShortcutPlan.Key] = [
            .copyB: .init(.v, modifiers: .command), .pasteC: .init(.c, modifiers: .command)
        ]
        let plan = ShortcutPlan(slots: basic) { bindings[$0] }
        XCTAssertTrue(plan.enabled.isEmpty)
        XCTAssertEqual(plan.blocked, [.copyB: .system, .pasteC: .system])
        XCTAssertEqual(plan.unregister, [.copyB, .pasteC])
    }
}
