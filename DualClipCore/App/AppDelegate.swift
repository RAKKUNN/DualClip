import AppKit

/// App delegate handling lifecycle events and initial setup.
final class AppDelegate: NSObject, NSApplicationDelegate {

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Register bundle identifier for SPM executable (no embedded Info.plist)
        UserDefaults.standard.register(defaults: [
            "NSApplicationBundleIdentifier": "com.dualclip.app"
        ])
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Check accessibility permission on launch
        if !AccessibilityService.shared.isAccessibilityGranted() {
            AccessibilityService.shared.requestAccessibility()
        }
    }

    // Reopening a menu-only app from Finder gives keyboard users a direct
    // route to settings, including when the menu bar item is hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let manager = AppState.current?.clipboardManager {
            SettingsWindowManager.shared.open(with: manager)
        }
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Securely wipe all clipboard slot data (zero-fill RAM before release)
        AppState.current?.shortcutHandler.queue.stop()
        AppState.current?.clipboardManager.wipe()
    }
}
