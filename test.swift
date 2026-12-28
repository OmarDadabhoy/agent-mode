// End-to-end check: clicks the installed app's real icon and compares it with `pmset -g`.
// Run: xcrun swiftc -o /tmp/agent-mode-test test.swift && /tmp/agent-mode-test
// The terminal needs Accessibility permission. Borrows the mouse for a moment; ends in the mode it started in.
import AppKit
import ApplicationServices

@discardableResult
func sh(_ command: String) -> (ok: Bool, out: String) {
    let process = Process(), pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: "/bin/sh")
    process.arguments = ["-c", command]
    process.standardOutput = pipe
    process.standardError = pipe
    try! process.run()
    let out = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    process.waitUntilExit()
    return (process.terminationStatus == 0, out)
}

func pmsetSaysOn() -> Bool { sh("pmset -g | grep -Eq 'SleepDisabled[[:space:]]+1'").ok }
func terminalSet(_ on: Bool) -> Bool { sh("sudo -n /usr/bin/pmset -a disablesleep \(on ? 1 : 0)").ok }

func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
}
func children(_ element: AXUIElement) -> [AXUIElement] { attribute(element, "AXChildren") as? [AXUIElement] ?? [] }

func statusItem() -> AXUIElement? {
    guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.omar.agent-mode").first,
          let bar = attribute(AXUIElementCreateApplication(app.processIdentifier), "AXExtrasMenuBar") else { return nil }
    return children(bar as! AXUIElement).first
}
/// Only there while the menu is open.
func menuTitles() -> [String] {
    guard let status = statusItem() else { return [] }
    return children(status).flatMap(children).compactMap { attribute($0, "AXTitle") as? String }.filter { !$0.isEmpty }
}
func closeMenu() {
    if let menu = statusItem().flatMap({ children($0).first }) { AXUIElementPerformAction(menu, kAXCancelAction as CFString) }
    _ = waitUntil(1) { menuTitles().isEmpty }
}
/// A real click on the icon, after making sure nothing else is at that spot. Puts the pointer back.
func clickIcon(_ button: CGMouseButton = .left, holding flags: CGEventFlags = []) {
    guard let icon = statusItem(), let origin = attribute(icon, "AXPosition"), let extent = attribute(icon, "AXSize") else { return }
    var corner = CGPoint.zero, size = CGSize.zero, hit: AXUIElement?
    AXValueGetValue(origin as! AXValue, .cgPoint, &corner)
    AXValueGetValue(extent as! AXValue, .cgSize, &size)
    let center = CGPoint(x: corner.x + size.width / 2, y: corner.y + size.height / 2)
    AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(center.x), Float(center.y), &hit)
    guard let hit, CFEqual(hit, icon) else {
        _ = terminalSet(start)
        print("Something is covering the icon. Show the menu bar and rerun."); exit(2)
    }
    let pointer = CGEvent(source: nil)!.location
    for type: CGEventType in button == .left ? [.leftMouseDown, .leftMouseUp] : [.rightMouseDown, .rightMouseUp] {
        let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: center, mouseButton: button)!
        event.flags = flags
        event.post(tap: .cghidEventTap)
        usleep(30_000)
    }
    CGWarpMouseCursorPosition(pointer)
}
func iconSays() -> String { statusItem().flatMap { attribute($0, "AXDescription") as? String } ?? "no icon" }

func waitUntil(_ seconds: Double, _ condition: () -> Bool) -> Bool {
    let end = Date().addingTimeInterval(seconds)
    while Date() < end { if condition() { return true }; usleep(50_000) }
    return condition()
}
/// The icon and pmset report the same mode.
func bothSay(on: Bool, within seconds: Double) -> Bool {
    waitUntil(seconds) { pmsetSaysOn() == on && iconSays() == "Agent mode \(on ? "on" : "off")" }
}

var failures = 0
func check(_ name: String, _ passed: Bool) {
    print(passed ? "PASS" : "FAIL", name)
    if !passed { failures += 1 }
}

// Turning agent mode off with the lid shut would put the Mac to sleep on the spot.
guard !sh("ioreg -r -k AppleClamshellState -d 1 | grep -q '\"AppleClamshellState\" = Yes'").ok else {
    print("Open the lid first."); exit(2)
}
sh("sudo -k") // a recently typed password must not make the checks below pass
let start = pmsetSaysOn()

check("app is in the menu bar", statusItem() != nil)
check("icon matches pmset", bothSay(on: start, within: 3))

for (name, click) in [("right-click", { clickIcon(.right) }), ("control-click", { clickIcon(holding: .maskControl) })] {
    click()
    check("\(name) opens the menu", waitUntil(1) { menuTitles() == ["Open at Login", "Quit"] })
    check("\(name) leaves the mode alone", pmsetSaysOn() == start)
    closeMenu()
}
for target in [!start, start] {
    clickIcon()
    check("one click turns it \(target ? "on" : "off")", bothSay(on: target, within: 1))
}
for target in [!start, start] {
    check("terminal can turn it \(target ? "on" : "off") without a password", terminalSet(target))
    check("icon follows the terminal", bothSay(on: target, within: 4))
}
// The icon has just refreshed, so it stays stale for the next 2 seconds and this click lands on the old picture.
_ = terminalSet(!start)
clickIcon()
check("a click flips what the icon showed, not a change it hadn't caught up with", bothSay(on: !start, within: 1))
_ = terminalSet(start)
check("other pmset commands still need a password", !sh("sudo -n /usr/bin/pmset -g").ok)
check("other sudo commands still need a password", !sh("sudo -n /usr/bin/true").ok)
check("ended in the mode it started in", pmsetSaysOn() == start)

print(failures == 0 ? "all passed" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
