import AppKit
import KeyboardShortcuts

final class ShortcutHandler: ObservableObject {
    let queue: ClipboardQueue
    @Published private(set) var confirmation: SlotIdentifier?
    private var reset: DispatchWorkItem?

    init(clipboardManager manager: ClipboardManager) {
        queue = ClipboardQueue(manager: manager)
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
            KeyboardShortcuts.onKeyUp(for: id.shortcuts.copy) { [weak self] in self?.queue.enqueue(.copy, id) }
            KeyboardShortcuts.onKeyUp(for: id.shortcuts.paste) { [weak self] in self?.queue.enqueue(.paste, id) }
        }
        manager.onSlotsChanged = { [weak manager] in
            guard let manager else { return }
            for id in [SlotIdentifier.D, .E] {
                let keys = [id.shortcuts.copy, id.shortcuts.paste]
                if manager.visibleSlots.contains(id) { KeyboardShortcuts.enable(keys) }
                else { KeyboardShortcuts.disable(keys) }
            }
        }
        manager.onSlotsChanged?()
    }
}
