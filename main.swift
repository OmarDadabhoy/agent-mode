import AppKit
import IOKit
import ServiceManagement

/// Agent mode is `pmset -a disablesleep 1`: the Mac stays awake, even with the lid closed.
/// Clicking the icon switches it. Right-clicking opens a small menu.
final class AgentMode: NSObject, NSApplicationDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()
    private let loginItem = NSMenuItem(title: "Open at Login", action: #selector(toggleLogin), keyEquivalent: "")
    // Just "Quit": "Quit Agent Mode" would read as turning the mode off, and quitting leaves it alone.
    private let quitItem = NSMenuItem(title: "Quit", action: #selector(quit), keyEquivalent: "q")
    private var shown: Bool?

    func applicationDidFinishLaunching(_: Notification) {
        menu.items = [loginItem, quitItem]
        for item in menu.items { item.target = self }
        statusItem.button?.target = self
        statusItem.button?.action = #selector(clicked)
        statusItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])

        refresh()
        // Picks up changes made in the terminal.
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.refresh() }.tolerance = 1
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showMenu()
        } else {
            toggleMode()
        }
    }

    private func showMenu() {
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        // Attached only while it is open; otherwise a plain click would open it too.
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    /// The live setting, straight from the kernel, so it is right no matter what changed it.
    private var isOn: Bool {
        let power = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        defer { IOObjectRelease(power) }
        return IORegistryEntryCreateCFProperty(power, "SleepDisabled" as CFString, nil, 0)?.takeRetainedValue() as? Bool ?? false
    }

    private func refresh() {
        let on = isOn
        guard on != shown else { return }
        shown = on
        let label = "Agent mode \(on ? "on" : "off")"
        statusItem.button?.image = NSImage(systemSymbolName: on ? "bolt.fill" : "moon.zzz", accessibilityDescription: label)
        statusItem.button?.toolTip = label
    }

    private func toggleMode() {
        // Flip what the icon shows, in case the terminal changed the setting since the last refresh.
        let value = shown == true ? "0" : "1"
        if !setDisableSleep(value), installSudoRule(), !setDisableSleep(value) {
            fail("pmset couldn't change the sleep setting.")
        }
        refresh()
    }

    private func setDisableSleep(_ value: String) -> Bool {
        let sudo = Process()
        sudo.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        sudo.arguments = ["-n", "/usr/bin/pmset", "-a", "disablesleep", value]
        sudo.standardError = FileHandle.nullDevice
        guard (try? sudo.run()) != nil else { return false }
        sudo.waitUntilExit()
        return sudo.terminationStatus == 0
    }

    /// Only needed while the rule is missing. macOS asks for the password; after that, switching never does.
    private func installSudoRule() -> Bool {
        let setup = Bundle.main.path(forResource: "setup", ofType: "sh")!
        let script = NSAppleScript(source: """
            do shell script "/bin/sh " & quoted form of "\(setup)" & " \(NSUserName())" \
            with prompt "Agent Mode needs your password once so it can switch sleep on and off." \
            with administrator privileges
            """)!
        var error: NSDictionary?
        script.executeAndReturnError(&error)
        guard let error else { return true }
        let userCancelled = error[NSAppleScript.errorNumber] as? Int == -128
        if !userCancelled { fail(error[NSAppleScript.errorMessage] as? String ?? "Setup failed.") }
        return false
    }

    @objc private func toggleLogin() {
        let app = SMAppService.mainApp
        do { try app.status == .enabled ? app.unregister() : app.register() } catch { fail(error.localizedDescription) }
    }

    /// Its own action because macOS adds an icon to anything wired to `terminate:`, which misaligns the menu.
    @objc private func quit() { NSApp.terminate(nil) }

    private func fail(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "Agent Mode"
        alert.informativeText = message
        NSApp.activate()
        alert.runModal()
    }
}

let delegate = AgentMode()
NSApplication.shared.delegate = delegate
NSApplication.shared.run()
