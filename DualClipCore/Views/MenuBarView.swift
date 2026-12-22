import SwiftUI
import KeyboardShortcuts

/// Main popover view displayed from the menu bar icon.
struct MenuBarView: View {
    @EnvironmentObject var clipboardManager: ClipboardManager

    @ObservedObject private var access = AccessibilityService.shared

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("DualClip")
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                Button {
                    clipboardManager.clearAllSlots()
                } label: {
                    Text("Clear All")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help("Clear all private slots")
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 8)

            Divider()

            if !clipboardManager.shortcutBlocks.isEmpty {
                Button { openSettings() } label: {
                    Label("Shortcut conflict. Check Settings → Shortcuts.",
                          systemImage: "exclamationmark.triangle")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .padding(.top, 8)
            }

            // Slot list
            VStack(spacing: 4) {
                SlotRowView(identifier: .A)
                    .help("System clipboard (⌘C / ⌘V)")

                ForEach(clipboardManager.visibleSlots.dropFirst()) { id in
                    SlotRowView(identifier: id)
                        .help(shortcutHint(copy: id.shortcuts.copy, paste: id.shortcuts.paste))
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)

            Divider()

            // Footer
            HStack {
                Button {
                    openSettings()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "gear")
                        Text("Settings")
                    }
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    access.openAccessibilitySettings()
                } label: {
                    Image(systemName: access.isGranted ? "checkmark.shield" : "exclamationmark.triangle")
                        .foregroundStyle(access.isGranted ? Color.green : Color.orange)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(access.isGranted ? Text("Permission Granted") : Text("Grant Access"))
                .help(access.isGranted ? Text("Permission Granted") : Text("Grant Access"))

                Button {
                    NSApplication.shared.terminate(nil)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "power")
                        Text("Quit")
                    }
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .frame(width: 330)
        .onAppear { _ = access.isAccessibilityGranted() }
    }

    private func openSettings() {
        SettingsWindowManager.shared.open(with: clipboardManager)
    }

    private func shortcutHint(copy: KeyboardShortcuts.Name, paste: KeyboardShortcuts.Name) -> String {
        func description(_ name: KeyboardShortcuts.Name) -> String {
            guard clipboardManager.shortcutBlocks[name] == nil else {
                return NSLocalizedString("Inactive", comment: "")
            }
            return name.shortcut?.description ?? NSLocalizedString("Not set", comment: "")
        }
        let copyStr = description(copy)
        let pasteStr = description(paste)
        return NSLocalizedString("Copy", comment: "") + " " + copyStr + " / " + NSLocalizedString("Paste", comment: "") + " " + pasteStr
    }
}
