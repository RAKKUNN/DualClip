import AppKit

// Inspect only DualClip. No values, labels or user content are printed.
let pid = pid_t(CommandLine.arguments[1])!
guard let app = NSRunningApplication(processIdentifier: pid),
  app.bundleIdentifier == "com.dualclip.app", AXIsProcessTrusted()
else { exit(1) }
let root = AXUIElementCreateApplication(pid)
func get(_ item: AXUIElement, _ key: String) -> AnyObject? {
  var result: CFTypeRef?
  AXUIElementCopyAttributeValue(item, key as CFString, &result)
  return result
}
guard let bar = get(root, kAXExtrasMenuBarAttribute),
  let children = get(bar as! AXUIElement, kAXChildrenAttribute) as? [AXUIElement],
  let item = children.first
else {
  print("no accessible menu extra")
  exit(1)
}
func collect(_ element: AXUIElement, depth: Int = 0) -> Set<String> {
  guard depth < 12 else { return [] }
  var ids = Set<String>()
  if let id = get(element, kAXIdentifierAttribute) as? String, id.hasPrefix("slot-") {
    ids.insert(id)
  }
  for child in get(element, kAXChildrenAttribute) as? [AXUIElement] ?? [] {
    ids.formUnion(collect(child, depth: depth + 1))
  }
  return ids
}
func now() -> Double { ProcessInfo.processInfo.systemUptime }
func press(expectVisible: Bool) -> Double {
  let start = now()
  guard AXUIElementPerformAction(item, kAXPressAction as CFString) == .success else {
    print("AX press failed")
    exit(1)
  }
  repeat {
    let windows = get(root, kAXWindowsAttribute) as? [AXUIElement] ?? []
    let visible = windows.contains { collect($0).isSuperset(of: ["slot-A", "slot-B", "slot-C"]) }
    if visible == expectVisible { return (now() - start) * 1000 }
    Thread.sleep(forTimeInterval: 0.004)
  } while now() - start < 1.5
  print("menu AX visibility timeout", expectVisible)
  exit(1)
}
var timings = [Double]()
for _ in 0...100 {
  timings.append(press(expectVisible: true))
  Thread.sleep(forTimeInterval: 0.18)
  _ = press(expectVisible: false)
  Thread.sleep(forTimeInterval: 0.18)
}
print("menu AX visible cold/p95 ms", timings[0], timings.dropFirst().sorted()[94])
