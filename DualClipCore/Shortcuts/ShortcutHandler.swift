import AppKit
import KeyboardShortcuts

final class ShortcutHandler: ObservableObject {
    let queue: ClipboardQueue
    @Published private(set) var confirmation: SlotIdentifier?
    private var reset: DispatchWorkItem?

    init(clipboardManager manager: ClipboardManager) {
        queue = ClipboardQueue(manager: manager)
        queue.report = { [weak manager] failure in
            guard let manager else { return }
            manager.failure = failure
            if let failure { manager.announce(manager.failureMessage(failure)) }
        }
        queue.copied = { [weak self] slot in
            guard let self, UserDefaults.standard.object(forKey: "copyFeedback") as? Bool != false else { return }
            self.confirmation = slot
            self.reset?.cancel()
            let reset = DispatchWorkItem { [weak self] in self?.confirmation = nil }
            self.reset = reset
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.85, execute: reset)
            if NSWorkspace.shared.isVoiceOverEnabled {
                NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                    userInfo: [.announcement: NSLocalizedString("Copied", comment: "") + " " + slot.rawValue,
                               .priority: NSAccessibilityPriorityLevel.medium.rawValue])
            }
        }
        for id in SlotIdentifier.allCases.dropFirst() {
            let pair = id.shortcuts
            KeyboardShortcuts.onKeyUp(for: pair.copy) { [weak self, weak manager] in
                guard self?.enabled.contains(pair.copy) == true else { return }
                if manager?.intercept(.copy, id) == false { self?.queue.enqueue(.copy, id) }
            }
            KeyboardShortcuts.onKeyUp(for: pair.paste) { [weak self, weak manager] in
                guard self?.enabled.contains(pair.paste) == true else { return }
                if manager?.intercept(.paste, id) == false { self?.queue.enqueue(.paste, id) }
            }
        }
        manager.refreshShortcuts = { [weak self, weak manager] in
            guard let self, let manager else { return }
            let plan = ShortcutPlan(slots: manager.visibleSlots)
            self.enabled = Set(plan.enabled)
            KeyboardShortcuts.disable(plan.unregister)
            // Editing or clearing a duplicate unregisters its former key
            // globally. Re-enable the owner even if its binding didn't change.
            KeyboardShortcuts.enable(plan.enabled)
            manager.shortcutBlocks = plan.blocked
        }
        manager.refreshShortcuts?()
    }

    private var enabled = Set<KeyboardShortcuts.Name>()
}
