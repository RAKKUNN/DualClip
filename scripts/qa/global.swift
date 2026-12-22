import AppKit
import Carbon.HIToolbox
let mode=CommandLine.arguments[1]
let p=NSPasteboard.general
func wait(_ ms:Int) {Thread.sleep(forTimeInterval:Double(ms)/1000)}
func attr(_ e:AXUIElement,_ a:String)->CFTypeRef? {
 var val:CFTypeRef?
 AXUIElementCopyAttributeValue(e,a as CFString,&val)
 return val
}
func focused(_ app:NSRunningApplication)->AXUIElement? {
 guard let el=attr(AXUIElementCreateApplication(app.processIdentifier),kAXFocusedUIElementAttribute) else {return nil}
 return (el as! AXUIElement)
}
func value(_ el:AXUIElement)->String {attr(el,kAXValueAttribute) as? String ?? ""}
func select(_ el:AXUIElement, _ n:Int,_ l:Int) -> Bool {
 var range=CFRange(location:n,length:l)
 return AXUIElementSetAttributeValue(el,kAXSelectedTextRangeAttribute as CFString,AXValueCreate(.cfRange,&range)!) == .success
}
func key(_ app:NSRunningApplication,_ key:String)->Bool{
 guard NSWorkspace.shared.frontmostApplication?.processIdentifier==app.processIdentifier,["bc","bv","cc","cv"].contains(key) else { return false }
 let flags:CGEventFlags=key.first=="b" ? [.maskCommand,.maskAlternate] : [.maskCommand,.maskControl]
 for down in [true,false] {
 let event=CGEvent(keyboardEventSource:nil,virtualKey:key.last=="c" ? 8:9,keyDown:down)!
 event.flags=flags
 event.post(tap:.cghidEventTap)
 if down {wait(35)} else {released=now()}
 }
 return true
}
func readBoard()->[[NSPasteboard.PasteboardType:Data]]{
 (p.pasteboardItems ?? []).map{item in Dictionary(uniqueKeysWithValues:item.types.compactMap{type in item.data(forType:type).map{(type,$0)}})}
}

func now() -> Double { ProcessInfo.processInfo.systemUptime }
var released = 0.0
func until(_ timeout:Double = 1.2, _ condition:()->Bool) -> Bool {
    let end = now()+timeout
    repeat {
        if condition() { return true }
        wait(2)
    } while now()<end
    return false
}
func check(_ result:Bool, _ line:Int = #line) {
    if !result { print("FAIL", mode, line); exit(1) }
}
check(AXIsProcessTrusted() && CGPreflightPostEventAccess())
let ids=["text":"com.apple.TextEdit","bench":"com.apple.TextEdit","code":"com.apple.dt.Xcode","web":"com.apple.Safari","finder":"com.apple.finder"]
let app=NSRunningApplication.runningApplications(withBundleIdentifier:ids[mode]!).first!
app.activate(options:[])
wait(500)
let original=readBoard()
check(original.allSatisfy{!$0.isEmpty} && original.count == (p.pasteboardItems ?? []).count)
func restored(_ count:Int) -> Bool {
    until {p.changeCount >= count+2 && readBoard()==original}
}
if mode=="finder" {
    let root=CommandLine.arguments[2]
    check(root.range(of:"^/private/tmp/dcqa[.][a-zA-Z0-9]+$",options:.regularExpression) != nil)
    func finder(_ code:String) {
        let script=NSAppleScript(source:"tell application \"Finder\"\n"+code+"\nend tell")
        check(script?.executeAndReturnError(nil).booleanValue == true)
    }
    finder("""
    reveal every file of (POSIX file "\(root)/Source" as alias)
    delay 0.6
    set picked to selection as alias list
    if (count picked) is not 2 then return false
    repeat with f in picked
        if (POSIX path of f) does not start with "\(root)/Source/" then return false
    end repeat
    return true
    """)
    let before=p.changeCount
    check(key(app,"cc") && restored(before))
    finder("""
    open (POSIX file "\(root)/Target" as alias)
    delay 0.6
    return (POSIX path of (target of front window as alias)) is "\(root)/Target/"
    """)
    let mid=p.changeCount
    check(key(app,"cv") && restored(mid))
    wait(550)
    exit(0)
}
guard let el=focused(app) else {exit(1)}
let bench=mode=="bench"
let marker=bench ? String(repeating:"DC150abc",count:128) : ["text":"DC150-TextEdit","web":"DC150-Safari","code":"//DC150-Xcode"][mode]!
var expected=marker
func matches() -> Bool {
    guard let current=focused(app), CFEqual(current,el) else {return false}
    return value(el).trimmingCharacters(in:.newlines)==expected
}
var copy=[Double](), paste=[Double](), insert=[Double]()
for slot in (bench ? ["b"]:["b","c"]) {
    for _ in 1...(bench ? 100:10) {
        wait(60)
        check(matches() && select(el,0,marker.count))
        check(until {attr(el,kAXSelectedTextAttribute) as? String == marker})
        let before=p.changeCount
        check(matches() && readBoard()==original && key(app,slot+"c"))
        if !restored(before) { print("round",copy.count,"delta",p.changeCount-before,"original",readBoard()==original);exit(1) }
        copy.append((now()-released)*1000)
        check(matches() && select(el,expected.count,0))
        wait(20)
        let mid=p.changeCount
        check(matches() && key(app,slot+"v"))
        check(until {p.changeCount>mid})
        paste.append((now()-released)*1000)
        expected+=marker
        check(until {matches()})
        insert.append((now()-released)*1000)
        check(restored(mid) && matches())
        if bench {
            check(select(el,marker.count,marker.count))
            check(AXUIElementSetAttributeValue(el,kAXSelectedTextAttribute as CFString,"" as CFString) == .success)
            expected=marker
            check(until {matches()})
        }
    }
}
print(mode,copy.count,"restored, p95 copy restore / paste write / insertion ms", [copy,paste,insert].map{$0.sorted()[Int(ceil(Double($0.count)*0.95))-1]})
