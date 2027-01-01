import SwiftUI

func check() -> Bool {
  guard let p = Panel.find(), let ramp = Ramp(p.id), let start = p.read(16),
    let contrast = p.read(18)
  else { return false }
  print("Detected DELL U2723QE", start, contrast)
  let preview = ramp.apply(Tone(warmth: 10), to: p.id)
  let reset = ramp.apply(Tone(), to: p.id)
  print("Warmth, restore", preview, reset)
  let test = start > 0 ? start - 1 : 1
  let changed = p.set(16, test)
  let restored = p.set(16, start)
  print("Brightness, restore", changed as Any, restored as Any)
  return changed == test && restored == start && preview && reset
}
if CommandLine.arguments.contains("--check") { exit(check() ? 0 : 1) }

final class App: NSObject, NSApplicationDelegate {
  let model = Controls()
  let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
  lazy var window = NSWindow(
    contentViewController: NSHostingController(rootView: ControlsView(model: model)))

  func applicationDidFinishLaunching(_ notification: Notification) {
    status.button?.image = NSImage(
      systemSymbolName: "sun.max", accessibilityDescription: "MonitorControl Tone")
    status.button?.target = self
    status.button?.action = #selector(show)
    model.connect()
    window.title = "MonitorControl Tone"
    window.styleMask = [.titled, .closable]
    window.isReleasedWhenClosed = false
    window.center()
    if !CommandLine.arguments.contains("--background") { show() }
    NotificationCenter.default.addObserver(
      self, selector: #selector(changed), name: NSApplication.didChangeScreenParametersNotification,
      object: nil)
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(changed), name: NSWorkspace.screensDidWakeNotification, object: nil)
  }

  @objc func changed() {
    NSObject.cancelPreviousPerformRequests(
      withTarget: self, selector: #selector(refresh), object: nil)
    perform(#selector(refresh), with: nil, afterDelay: 1)
  }
  @objc func refresh() { model.connect() }
  @objc func show() {
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    if !CommandLine.arguments.contains("--background") { show() }
    return true
  }
  func applicationWillTerminate(_ notification: Notification) { model.restoreColor() }
}
let application = NSApplication.shared
let delegate = App()
application.delegate = delegate
application.run()
