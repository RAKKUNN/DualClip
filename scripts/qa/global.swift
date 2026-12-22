import AppKit
import Carbon.HIToolbox

let mode = CommandLine.arguments[1]
let p = NSPasteboard.general
func wait(_ ms: Int) { Thread.sleep(forTimeInterval: Double(ms) / 1000) }
func attr(_ e: AXUIElement, _ a: String) -> CFTypeRef? {
  var val: CFTypeRef?
  AXUIElementCopyAttributeValue(e, a as CFString, &val)
  return val
}
func focused(_ app: NSRunningApplication) -> AXUIElement? {
  guard
    let el = attr(AXUIElementCreateApplication(app.processIdentifier), kAXFocusedUIElementAttribute)
  else { return nil }
  return (el as! AXUIElement)
}
func value(_ el: AXUIElement) -> String { attr(el, kAXValueAttribute) as? String ?? "" }
func select(_ el: AXUIElement, _ n: Int, _ l: Int) -> Bool {
  var range = CFRange(location: n, length: l)
  return AXUIElementSetAttributeValue(
    el, kAXSelectedTextRangeAttribute as CFString, AXValueCreate(.cfRange, &range)!) == .success
}
func key(_ app: NSRunningApplication, _ key: String) -> Bool {
  guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier,
    ["bc", "bv", "cc", "cv"].contains(key)
  else { return false }
  let flags: CGEventFlags =
    key.first == "b" ? [.maskCommand, .maskAlternate] : [.maskCommand, .maskControl]
  for down in [true, false] {
    let event = CGEvent(
      keyboardEventSource: nil, virtualKey: key.last == "c" ? 8 : 9, keyDown: down)!
    event.flags = flags
    event.post(tap: .cghidEventTap)
    if down { wait(35) } else { released = now() }
  }
  return true
}
func readBoard() -> [[NSPasteboard.PasteboardType: Data]] {
  (p.pasteboardItems ?? []).map { item in
    Dictionary(
      uniqueKeysWithValues: item.types.compactMap { type in
        item.data(forType: type).map { (type, $0) }
      })
  }
}

