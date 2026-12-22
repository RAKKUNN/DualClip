import AppKit
import Combine

/// Manages clipboard polling and slot storage.
/// Polls NSPasteboard every 0.5 seconds to detect system clipboard changes.
final class ClipboardManager: ObservableObject {

    @Published var slotA = ClipboardSlot()
    @Published var slotB = ClipboardSlot()
    @Published var slotC = ClipboardSlot()
    private var slotD = ClipboardSlot()
    private var slotE = ClipboardSlot()
    @Published private(set) var extraSlots: Int
    @Published private(set) var names: [String: String]
    private let defaults: UserDefaults
    var visibleSlots: [SlotIdentifier] { Array(SlotIdentifier.allCases.prefix(3 + extraSlots)) }
    @Published var shortcutBlocks: [ShortcutPlan.Name: ShortcutPlan.Block] = [:]
    @Published var failure: ClipboardQueue.Failure?
    @Published var settingsTab = 0
    @Published var diagnosis = ""
    var diagnosisToken: UUID?
    var refreshShortcuts: (() -> Void)?

    func wouldClearContent(_ count: Int) -> Bool {
        visibleSlots.dropFirst(3 + min(2, max(0, count))).contains { hasContent(for: $0) }
    }

    func setExtraSlots(_ count: Int) {
        extraSlots = min(2, max(0, count))
        defaults.set(extraSlots, forKey: "extraSlots")
        for id in SlotIdentifier.allCases where !visibleSlots.contains(id) {
            slot(for: id).secureWipe()
        }
        refreshShortcuts?()
    }

    func rename(_ id: SlotIdentifier, _ value: String) {
        names[id.rawValue] = String(value.prefix(24))
        defaults.set(names, forKey: "slotNames")
    }

    func name(_ id: SlotIdentifier) -> String {
        let custom = names[id.rawValue]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return custom.isEmpty ? NSLocalizedString("Slot", comment: "") + " " + id.rawValue : custom
    }

    func wipe() {
        for id in SlotIdentifier.allCases { slot(for: id).secureWipe() }
    }

    /// The pasteboard this manager observes. Injectable so tests can run against
    /// a private `NSPasteboard.withUniqueName()` instead of the user's clipboard.
    let pasteboard: NSPasteboard

    private var mirroredCount: Int?
    private var lastChangeCount: Int
    private var pollingTimer: DispatchSourceTimer?

    /// `changeCount` as of our own most recent write.
    ///
    /// Replaces a "skip the next N changes" counter, which assumed one write
    /// bumps `changeCount` by exactly one. That increment is not contractual —
    /// `clearContents()` and `writeObjects(_:)` are separate operations and the
    /// count can drift between macOS versions. Worse, an over-count would
    /// swallow the *next* genuine change, so a copy made right after a paste
    /// never reached Slot A. Recording the observed value instead makes the
    /// check exact.
    private var ownedChangeCount: Int?

    /// When true, polling is suspended (used during copy/paste operations).
    private(set) var isPollingPaused = false

    /// Current `changeCount`, for callers that need a baseline before writing.
    var currentChangeCount: Int { pasteboard.changeCount }

    /// - Parameters:
    ///   - pasteboard: Pasteboard to observe. Defaults to the system clipboard.
    ///   - startPolling: Pass `false` in tests to drive `checkForChanges()` manually.
    init(pasteboard: NSPasteboard = .general, startPolling autoStart: Bool = true, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        extraSlots = min(2, max(0, defaults.integer(forKey: "extraSlots")))
        names = defaults.dictionary(forKey: "slotNames") as? [String: String] ?? [:]
        self.pasteboard = pasteboard
        lastChangeCount = pasteboard.changeCount
        for id in SlotIdentifier.allCases { configurePreview(slot(for: id)) }
        syncSlotA()
        if autoStart { startPolling() }
    }

    deinit {
        stopPolling()
    }

    // MARK: - Polling

