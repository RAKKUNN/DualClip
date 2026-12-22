import KeyboardShortcuts

/// KeyboardShortcuts 1.x registers key combinations, but dispatches to every
/// name bound to one. Resolve a single owner in the order shown in Settings.
struct ShortcutPlan {
    typealias Name = KeyboardShortcuts.Name
    typealias Key = KeyboardShortcuts.Shortcut

    enum Block: Equatable {
        case system
        case duplicate(Name)
    }

    private(set) var enabled: [Name] = []
    private(set) var blocked: [Name: Block] = [:]
    private(set) var unregister: [Name] = []

    init(slots: [SlotIdentifier], lookup: (Name) -> Key? = { $0.shortcut }) {
        var owners: [Key: Name] = [:]
        let reserved: Set<Key> = [.init(.c, modifiers: .command), .init(.v, modifiers: .command)]
        for id in SlotIdentifier.allCases.dropFirst() {
            let pair = id.shortcuts
            for name in [pair.copy, pair.paste] {
                guard let key = lookup(name) else { continue }
                guard slots.contains(id) else {
                    if owners[key] == nil { unregister.append(name) }
                    continue
                }
                if reserved.contains(key) {
                    blocked[name] = .system
                    unregister.append(name)
                } else if let owner = owners[key] {
                    blocked[name] = .duplicate(owner)
                } else {
                    owners[key] = name
                    enabled.append(name)
                }
            }
        }
    }
}
