import AppKit
import Carbon.HIToolbox

/// Timing preferences and key delivery for ClipboardQueue.
final class AtomicPasteService {

    static let shared = AtomicPasteService()

    /// Key used to persist the user's restore-delay preference.
    static let restoreDelayDefaultsKey = "pasteRestoreDelayMs"

    static let defaultRestoreDelayMs = 200
    static let restoreDelayRangeMs = 100...500

    /// How long to leave slot content on the clipboard before putting the
    /// user's own content back.
    ///
    /// This one genuinely cannot be derived from `changeCount`: that only
    /// reports writes, and what we are waiting for here is the target app
    /// *reading* the pasteboard, which AppKit does not expose. So it stays a
    /// delay — but a longer default than before, and adjustable in Settings for
    /// apps that take their time.
    var restoreDelayMs: Int {
        let stored = UserDefaults.standard.integer(forKey: Self.restoreDelayDefaultsKey)
        guard stored != 0 else { return Self.defaultRestoreDelayMs }
        return min(max(stored, Self.restoreDelayRangeMs.lowerBound),
                   Self.restoreDelayRangeMs.upperBound)
    }

    private init() {}

    // MARK: - CGEvent Key Simulation

    func inputBusy() -> Bool {
        CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(kVK_ANSI_V)) ||
            CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(kVK_ANSI_C))
    }

    func send(_ action: ClipboardQueue.Action, to pid: pid_t) -> Bool {
        guard let source = CGEventSource(stateID: .privateState) else { return false }
        let code = CGKeyCode(action == .copy ? kVK_ANSI_C : kVK_ANSI_V)
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: false)
        else { return false }
        down.flags = .maskCommand
        up.flags = .maskCommand
        // A second global shortcut may already hold C or V while the queue drains.
        // Address the validated app directly to avoid reentering hotkey processing.
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
              AXIsProcessTrusted(), !IsSecureEventInputEnabled() else { return false }
        down.postToPid(pid)
        up.postToPid(pid)
        return true
    }
}
