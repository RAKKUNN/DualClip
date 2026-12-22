import AppKit

/// Main-queue FIFO. A queued keystroke must still target the original application.
final class ClipboardQueue {
    enum Action { case copy, paste }
    private struct Request {
        let action: Action
        let slot: SlotIdentifier
        let target: pid_t
    }
    private let manager: ClipboardManager
    private let write: (SlotIdentifier) -> Bool
    private let target: () -> pid_t?
    private let send: (Action) -> Bool
    private let delay: (@escaping () -> Void) -> Void
    private var pending: [Request] = []
    private var active = false
    private var stopped = false
    private var restore: (() -> Void)?
    var copied: ((SlotIdentifier) -> Void)?
    var failed: () -> Void = { NSSound.beep() }

    init(manager: ClipboardManager,
         write: ((SlotIdentifier) -> Bool)? = nil,
         target: @escaping () -> pid_t? = {
             let access = AccessibilityService.shared
             guard access.isAccessibilityGranted(), !access.isSecureInputActive() else { return nil }
             return NSWorkspace.shared.frontmostApplication?.processIdentifier
         },
         send: @escaping (Action) -> Bool = AtomicPasteService.shared.send,
         delay: @escaping (@escaping () -> Void) -> Void = { finish in
             let ms = AtomicPasteService.shared.restoreDelayMs
             DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(ms), execute: finish)
         }) {
        self.manager = manager
        self.write = write ?? manager.writeSlotToSystemClipboard
        self.target = target
        self.send = send
        self.delay = delay
    }

    func enqueue(_ action: Action, _ slot: SlotIdentifier) {
        guard !stopped, slot != .A, let pid = target(), manager.visibleSlots.contains(slot) else { return }
        guard pending.count < 8 else { failed(); return }
        pending.append(Request(action: action, slot: slot, target: pid))
        drain()
    }

    private func drain() {
        guard !active, !pending.isEmpty else { return }
        let request = pending.removeFirst()
        let id = request.slot
        guard manager.visibleSlots.contains(id), target() == request.target,
              request.action == .copy || manager.hasContent(for: id) else {
            drain()
            return
        }
        let board = manager.pasteboard
        let baseline = board.changeCount
        let backup = ClipboardSlot()
        guard backup.store(from: board, preview: false), board.changeCount == baseline,
              target() == request.target else {
            failed()
            drain()
            return
        }
        active = true
        manager.pausePolling()
        switch request.action {
        case .paste:
            let success = write(id)
            let owned = board.changeCount
            restore = { [weak self] in
                guard let self, board.changeCount == owned, owned != baseline else { return }
                if !success && board.pasteboardItems?.isEmpty == false { return }
                if !self.manager.restoreSystemClipboard(backup) { self.failed() }
            }
            guard success, owned != baseline, target() == request.target,
                  board.changeCount == owned, send(.paste) else {
                failed()
                finish()
                return
            }
            delay { [weak self] in self?.finish() }
        case .copy:
            guard send(.copy) else {
                failed()
                finish()
                return
            }
            PasteboardWaiter.waitForChange(on: board, from: baseline) { [weak self] changed in
                guard let self, self.active else { return }
                defer { self.finish() }
                let observed = board.changeCount
                guard changed, self.target() == request.target,
                      self.manager.visibleSlots.contains(id),
                      board.pasteboardItems?.isEmpty == false else { return }
                let captured = ClipboardSlot()
                guard captured.store(from: board), !captured.isEmpty,
                      board.changeCount == observed else { return }
                self.manager.replace(id, with: captured)
                if board.changeCount == observed && !self.manager.restoreSystemClipboard(backup) {
                    self.failed()
                }
                self.copied?(id)
            }
        }
    }

    private func finish() {
        guard active else { return }
        restore?()
        restore = nil
        manager.resumePolling()
        active = false
        drain()
    }

    func stop() {
        stopped = true
        pending.removeAll()
        finish()
    }
}
