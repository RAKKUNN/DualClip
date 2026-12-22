import AppKit

/// All reads and writes occur on the main queue. A changed generation invalidates ownership.
final class ClipboardTransaction {
    let baseline: Int
    private let board: NSPasteboard
    private let backup = ClipboardSlot()
    private var owned: Int?
    private(set) var restoredBaseline: Int?

    init?(_ board: NSPasteboard) {
        self.board = board
        baseline = board.changeCount
        guard backup.store(from: board, preview: false), board.changeCount == baseline else { return nil }
    }

    func install(_ write: () -> Bool) -> Bool {
        guard board.changeCount == baseline else { return false }
        let success = write()
        let count = board.changeCount
        guard count == baseline &+ 1 else { return false }
        if success || board.pasteboardItems?.isEmpty == true { owned = count }
        return success && owned == board.changeCount
    }

    var unchanged: Bool { board.changeCount == (owned ?? baseline) }

    private(set) var awaitingData = false

    func capture(expected: String?, configure: (ClipboardSlot) -> Void) -> ClipboardSlot? {
        awaitingData = false
        let count = board.changeCount
        guard count == baseline &+ 1 else { return nil }
        if let expected {
            guard let value = board.string(forType: .string) else {
                awaitingData = true
                return nil
            }
            guard value == expected else { return nil }
            // A confirmed selection still needs restoration if another format
            // fails to materialize. Ownership is checked again before restoring.
            owned = count
        }
        let slot = ClipboardSlot()
        configure(slot)
        guard slot.store(from: board), !slot.isEmpty, board.changeCount == count else {
            awaitingData = board.changeCount == count
            return nil
        }
        owned = count
        return slot
    }

    func restore(using write: (ClipboardSlot) -> Bool) -> Bool {
        guard let owned, board.changeCount == owned else { return true }
        self.owned = nil
        guard write(backup) else { return false }
        if board.changeCount == owned &+ 1 {
            let check = ClipboardSlot()
            guard check.store(from: board, preview: false),
                  check.storedItems == backup.storedItems else { return false }
            restoredBaseline = baseline
        }
        return true
    }
}