func now() -> Double { ProcessInfo.processInfo.systemUptime }
var released = 0.0
func until(_ timeout: Double = 1.2, _ condition: () -> Bool) -> Bool {
  let end = now() + timeout
  repeat {
    if condition() { return true }
    wait(2)
  } while now() < end
  return false
}
func check(_ result: Bool, _ line: Int = #line) {
  if !result {
    print("FAIL", mode, line)
    exit(1)
  }
}
check(AXIsProcessTrusted() && CGPreflightPostEventAccess())
let ids = [
  "rapid": "com.apple.TextEdit", "text": "com.apple.TextEdit", "bench": "com.apple.TextEdit",
  "code": "com.apple.dt.Xcode", "web": "com.apple.Safari", "finder": "com.apple.finder",
]
let app = NSRunningApplication.runningApplications(withBundleIdentifier: ids[mode]!).first!
app.activate(options: [])
wait(500)
let original = readBoard()
check(original.allSatisfy { !$0.isEmpty } && original.count == (p.pasteboardItems ?? []).count)
func restored(_ count: Int) -> Bool {
  until { p.changeCount >= count + 2 && readBoard() == original }
}
if mode == "finder" {
  let root = CommandLine.arguments[2]
  check(root.range(of: "^/private/tmp/dcqa[.][a-zA-Z0-9]+$", options: .regularExpression) != nil)
  func finder(_ code: String) {
    let script = NSAppleScript(source: "tell application \"Finder\"\n" + code + "\nend tell")
    check(script?.executeAndReturnError(nil).booleanValue == true)
  }
  finder(
    """
    reveal every file of (POSIX file "\(root)/Source" as alias)
    delay 1
    set picked to selection as alias list
    if (count picked) is not 2 then return false
    repeat with f in picked
        if (POSIX path of f) does not start with "\(root)/Source/" then return false
    end repeat
    return true
    """)
  let before = p.changeCount
  check(key(app, "cc"))
  if !restored(before) {
    print(
      "Finder copy delta", p.changeCount - before, "original", readBoard() == original,
      "front", NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier)
    exit(1)
  }
  finder(
    """
    open (POSIX file "\(root)/Target" as alias)
    delay 1
    return (POSIX path of (target of front window as alias)) is "\(root)/Target/"
    """)
  let mid = p.changeCount
  check(key(app, "cv"))
  if !restored(mid) {
    print("Finder paste delta", p.changeCount - mid, "original", readBoard() == original)
    exit(1)
  }
  wait(550)
  finder(
    """
    if (POSIX path of (target of front window as alias)) is not "\(root)/Target/" then return false
    close front window
    return true
    """)
  exit(0)
}
guard let el = focused(app) else { exit(1) }
if mode == "rapid" {
  let base = "DC150-TextEdit"
  func safe(_ name: String) -> Bool {
    guard let current = focused(app), CFEqual(current, el), value(el).hasPrefix(base) else {
      return false
    }
    return key(app, name)
  }
  check(value(el) == base)
  for (name, start, size, text) in [("bc", 0, 5, "DC150"), ("cc", 6, 8, "TextEdit")] {
    let before = p.changeCount
    check(select(el, start, size) && attr(el, kAXSelectedTextAttribute) as? String == text)
    check(safe(name) && restored(before))
  }
  check(select(el, base.count, 0))
  let before = p.changeCount
  check(safe("bc"))
  wait(700)
  check(p.changeCount == before)
  for pair in 1...10 {
    let count = p.changeCount
    check(safe("bv"))
    wait(Int(ProcessInfo.processInfo.environment["DC_GAP_MS"] ?? "0") ?? 0)
    check(safe("cv"))
    check(until { p.changeCount == count + 4 && readBoard() == original })
    let prefix = base + String(repeating: "DC150TextEdit", count: pair - 1)
    if !until(0.4, { value(el) == prefix + "DC150TextEdit" }) {
      let observed = value(el)
      print("pair",pair,"prefix",observed.hasPrefix(prefix),"B only",observed == prefix+"DC150",
            "C only",observed == prefix+"TextEdit","both absent",observed == prefix,
            "reverse",observed == prefix+"TextEditDC150","extra space",observed == prefix+"DC150 TextEdit")
      exit(1)
    }
  }
  print("empty selection and 20 rapid alternating pastes restored")
  exit(0)
}
let bench = mode == "bench"
let marker =
  bench
  ? String(repeating: "DC150abc", count: 128)
  : ["text": "DC150-TextEdit", "web": "DC150-Safari", "code": "//DC150-Xcode"][mode]!
var expected = marker
func matches() -> Bool {
  guard let current = focused(app), CFEqual(current, el) else { return false }
  return value(el).trimmingCharacters(in: .newlines) == expected
}
var copy = [Double]()
var paste = [Double]()
var insert = [Double]()
for slot in (bench ? ["b"] : ["b", "c"]) {
  for round in 1...(bench ? 100 : 10) {
    // Distinguish stale pastes from this round, including across slots.
    let selected = bench ? marker : String(marker.prefix(round + (slot == "b" ? 0 : 1)))
    wait(60)
    check(matches() && select(el, 0, selected.count))
    check(until { attr(el, kAXSelectedTextAttribute) as? String == selected })
    let before = p.changeCount
    check(matches())
    check(readBoard() == original)
    check(key(app, slot + "c"))
    if !restored(before) {
      print(
        "round", copy.count, "delta", p.changeCount - before, "original", readBoard() == original)
      exit(1)
    }
    copy.append((now() - released) * 1000)
    check(matches() && select(el, expected.count, 0))
    wait(20)
    let mid = p.changeCount
    check(matches() && key(app, slot + "v"))
    check(until { p.changeCount > mid })
    paste.append((now() - released) * 1000)
    expected += selected
    check(until { matches() })
    insert.append((now() - released) * 1000)
    check(restored(mid) && matches())
    if bench {
      check(select(el, marker.count, marker.count))
      check(
        AXUIElementSetAttributeValue(el, kAXSelectedTextAttribute as CFString, "" as CFString)
          == .success)
      expected = marker
      check(until { matches() })
    }
  }
}
print(
  mode, copy.count, "restored, p95 copy restore / paste write / insertion ms",
  [copy, paste, insert].map { $0.sorted()[Int(ceil(Double($0.count) * 0.95)) - 1] })
