<p align="center">
  <img src="icon.png" alt="DualClip Icon" width="100" height="100">
</p>

# DualClip User Guide

DualClip is a multi-slot clipboard manager that lives in the macOS menu bar. It keeps your existing clipboard (⌘C/⌘V) untouched while giving you up to four additional slots (B through E) accessible via customizable keyboard shortcuts.

---

## Table of Contents

1. [Installation](#1-installation)
2. [First Launch & Permission Setup](#2-first-launch--permission-setup)
3. [Core Concept: 3 Clipboard Slots](#3-core-concept-3-clipboard-slots)
4. [Using Keyboard Shortcuts](#4-using-keyboard-shortcuts)
5. [Menu Bar Popover](#5-menu-bar-popover)
6. [Customizing Shortcuts](#6-customizing-shortcuts)
7. [How Atomic Paste Works](#7-how-atomic-paste-works)
8. [Security & Privacy](#8-security--privacy)
9. [Troubleshooting](#9-troubleshooting)
10. [Building from Source](#10-building-from-source)

---

## 1. Installation

### Option A: Download from GitHub Releases (Recommended)

1. Go to the [latest release](https://github.com/RAKKUNN/DualClip/releases/latest)
2. Download `DualClip-x.x.x-universal.zip` (runs on both Apple Silicon and Intel Macs)
3. Unzip the file
4. Move `DualClip.app` to your `/Applications` folder
5. Double-click to launch

> **⚠️ First Launch Security Warning**: Since DualClip is not notarized with Apple, macOS will block the app on first launch. To allow it:
> 1. Open **System Settings → Privacy & Security**
> 2. Scroll down and click **"Open Anyway"** next to the DualClip message
> 3. Click **"Open"** in the confirmation dialog

### Option B: Building with Xcode

```bash
# 1. Clone the repository
git clone https://github.com/RAKKUNN/DualClip.git
cd DualClip

# 2. Open in Xcode
open Package.swift

# 3. In the Xcode toolbar:
#    - Scheme: Select "DualClip"
#    - Destination: Select "My Mac"
#    - Press ⌘R to build & run
```

### Option C: Building with Command Line Tools Only

You can build without Xcode (requires Swift 5.9+ Command Line Tools):

```bash
swift build -c release
# Binary location: .build/release/DualClip
```

> **Note**: CLI builds produce an executable, not an `.app` bundle. A Dock icon may briefly appear during launch.

---

## 2. First Launch & Permission Setup

When you first launch DualClip, an **Onboarding screen** will appear.

### Step 1: Grant Accessibility Permission

DualClip requires **Accessibility permission** to perform paste operations for Slots B and C. This permission is used to simulate ⌘V keystrokes via `CGEvent`.

1. Click **"Grant Access"** on the Onboarding screen
2. macOS System Settings will open automatically
3. Navigate to **System Settings > Privacy & Security > Accessibility**
4. Find **DualClip** in the list and **toggle it ON**

> The status indicator on the Onboarding screen will change from red to green once the permission is granted.

### Step 2: Review Default Shortcuts

Click "Next" to see the default shortcut assignments:

| Slot | Copy | Paste |
|------|------|-------|
| Slot A (System) | ⌘C | ⌘V |
| Slot B | ⌥⌘C | ⌥⌘V |
| Slot C | ⌃⌘C | ⌃⌘V |

Click **"Get Started"** to proceed to the main interface.

---

## 3. Core Concept: 3 Clipboard Slots

DualClip starts with three slots. Choose **Settings → Slots** to enable D and E, or to give any slot a name of up to 24 characters. Names and preferences are stored locally. Hiding a nonempty slot asks for confirmation before clearing it. Set copy and paste keys for new slots under **Shortcuts**. Reopen DualClip from Finder to reach Settings directly when the app is running.

**Settings → General** controls the checkmark and VoiceOver copy confirmation. The packaged app follows macOS language preferences (English, Korean, Japanese and Simplified Chinese).

The default shortcuts are:

### Slot A — System Clipboard

- **Automatically syncs** with the macOS system clipboard
- Anything you copy with ⌘C is reflected here in real time
- No special action needed — your existing workflow remains unchanged

### Slot B — Auxiliary Slot 1

- An independent storage space
- Copy with ⌥⌘C, paste with ⌥⌘V
- Example: Temporarily store a frequently used email address or code snippet

### Slot C — Auxiliary Slot 2

- A second independent storage space
- Copy with ⌃⌘C, paste with ⌃⌘V
- Example: Store source text and translated text in separate slots during translation work

### Usage Scenarios

**Code Refactoring:**
1. Select variable name `oldName` → **⌥⌘C** (save to Slot B)
2. Select new variable name `newName` → **⌃⌘C** (save to Slot C)
3. In another file, press **⌥⌘V** to paste the old name, **⌃⌘V** to paste the new name
4. Throughout this process, **⌘C/⌘V (Slot A) remains fully independent**

**Translation Work:**
1. Select English source text → **⌥⌘C** (save to Slot B)
2. Select translated result from a translator → **⌃⌘C** (save to Slot C)
3. Paste each version where needed using **⌥⌘V** or **⌃⌘V**

---

## 4. Using Keyboard Shortcuts

### Copying to a Slot

1. **Select the text** you want to copy (drag to highlight)
2. Press the **copy shortcut** for the desired slot:
   - Slot B: **⌥⌘C** (Option + Command + C)
   - Slot C: **⌃⌘C** (Control + Command + C)
3. The text is now stored in the slot — verify via the menu bar popover

> Internally, the copy action simulates ⌘C and then captures the clipboard content into the target slot.

### Pasting from a Slot

1. **Place the cursor** where you want to insert text
2. Press the **paste shortcut** for the desired slot:
   - Slot B: **⌥⌘V** (Option + Command + V)
   - Slot C: **⌃⌘V** (Control + Command + V)
3. The stored text is pasted at the cursor position

> After pasting, the system clipboard (Slot A) remains **unchanged** thanks to Atomic Paste.

### Modifier Key Reference

| Symbol | Key | Location |
|--------|-----|----------|
| ⌘ | Command | Both sides of the Space bar |
| ⌥ | Option (Alt) | Next to the Command key |
| ⌃ | Control | Bottom-left corner of the keyboard |

---

## 5. Menu Bar Popover

Click the clipboard icon in the menu bar to open the **popover window**.

### Popover Layout

```
┌──────────────────────────────┐
│  DualClip          Clear All │  ← Header (clears all private slots)
├──────────────────────────────┤
│  [A] System clipboard        │  ← Slot A: current system clipboard
│      "Copied text preview…"  │
│      3 seconds ago            │
│                               │
│  [B] Slot B              [✕] │  ← Slot B: stored content + clear button
│      "Stored text preview…"  │
│      1 minute ago             │
│                               │
│  [C] Slot C              [✕] │  ← Slot C
│      (empty)                  │
├──────────────────────────────┤
│  ⚙ Settings    🟢    Quit   │  ← Footer (settings, permission status, quit)
└──────────────────────────────┘
```

### Element Descriptions

- **Slot Badge (A/B/C)**: Color-coded identifiers (A = blue, B = orange, C = purple)
- **Preview**: Displays the first 40 characters of stored text in a single line
- **Timestamp**: Shows when content was copied in relative format (e.g., "3 seconds ago")
- **✕ Button**: Clears the content of the individual slot (all private slots)
- **Clear All**: Clears all private slots (Slot A is unaffected as it mirrors the system clipboard)
- **Permission indicator**: A shield indicates access. Select the warning triangle to open System Settings.
- **Settings**: Opens the shortcut customization window
- **Quit**: Terminates the application

---

## 6. Customizing Shortcuts

If the default shortcuts conflict with other apps or feel inconvenient, you can change them freely.

### How to Change Shortcuts

1. Click **⚙ Settings** in the menu bar popover
2. Select the **Shortcuts** tab
3. Click the input field for the shortcut you want to change
4. **Press the desired key combination** directly (e.g., ⌃⇧C)
5. The new shortcut is saved automatically

### When two actions use the same keys

The first visible action in Settings wins, in slot order from B to E with Copy before Paste. Later matches are marked inactive. Choose another shortcut for the inactive action. Hiding a slot releases its keys unless another visible action uses them. ⌘C and ⌘V stay available to the system.

### Settings Layout

```
Shortcuts Tab:
┌─────────────────────────────────┐
│  Slot B                         │
│  Copy to Slot B:    [⌥⌘C     ] │  ← Click and press new key combo
│  Paste from Slot B: [⌥⌘V     ] │
│                                 │
│  Slot C                         │
│  Copy to Slot C:    [⌃⌘C     ] │
│  Paste from Slot C: [⌃⌘V     ] │
│                                 │
│  [Reset to Defaults]            │  ← Restore default shortcuts
└─────────────────────────────────┘
```

### Tips for Choosing Shortcuts

- **Choose combinations that don't conflict** with other applications
- Generally safe modifier combinations:
  - `⌃⇧` (Control + Shift) + letter
  - `⌃⌥` (Control + Option) + letter
  - `⌃⌥⌘` (Control + Option + Command) + letter
- Combinations to avoid:
  - `⌘⇧V` — commonly used for "Paste without formatting" in most apps
  - `⌘⇧C` — used in Chrome DevTools, VS Code, and other developer tools

---

## 7. How Atomic Paste Works

**Atomic Paste** is DualClip's core technology that preserves the system clipboard when pasting from Slots B or C.

### Step-by-Step Process (when ⌥⌘V is pressed)

```
[1] Back up the system clipboard
    Temporarily save the current ⌘C content

[2] Swap in slot data
    Overwrite the system clipboard with Slot B's content

[3] Simulate ⌘V
    Send the paste command to the target application

[4] Wait for the restore delay (200ms by default)
    Allow time for the target app to read the clipboard.
    AppKit reports pasteboard *writes* but not *reads*, so this
    step cannot be replaced by observing changeCount.

[5] Restore the system clipboard
    Revert to the original content saved in step [1]
```

### Why Does It Work This Way?

DualClip queues up to eight pending operations and checks the frontmost application before sending a shortcut. An empty original clipboard is restored to empty. While capturing a copy, macOS reports a change count without identifying the writer. Avoid copying unrelated data during the capture window (up to 600 ms). Paste restoration preserves external writes observed during the delay. Clipboard access across processes has no atomic compare-and-swap guarantee.

macOS paste (⌘V) always reads from the **system clipboard (`NSPasteboard.general`)**. To paste content from Slot B, DualClip must temporarily replace the system clipboard. Atomic Paste completes this entire cycle — backup, swap, paste, restore — **within about 200ms**, so the user never notices the clipboard was momentarily changed. If something else writes to the clipboard during that window (you pressing ⌘C, say), DualClip skips the restore rather than overwriting what you just copied.

---

## 8. Security & Privacy

DualClip is designed with security as a top priority.

### Data Storage

| Item | Policy |
|------|--------|
| Clipboard data | **Exists in RAM only** — never written to disk |
| On app quit | All slot data is immediately discarded |
| Settings data | Slot names, slot count, shortcuts, feedback, timing and onboarding status are stored locally |

### Network

- **No networking code exists in the application**
- No telemetry, analytics, or auto-update server connections
- Source code is publicly available for independent verification

### Permissions

| Permission | Purpose | Required |
|------------|---------|----------|
| Accessibility | Simulate ⌘V/⌘C key events via `CGEvent` | **Required** — Slots B/C paste will not work without it |
| All others | Not used | — |

### Open Source

- Released under the MIT License
- All source code is available on GitHub for inspection
- Clipboard apps handle sensitive data — transparency is essential

---

## 9. Troubleshooting

### Pressing ⌥⌘V does nothing

1. Check that the slot contains something and the intended app has focus.
2. Open Settings → Shortcuts. Look for an inactive binding and assign a unique combination.
3. Check the permission indicator. If a warning triangle appears, click it and verify DualClip under System Settings → Privacy & Security → Accessibility.
4. Try a selection in TextEdit outside a password field. App-targeted automation can send a local key event without triggering a global shortcut.
5. For slow targets, increase the restore delay in General.

### Shortcuts conflict with another app

**Fix**:
1. Open the menu bar popover > **Settings** > **Shortcuts** tab
2. Click the conflicting shortcut field
3. Press a new key combination
4. Use "Reset to Defaults" to restore original shortcuts

### Previous clipboard content disappears after pasting

**Cause**: The target application may take longer than the restore delay to read the clipboard.

**Fix**: Increase **Settings > General > Restore delay** (100–500 ms, 200 ms by default). If a high value still does not help, please report it via [GitHub Issues](https://github.com/RAKKUNN/DualClip/issues).

### Menu bar icon is not visible

**Fix**:
1. If you have many menu bar icons, macOS may hide some — try scrolling or rearranging
2. Hold ⌘ and drag menu bar icons to rearrange
3. Check if DualClip is running by searching "DualClip" in Activity Monitor

### Slot A shows no content

**Cause**: You copied non-text data such as an image or file.

**Note**: The current version **supports text (String) only**. Images, rich text, and files are not detected.

---

## 10. Building from Source

### Requirements

- macOS 13.0 (Ventura) or later
- Xcode 15+ or Swift 5.9+ Command Line Tools

### Xcode Build

```bash
git clone https://github.com/RAKKUNN/DualClip.git
cd DualClip
open Package.swift
# Press ⌘R in Xcode to build & run
```

### CLI Build

```bash
git clone https://github.com/RAKKUNN/DualClip.git
cd DualClip
swift build -c release
# Run
.build/release/DualClip
```

### Project Structure

```
DualClipCore/                      # Library target — all app logic
├── App/
│   ├── DualClipApp.swift          # App scene + DualClipLauncher entry point
│   └── AppDelegate.swift          # Permission checks, lifecycle
├── Models/
│   ├── ClipboardSlot.swift        # Slot data model
│   └── SlotIdentifier.swift       # A through E
├── Services/
│   ├── ClipboardManager.swift     # Clipboard polling (0.5s interval)
│   ├── AtomicPasteService.swift   # Atomic Paste implementation
│   └── AccessibilityService.swift # Permission management
├── Views/
│   ├── MenuBarView.swift          # Menu bar popover
│   ├── SlotRowView.swift          # Individual slot row
│   ├── SettingsView.swift         # Shortcut settings
│   └── OnboardingView.swift       # First-run guide
└── Shortcuts/
    ├── ShortcutNames.swift        # Shortcut name definitions
    └── ShortcutHandler.swift      # Shortcut-to-action binding

DualClip/                          # Executable target
├── main.swift                     # Calls DualClipLauncher.run()
└── Info.plist

Tests/DualClipCoreTests/           # Unit tests
```

The logic lives in a library target because an executable target cannot be
imported by a test target — its `main` symbol collides at link time.

---

> **DualClip** is an open-source project distributed under the MIT License. For contributions, bug reports, and feature requests, please use [GitHub Issues](https://github.com/RAKKUNN/DualClip/issues).
