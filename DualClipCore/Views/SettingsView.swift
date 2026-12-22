import SwiftUI
import KeyboardShortcuts
import ServiceManagement

/// Settings view for customizing keyboard shortcuts.
struct SettingsView: View {
    @EnvironmentObject var clipboardManager: ClipboardManager
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    @State private var pendingSlotCount: Int?
    @AppStorage("copyFeedback") private var feedback = true
    @AppStorage(AtomicPasteService.restoreDelayDefaultsKey)
    private var pasteRestoreDelayMs = AtomicPasteService.defaultRestoreDelayMs

    /// Slider bounds, precomputed outside the view body. A `...` range built
    /// inline there both defeated the type-checker and — split across lines —
    /// didn't even parse: Swift does not allow a binary operator to start a line.
    private static let restoreDelayRange: ClosedRange<Double> = {
        let range = AtomicPasteService.restoreDelayRangeMs
        return Double(range.lowerBound)...Double(range.upperBound)
    }()

    private var restoreDelayBinding: Binding<Double> {
        Binding(
            get: { Double(pasteRestoreDelayMs) },
            set: { pasteRestoreDelayMs = Int($0) }
        )
    }

    var body: some View {
        TabView(selection: $clipboardManager.settingsTab) {
            generalTab.tag(0)
                .tabItem {
                    Label("General", systemImage: "gear")
                }

            slotsTab.tag(1)
                .tabItem { Label("Slots", systemImage: "square.stack") }

            shortcutsTab.tag(2)
                .tabItem {
                    Label("Shortcuts", systemImage: "keyboard")
                }

            aboutTab.tag(3)
                .tabItem {
                    Label("About", systemImage: "info.circle")
                }
        }
        .frame(width: 500, height: 460)
        .onDisappear { clipboardManager.diagnosisToken = nil; clipboardManager.diagnosis = "" }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            if AccessibilityService.shared.isAccessibilityGranted(), clipboardManager.failure == .unavailable {
                clipboardManager.failure = nil
            }
        }
        .alert("Clear contents of hidden slots?", isPresented: Binding(
            get: { pendingSlotCount != nil },
            set: { if !$0 { pendingSlotCount = nil } }
        ), presenting: pendingSlotCount) { count in
            Button("Cancel", role: .cancel) {}
            Button("Clear and hide", role: .destructive) {
                clipboardManager.setExtraSlots(count)
            }
        }
    }

    /// Resolve app version: Bundle (release .app) → source Info.plist (dev swift run)
    private static var appVersion: String {
        // 1. Try Bundle.main (works in .app bundles)
        if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
            return version
        }
        // 2. Fallback: read from source Info.plist (works with swift run)
        if let plistPath = Bundle.main.executableURL?
            .deletingLastPathComponent() // .build/debug/
            .deletingLastPathComponent() // .build/
            .deletingLastPathComponent() // project root
            .appendingPathComponent("DualClip/Info.plist"),
           let dict = NSDictionary(contentsOf: plistPath),
           let version = dict["CFBundleShortVersionString"] as? String {
            return version
        }
        return "dev"
    }

    // MARK: - General Tab

    private var generalTab: some View {
        Form {
            Section {
                Toggle("Launch at Login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { newValue in
                        do {
                            if newValue {
                                try SMAppService.mainApp.register()
                            } else {
                                try SMAppService.mainApp.unregister()
                            }
                        } catch {
                            // Revert on failure
                            launchAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }

                Text("Automatically start DualClip when you log in.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section {
                Toggle("Confirm copies in the menu bar", isOn: $feedback)
            }

            Section("Paste Timing") {
                Slider(value: restoreDelayBinding, in: Self.restoreDelayRange, step: 50) {
                    Text("Restore delay") + Text("  \(pasteRestoreDelayMs) ms")
                }

                Text("Increase the delay if a slow app misses a paste.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding()
    }

    private var slotsTab: some View {
        Form {
            Section {
                Picker("Active slots", selection: Binding(get: { clipboardManager.extraSlots },
                                                          set: { count in
                    if clipboardManager.wouldClearContent(count) {
                        pendingSlotCount = count
                    } else {
                        clipboardManager.setExtraSlots(count)
                    }
                })) {
                    Text("A – C").tag(0)
                    Text("A – D").tag(1)
                    Text("A – E").tag(2)
                }
                .pickerStyle(.segmented)
                Text("Hidden slots are cleared. Assign new shortcuts in Shortcuts.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Slot names") {
                ForEach(clipboardManager.visibleSlots) { id in
                    TextField(id.rawValue, text: Binding(
                        get: { clipboardManager.names[id.rawValue] ?? "" },
                        set: { clipboardManager.rename(id, $0) }),
                        prompt: Text("Slot") + Text(" " + id.rawValue))
                        .accessibilityLabel(Text("Slot") + Text(" " + id.rawValue))
                }
                Text("Names are saved on this Mac. Leave blank to use the default.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding()
    }

    @ViewBuilder
    private func shortcutRow(_ name: ShortcutPlan.Name, label: LocalizedStringKey) -> some View {
        KeyboardShortcuts.Recorder(for: name, onChange: { _ in
            clipboardManager.refreshShortcuts?()
        }) { Text(label) }
        if let block = clipboardManager.shortcutBlocks[name] {
            Label {
                switch block {
                case .system:
                    Text("Reserved for system copy and paste. Choose another shortcut.")
                case .duplicate(let owner):
                    if let slot = clipboardManager.visibleSlots.dropFirst().first(where: {
                        $0.shortcuts.copy == owner || $0.shortcuts.paste == owner
                    }) {
                        Text("Inactive") + Text(" · " + slot.rawValue + " ") +
                            Text(slot.shortcuts.copy == owner ? LocalizedStringKey("Copy") : LocalizedStringKey("Paste")) +
                            Text(" · ") + Text("Inactive. An earlier action uses this shortcut.")
                    }
                }
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }
            .font(.caption)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var shortcutsTab: some View {
        Form {
            Section {
                Button("Test shortcut") { clipboardManager.startDiagnosis() }
                if !clipboardManager.diagnosis.isEmpty {
                    Text(clipboardManager.diagnosis).fixedSize(horizontal: false, vertical: true)
                }
            }
            ForEach(clipboardManager.visibleSlots.dropFirst()) { id in
                Section {
                    shortcutRow(id.shortcuts.copy, label: "Copy")
                    shortcutRow(id.shortcuts.paste, label: "Paste")
                } header: {
                    Text(clipboardManager.name(id))
                }
            }
            Button("Reset to Defaults") {
                KeyboardShortcuts.reset(clipboardManager.visibleSlots.dropFirst().flatMap {
                    [$0.shortcuts.copy, $0.shortcuts.paste]
                })
                clipboardManager.refreshShortcuts?()
            }
        }
        .formStyle(.grouped)
        .padding()
    }

    // MARK: - About Tab

    private var aboutTab: some View {
        VStack(spacing: 16) {
            Image(systemName: "doc.on.clipboard")
                .font(.system(size: 48))
                .foregroundColor(.accentColor)

            Text("DualClip")
                .font(.title2.bold())

            Text("Multi-Slot Clipboard Manager for macOS")
                .font(.callout)
                .foregroundColor(.secondary)

            Text("v\(Self.appVersion)")
                .font(.caption)
                .foregroundColor(.secondary)

            Divider()

            VStack(spacing: 4) {
                Text("Open Source — MIT License")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Link("Latest release", destination: URL(string: "https://github.com/RAKKUNN/DualClip/releases/latest")!)
                Link("GitHub Repository",
                     destination: URL(string: "https://github.com/RAKKUNN/DualClip")!)
                    .font(.caption)
            }

            Spacer()
        }
        .padding()
    }
}