    private func startPolling() {
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now(), repeating: .milliseconds(500))
        timer.setEventHandler { [weak self] in
            self?.checkForChanges()
        }
        timer.resume()
        pollingTimer = timer
    }

    private func stopPolling() {
        pollingTimer?.cancel()
        pollingTimer = nil
    }

    /// Internal rather than private so tests can drive a single poll tick
    /// deterministically instead of waiting on the timer.
    func checkForChanges() {
        let currentCount = pasteboard.changeCount
        guard currentCount != lastChangeCount else { return }
        lastChangeCount = currentCount

        // Our own write, not the user copying something.
        if currentCount == ownedChangeCount { return }

        if isPollingPaused { return }

        syncSlotA()
    }

    /// Temporarily pause polling during multi-step clipboard operations.
    func pausePolling() {
        isPollingPaused = true
    }

    /// Resume polling and resync Slot A with current clipboard.
    func resumePolling(restoredBaseline: Int? = nil) {
        let current = pasteboard.changeCount
        if let restoredBaseline, mirroredCount == restoredBaseline, ownedChangeCount == current {
            mirroredCount = ownedChangeCount
        }
        isPollingPaused = false
        ownedChangeCount = nil
        lastChangeCount = current
        syncSlotA()
    }

    /// Sync Slot A with the current system clipboard content (all types).
    private func syncSlotA() {
        guard mirroredCount != lastChangeCount else { return }
        if slotA.store(from: pasteboard) {
            mirroredCount = lastChangeCount
        } else {
            lastChangeCount = -1
            mirroredCount = nil
        }
        objectWillChange.send()
    }

    // MARK: - Slot Operations

    /// Copy current system clipboard content into the specified slot (all types).
    func copyToSlot(_ identifier: SlotIdentifier) {
        guard pasteboard.pasteboardItems?.isEmpty == false else { return }
        slot(for: identifier).store(from: pasteboard)
        objectWillChange.send()
    }

    /// Check if a slot has content available for pasting.
    func hasContent(for identifier: SlotIdentifier) -> Bool {
        !slot(for: identifier).isEmpty
    }

    /// Clear a specific slot.
    func clearSlot(_ identifier: SlotIdentifier) {
        slot(for: identifier).secureWipe()
        objectWillChange.send()
    }

    /// Clear all slots (private slots only; A mirrors the system clipboard).
    func clearAllSlots() {
        for id in SlotIdentifier.allCases where id != .A { slot(for: id).secureWipe() }
        objectWillChange.send()
    }

    /// Write a slot's full content to the system clipboard.
    @discardableResult
    func writeSlotToSystemClipboard(_ identifier: SlotIdentifier) -> Bool {
        guard slot(for: identifier).write(to: pasteboard) else { return false }
        // Record what the write actually produced rather than assuming +1.
        ownedChangeCount = pasteboard.changeCount
        lastChangeCount = pasteboard.changeCount
        return true
    }

    /// Backup entire system clipboard into a temporary slot.
    func backupSystemClipboard() -> ClipboardSlot {
        let backup = ClipboardSlot()
        backup.store(from: pasteboard, preview: false)
        return backup
    }

    /// Restore previously backed-up clipboard contents.
    @discardableResult
    func restoreSystemClipboard(_ backup: ClipboardSlot) -> Bool {
        if backup.isEmpty {
            pasteboard.clearContents()
        } else if !backup.write(to: pasteboard) {
            return false
        }
        ownedChangeCount = pasteboard.changeCount
        lastChangeCount = pasteboard.changeCount
        return true
    }

    // MARK: - Helpers

    func configurePreview(_ slot: ClipboardSlot) {
        slot.previewChanged = { [weak self] in self?.objectWillChange.send() }
    }

    func replace(_ id: SlotIdentifier, with value: ClipboardSlot) {
        slot(for: id).secureWipe()
        switch id {
        case .A: slotA = value
        case .B: slotB = value
        case .C: slotC = value
        case .D: slotD = value
        case .E: slotE = value
        }
        objectWillChange.send()
    }

    func slot(for identifier: SlotIdentifier) -> ClipboardSlot {
        switch identifier {
        case .A: return slotA
        case .B: return slotB
        case .C: return slotC
        case .D: return slotD
        case .E: return slotE
        }
    }
}
