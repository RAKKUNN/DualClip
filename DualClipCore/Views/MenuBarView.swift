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

            if !access.isGranted {
                Button("Grant Access") { access.openAccessibilitySettings() }.padding(.top, 8)
            }
            if let failure = clipboardManager.failure {
                Label(clipboardManager.failureMessage(failure), systemImage: "exclamationmark.triangle")
                    .font(.callout).fixedSize(horizontal: false, vertical: true).padding(10)
            }
            if !clipboardManager.shortcutBlocks.isEmpty {
                Button { clipboardManager.settingsTab = 2; openSettings() } label: {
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
                        .help(clipboardManager.hint(id))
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
                .keyboardShortcut(",", modifiers: .command)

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

}
