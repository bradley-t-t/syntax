// window-shot <App.app> <out.png> [file ...]: opens the app, captures its front window once it exists, prints its AX state, quits it.
import AppKit
import ApplicationServices
let a = CommandLine.arguments
print("screen-recording", CGPreflightScreenCaptureAccess(), "accessibility", AXIsProcessTrusted())
if a.count < 3 { exit(0) }
let app = URL(fileURLWithPath: a[1]), out = a[2], files = a.dropFirst(3).map { URL(fileURLWithPath: $0) }
var pid: pid_t = 0; var observer: AXObserver?; var done = false
func windowID() -> Int? {
  let l = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as! [[String: Any]]
  return l.first { ($0["kCGWindowOwnerPID"] as? pid_t) == pid && ($0["kCGWindowLayer"] as? Int) == 0 && (($0["kCGWindowBounds"] as? [String: Double])?["Height"] ?? 0) > 100 }?["kCGWindowNumber"] as? Int
}
func shoot() {
  guard !done, let id = windowID() else { return }
  done = true
  let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); p.arguments = ["-x", "-o", "-l\(id)", out]
  try! p.run(); p.waitUntilExit()
  var v: CFTypeRef?; let e = AXUIElementCreateApplication(pid)
  let r = AXUIElementCopyAttributeValue(e, kAXWindowsAttribute as CFString, &v)
  print("window", id, "capture rc", p.terminationStatus, "ax rc", r.rawValue, "windows", (v as? [AXUIElement])?.count ?? 0)
  NSRunningApplication(processIdentifier: pid)?.terminate(); exit(p.terminationStatus)
}
let c = NSWorkspace.OpenConfiguration(); c.createsNewApplicationInstance = true
let handler: (NSRunningApplication?, Error?) -> Void = { r, e in DispatchQueue.main.async {
  guard let r else { print("launch failed", e as Any); exit(4) }
  pid = r.processIdentifier
  AXObserverCreate(pid, { _, _, _, _ in shoot() }, &observer)
  let el = AXUIElementCreateApplication(pid)
  for n in [kAXWindowCreatedNotification, kAXMainWindowChangedNotification, kAXFocusedWindowChangedNotification] { AXObserverAddNotification(observer!, el, n as CFString, nil) }
  CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer!), .defaultMode)
  shoot() } }
if files.isEmpty { NSWorkspace.shared.openApplication(at: app, configuration: c, completionHandler: handler) }
else { NSWorkspace.shared.open(files, withApplicationAt: app, configuration: c, completionHandler: handler) }
let recheck = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { _ in if pid != 0 { shoot() } }
DispatchQueue.main.asyncAfter(deadline: .now() + 20) {
  let l = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as! [[String: Any]]
  for w in l where (w["kCGWindowOwnerPID"] as? pid_t) == pid { print("seen", w["kCGWindowNumber"]!, w["kCGWindowLayer"]!, w["kCGWindowBounds"]!, w["kCGWindowIsOnscreen"] ?? 0, w["kCGWindowName"] ?? "-") }
  shoot(); print("no window in 20 s"); NSRunningApplication(processIdentifier: pid)?.terminate(); exit(5) }
CFRunLoopRun()
