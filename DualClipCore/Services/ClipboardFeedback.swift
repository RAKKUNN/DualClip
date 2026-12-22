import AppKit
import KeyboardShortcuts

extension ClipboardManager {
    func binding(_ name: ShortcutPlan.Name) -> String {
        guard shortcutBlocks[name] == nil else { return NSLocalizedString("Inactive", comment: "") }
        return name.shortcut?.description ?? NSLocalizedString("Not set", comment: "")
    }

    func hint(_ id: SlotIdentifier) -> String {
        if id == .A { return NSLocalizedString("System clipboard (⌘C / ⌘V)", comment: "") }
        return NSLocalizedString("Copy", comment: "") + " " + binding(id.shortcuts.copy)
            + " / " + NSLocalizedString("Paste", comment: "") + " " + binding(id.shortcuts.paste)
    }

    func accessibleSlot(_ id: SlotIdentifier) -> String {
        let slot = slot(for: id)
        let type: String
        switch slot.contentType {
        case .image: type = "Image"
        case .fileURL: type = "File"
        case .text: type = "Text"
        case .rtf: type = "RTF"
        case nil: type = slot.isEmpty ? "(empty)" : "Data"
        }
        let title = names[id.rawValue]?.isEmpty == false ? id.rawValue + " " + name(id) : name(id)
        return [title, NSLocalizedString(type, comment: ""), hint(id)].joined(separator: ", ")
    }

    func failureMessage(_ failure: ClipboardQueue.Failure) -> String {
        let key: String
        switch failure {
        case .unavailable: key = "Check Accessibility access and leave secure input."
        case .targetChanged: key = "Target changed. Retry in the intended window."
        case .busy: key = "Queue full. Try again shortly."
        case .empty(let id):
            return String(format: NSLocalizedString("Copy to %@ first.", comment: ""), id.rawValue)
                + " " + binding(id.shortcuts.copy)
        case .timeout: key = "Copy unconfirmed. Check the selection. Previous slot kept."
        case .conflict: key = "Clipboard changed. Check its contents and retry."
        case .io: key = "Clipboard unavailable. Try again."
        case .restore: key = "Restore failed. Queue cleared. Check the clipboard."
        }
        return NSLocalizedString(key, comment: "")
    }

    func startDiagnosis() {
        let token = UUID()
        diagnosisToken = token
        diagnosis = NSLocalizedString("Press a configured shortcut within 5 seconds. No copy or paste.", comment: "")
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            self?.expireDiagnosis(token)
        }
    }

    func expireDiagnosis(_ token: UUID) {
        guard diagnosisToken == token else { return }
        diagnosisToken = nil
        diagnosis = NSLocalizedString("No input detected. Check the shortcut and retry.", comment: "")
        announce(diagnosis)
    }

    func intercept(_ action: ClipboardQueue.Action, _ id: SlotIdentifier) -> Bool {
        guard diagnosisToken != nil else { return false }
        diagnosisToken = nil
        diagnosis = NSLocalizedString("Detected", comment: "") + " · " + id.rawValue + " "
            + NSLocalizedString(action == .copy ? "Copy" : "Paste", comment: "")
        announce(diagnosis)
        return true
    }

    func announce(_ text: String) {
        guard NSWorkspace.shared.isVoiceOverEnabled else { return }
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
            userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
    }
}
