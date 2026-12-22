import AppKit

/// Ephemeral identity only. Never retain a window title or a document URL in diagnostics.
struct ClipboardTarget: Equatable {
    let pid: pid_t
    var window: AXUIElement?
    var focus: AXUIElement?
    var document: Int?
    var canQueue = true

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.pid == rhs.pid && lhs.window == rhs.window && lhs.focus == rhs.focus &&
            lhs.document == rhs.document && lhs.canQueue == rhs.canQueue
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var result: CFTypeRef?
        AXUIElementSetMessagingTimeout(element, 0.05)
        AXUIElementCopyAttributeValue(element, name as CFString, &result)
        return result
    }

    static func current() -> ClipboardTarget? {
        let access = AccessibilityService.shared
        guard access.isAccessibilityGranted(), !access.isSecureInputActive(),
              let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return nil }
        let app = AXUIElementCreateApplication(pid)
        func element(_ name: String) -> AXUIElement? {
            guard let value = attribute(app, name), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
            return (value as! AXUIElement)
        }
        let window = element(kAXFocusedWindowAttribute)
        let focus = element(kAXFocusedUIElementAttribute)
        let document = window.flatMap { attribute($0, kAXDocumentAttribute) as? String }
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { return nil }
        return ClipboardTarget(pid: pid, window: window, focus: focus, document: document?.hashValue,
                               canQueue: window != nil && focus != nil)
    }

    /// AX can be unavailable for file selections and custom editors.
    func selection() -> String? {
        guard let focus, let role = Self.attribute(focus, kAXRoleAttribute) as? String,
              [kAXTextAreaRole, kAXTextFieldRole].contains(role) else { return nil }
        return Self.attribute(focus, kAXSelectedTextAttribute) as? String
    }
}
