import Cocoa

// A per-screen shade keeps software dimming independent of the RGB transfer table.
final class Dimmer {
  private var shade: NSWindow?

  func update(_ panel: Panel?, level: Double) {
    guard let panel, panel.online, level < 100,
      CGDisplayIsInMirrorSet(panel.id) == 0,
      let screen = NSScreen.screens.first(where: {
        $0.deviceDescription[.init("NSScreenNumber")] as? UInt32 == panel.id
      })
    else {
      shade?.orderOut(nil)
      shade = nil
      return
    }
    if shade == nil {
      let window = NSWindow(
        contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
      window.backgroundColor = .black
      window.isOpaque = false
      window.hasShadow = false
      window.ignoresMouseEvents = true
      window.collectionBehavior = [
        .stationary, .canJoinAllSpaces, .ignoresCycle, .fullScreenAuxiliary,
      ]
      window.level = .init(rawValue: Int(CGShieldingWindowLevel()))
      shade = window
    }
    shade?.setFrame(screen.frame, display: true)
    shade?.alphaValue = min(0.8, max(0, 1 - level / 100))
    shade?.orderFrontRegardless()
  }
}
