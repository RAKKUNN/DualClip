# DualClip candidate checks

Use a dedicated macOS login and disposable clipboard contents. Quit other copies of DualClip and leave the keyboard and clipboard alone during the GUI tests. These scripts use Accessibility, Apple Events and global CGEvent input. A failure may leave a fixture on the general pasteboard. No script grants permissions, changes persistent bindings or prints clipboard data. Test documents are under a unique `/private/tmp/dcqa.*` directory. Keep them for diagnosis until the test ends.

Use an absolute path to the app extracted from the candidate ZIP. Test the archive first with the digest recorded by the reviewer.

```bash
scripts/verify-archive.sh "$zip" 1.5.0 "$digest"
bash scripts/qa/run.sh "$app"
bash scripts/qa/rapid.sh "$app"
bash scripts/qa/idle.sh "$app"
bash scripts/qa/menu.sh "$app"
bash scripts/qa/retry-cask.sh "$zip" "$digest" "$old_cask"
```

- The full run checks TextEdit 1 KiB 100 times, then ten rounds per key pair per editor and ten Finder file pairs. Use the second argument `bench` or `matrix` to isolate the two stages. Each copy and paste is checked against the original clipboard. Trial payload lengths vary in the matrix. The D/E process masks B/C bindings and assigns the same four keys to D/E for this launch only. Use a clean preference domain for B/C.
- Latencies start at key-up. The driver samples clipboard restoration, the first temporary paste write and AX text insertion. It cannot observe the app's private dispatch timestamp. The menu probe times visibility of three slot identifiers in AX, which can differ from first paint. Idle samples show cumulative CPU time and resident KiB every ten seconds. Divide the difference in CPU seconds by six for a one-core percentage over ten minutes.
- Rapid mode covers hidden and visible D with a copy binding matching B, empty selection and ten B/C paste pairs per configuration. The tap rehearsal changes a temporary copy of the old Cask and checks that malformed input fails, retry succeeds, a duplicate update is a no-op and the ZIP stays byte-identical.
- Review the first failure even if a later run succeeds. Keep a count of focus, clipboard, timeout and insertion failures separately.

## Isolated checks

```bash
DC_ITERATIONS=10000 swift test --disable-automatic-resolution
DC_BENCH=1 swift test -c release --filter BenchmarkTests
DUALCLIP_SOAK_SECONDS=3600 swift test --filter ClipboardQueueTests.testClipboardLoad
DC_SESSION_SECONDS=28800 swift test -c release --filter EnduranceTests
```

The benchmark uses a private pasteboard and hosted SwiftUI layout. The extended test samples process footprint while alternating idle and large transfers, with no forced system sleep. Neither test replaces listening with VoiceOver, physical keyboard entry, real sleep/wake, minimum OS testing or first-use studies.

## Promotion

The candidate branch produces a signed ZIP, SOURCE and SHA256SUMS. Preserve these together before Actions retention expires. After merge, the manual workflow defaults to verification. It compares build inputs with the candidate commit and validates the supplied ZIP hash. Publish only after release approval. If the tap update fails, choose cask-only with the original hash. That path verifies the already published ZIP and never creates a tag. A prior tag blocks a second publication.
