import Foundation

/// Identifies the available clipboard slots available in DualClip.
enum SlotIdentifier: String, CaseIterable, Identifiable {
    case A
    case B
    case C, D, E

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .A: return "Slot A (System)"
        case .B: return "Slot B"
        case .C, .D, .E: return "Slot " + rawValue
        }
    }

    var shortLabel: String { rawValue }
}
