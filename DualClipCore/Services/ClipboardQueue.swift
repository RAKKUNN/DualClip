import AppKit

final class ClipboardQueue {
    enum Action { case copy, paste }
    enum Failure: Equatable {
        case unavailable, targetChanged, busy, empty(SlotIdentifier), timeout, conflict, io, restore
    }
    private struct Request {
        let token = UUID()
        let action: Action
        let slot: SlotIdentifier
        let target: ClipboardTarget
        let expires: TimeInterval
    }
    typealias Wait = (NSPasteboard, Int, @escaping (Bool) -> Void) -> Void
    private let manager: ClipboardManager
    private let write: (SlotIdentifier) -> Bool
    private let restore: (ClipboardSlot) -> Bool
    private let target: () -> ClipboardTarget?
    private let selection: (ClipboardTarget) -> String?
    private let now: () -> TimeInterval
    private let send: (Action, pid_t) -> Bool
    private let delay: (@escaping () -> Void) -> Void
    private let wait: Wait
    private let inputBusy: (() -> Bool)?
    private let schedule: (@escaping () -> Void) -> Void
    private var settling: UUID?
    private var pending: [Request] = []
    private var active: (Request, ClipboardTransaction)?
    private var stopped = false
    var copied: ((SlotIdentifier) -> Void)?
    var failed: () -> Void = { NSSound.beep() }
    var report: ((Failure?) -> Void)?

    init(manager: ClipboardManager,
         write: ((SlotIdentifier) -> Bool)? = nil,
         target: (() -> pid_t?)? = nil,
         send: ((Action) -> Bool)? = nil,
         delay: @escaping (@escaping () -> Void) -> Void = { finish in
             let ms = AtomicPasteService.shared.restoreDelayMs
             DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(ms), execute: finish)
         },
         context: @escaping () -> ClipboardTarget? = ClipboardTarget.current,
         selection: @escaping (ClipboardTarget) -> String? = { $0.selection() },
         now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
         restore: ((ClipboardSlot) -> Bool)? = nil,
         inputBusy: (() -> Bool)? = nil,
         schedule: @escaping (@escaping () -> Void) -> Void = {
             DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(12), execute: $0)
         },
         wait: @escaping Wait = { PasteboardWaiter.waitForChange(on: $0, from: $1, completion: $2) }) {
        self.manager = manager
        self.write = write ?? manager.writeSlotToSystemClipboard
        self.restore = restore ?? manager.restoreSystemClipboard
        if let target { self.target = { target().map { ClipboardTarget(pid: $0) } } }
        else { self.target = context }
        self.selection = selection
        self.now = now
        self.send = { action, pid in send?(action) ?? AtomicPasteService.shared.send(action, to: pid) }
        self.delay = delay
        self.wait = wait
        self.schedule = schedule
        self.inputBusy = inputBusy ?? (send == nil ? AtomicPasteService.shared.inputBusy : nil)
    }

    func enqueue(_ action: Action, _ slot: SlotIdentifier) {
        guard !stopped, slot != .A, manager.visibleSlots.contains(slot) else { return }
        guard let context = target() else { report?(.unavailable); return }
        guard (active == nil && pending.isEmpty) || context.canQueue else { report?(.targetChanged); return }
        guard pending.count < 8 else { report?(.busy); failed(); return }
        pending.append(Request(action: action, slot: slot, target: context, expires: now() + 2))
        drain()
    }

    private func valid(_ request: Request) -> Bool {
        !stopped && manager.visibleSlots.contains(request.slot) &&
            target() == request.target && now() < request.expires
    }

    private func drain() {
        guard !stopped, active == nil, settling == nil, let first = pending.first else { return }
        // Carbon delivers shortcut releases while a subsequent key may already be down.
        // Let the event stream settle before touching the board, never replay a key.
        if let inputBusy {
            settling = first.token
            schedule { [weak self] in
                guard let self, self.settling == first.token, !self.stopped else { return }
                self.settling = nil
                if self.now() < first.expires && inputBusy() { self.drain() }
                else { self.begin() }
            }
        } else {
            begin()
        }
    }

    private func begin() {
        let request = pending.removeFirst()
        let id = request.slot
        guard valid(request) else { report?(.targetChanged); drain(); return }
        guard request.action == .copy || manager.hasContent(for: id) else {
            report?(.empty(id)); drain(); return
        }
        let board = manager.pasteboard
        guard let transaction = ClipboardTransaction(board) else {
            report?(.io); failed(); drain(); return
        }
        active = (request, transaction)
        manager.pausePolling()
        switch request.action {
        case .paste:
            guard transaction.install({ write(id) }) else { finish(request, .io); return }
            guard valid(request), transaction.unchanged else { finish(request, .targetChanged); return }
            guard send(.paste, request.target.pid) else { finish(request, .io); return }
            delay { [weak self] in self?.finish(request) }
        case .copy:
            let expected = selection(request.target)
            guard expected != "" else { finish(request, .timeout); return }
            guard valid(request), transaction.unchanged else { finish(request, .targetChanged); return }
            guard send(.copy, request.target.pid) else { finish(request, .io); return }
            wait(board, transaction.baseline) { [weak self] changed in
                guard let self, self.active?.0.token == request.token else { return }
                guard changed else { self.finish(request, .timeout); return }
                self.completeCopy(request, expected: expected, attemptsLeft: 5)
            }
        }
    }

    // A new owner can claim the pasteboard before its promised representations
    // are readable. Only retry the same generation. Never recopy or overwrite a rival.
    private func completeCopy(_ request: Request, expected: String?, attemptsLeft: Int) {
        guard let (current, transaction) = active, current.token == request.token else { return }
        guard valid(request) else { finish(request, .targetChanged); return }
        if let captured = transaction.capture(expected: expected, configure: manager.configurePreview) {
            manager.replace(request.slot, with: captured)
            finish(request)
        } else if attemptsLeft > 0 && transaction.awaitingData {
            schedule { [weak self] in
                self?.completeCopy(request, expected: expected, attemptsLeft: attemptsLeft - 1)
            }
        } else {
            finish(request, .conflict)
        }
    }

    private func finish(_ request: Request, _ failure: Failure? = nil) {
        guard let (current, transaction) = active, current.token == request.token else { return }
        let restored = transaction.restore(using: restore)
        if !restored { pending.removeAll() }
        manager.resumePolling(restoredBaseline: transaction.restoredBaseline)
        active = nil
        if !stopped {
            report?(restored ? failure : .restore)
            if !restored || failure == .io { failed() }
            if restored && failure == nil && request.action == .copy { copied?(request.slot) }
        }
        drain()
    }

    func stop() {
        stopped = true
        settling = nil
        pending.removeAll()
        if let request = active?.0 { finish(request) }
    }
}
