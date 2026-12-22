# DualClip 1.4.0

## Updating

Use the signed universal ZIP on [Releases](https://github.com/RAKKUNN/DualClip/releases/latest) or run `brew upgrade --cask dualclip`. Quit before replacing the app. Save anything important from private slots first. Existing B and C shortcut identifiers are unchanged.

## Design decisions

- The main queue serializes copy and paste. A delayed paste restores the original contents only when the change count still matches. Copy waits for a write for up to 600 ms. Another process writing during this interval may be mistaken for the selection. macOS provides no writer identity through the change counter.
- Slots D and E start disabled and have no default shortcuts. Hiding them clears their contents. Slot names and shortcut preferences persist. Clipboard data is kept in memory. Clearing stored bytes is best effort and cannot erase AppKit's own copies.
- Image previews use a maximum dimension of 96 pixels. The original data stays available for pasting. Multiple large images can still consume significant memory.
- After reviewing [Sparkle setup](https://sparkle-project.org/documentation/) and [publishing](https://sparkle-project.org/documentation/publishing/), 1.4 keeps updates user-initiated. Background checks would change the offline model. A future opt-in channel would need a maintained appcast, update signing keys, signed release archives, and separate testing for Homebrew-managed installations. Settings → About opens Releases in the browser on request.

## Regression checks

Run `swift test` on macOS. The menu and settings tests host SwiftUI views, verify layout changes, and compare language keys. A 3840 × 2160 PNG must round-trip byte-for-byte. Run `DUALCLIP_SOAK_SECONDS=3600 swift test --filter ClipboardQueueTests.testClipboardLoad` for the weekly endurance check. It uses a private pasteboard and synthetic key delivery. The limits are 64 MiB peak RSS growth and 20 ms CPU per pair of operations. These are regression limits for the test process, not idle app performance claims.

For release QA use disposable content. Enable Accessibility for the signed app and verify both B and C with TextEdit and Safari, multiple files with Finder, and source text with Xcode. Check empty selections, rapid alternation, an external copy during restore, and focus changes. Check the VoiceOver announcement with feedback enabled and disabled.
