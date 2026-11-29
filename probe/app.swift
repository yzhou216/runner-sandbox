// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: 0BSD OR CC0-1.0

// Shows an AppKit view and a WebKit view side by side, posts the wheel steps
// over each, and prints what each one receives.
import AppKit
import WebKit

func say(_ line: String) {
    print(line)
    fflush(stdout)
}

final class Logger: NSView {
    override func scrollWheel(with event: NSEvent) {
        let tag = event.cgEvent?.getIntegerValueField(.eventSourceUserData) ?? -1
        say("appkit tag=\(tag) deltaY=\(event.deltaY) scrollingDeltaY=\(event.scrollingDeltaY) deltaX=\(event.deltaX) scrollingDeltaX=\(event.scrollingDeltaX) precise=\(event.hasPreciseScrollingDeltas)")
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.systemTeal.setFill()
        dirtyRect.fill()
    }
}

final class Messages: NSObject, WKScriptMessageHandler {
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        say("webkit \(message.body)")
    }
}

let page = """
<!doctype html>
<body style="margin: 0; width: 100000px; height: 100000px; background: linear-gradient(white, gray)">
<script>
let count = 0;
addEventListener('wheel', event => {
  const n = ++count, x = scrollX, y = scrollY;
  webkit.messageHandlers.log.postMessage(`wheel ${n} deltaY=${event.deltaY} deltaX=${event.deltaX} deltaMode=${event.deltaMode}`);
  [400, 1500].forEach(delay => setTimeout(() => webkit.messageHandlers.log.postMessage(`scrolled ${n} after ${delay} ms by y=${scrollY - y} x=${scrollX - x}`), delay));
}, {passive: true});
</script>
</body>
"""

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let frame = NSRect(x: 0, y: 0, width: 400, height: 400)
let window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 800, height: 400),
                      styleMask: [.titled], backing: .buffered, defer: false)
let content = NSView(frame: NSRect(x: 0, y: 0, width: 800, height: 400))
let logger = Logger(frame: frame)
let configuration = WKWebViewConfiguration()
let messages = Messages()
configuration.userContentController.add(messages, name: "log")
let web = WKWebView(frame: NSRect(x: 400, y: 0, width: 400, height: 400), configuration: configuration)
content.addSubview(logger)
content.addSubview(web)
window.contentView = content
window.makeKeyAndOrderFront(nil)
app.activate(ignoringOtherApps: true)
web.loadHTMLString(page, baseURL: nil)

// Global coordinates have their origin at the top left of the main screen
func center(of view: NSView) -> CGPoint {
    let rect = view.window!.convertToScreen(view.convert(view.bounds, to: nil))
    let height = NSScreen.screens[0].frame.height
    return CGPoint(x: rect.midX, y: height - rect.midY)
}

func screenshot() {
    let shot = Process()
    shot.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    shot.arguments = ["-x", CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "/tmp/app.png"]
    try? shot.run()
    shot.waitUntilExit()
}

// Posts from another thread, so that the main thread keeps delivering events
DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
    window.makeFirstResponder(web)
    let targets = [("AppKit", center(of: logger)), ("WebKit", center(of: web))]
    DispatchQueue.global().async {
        for (label, location) in targets {
            CGWarpMouseCursorPosition(location)
            say("posting over \(label) at \(location)")
            for step in steps where step.phase == 0 {
                Thread.sleep(forTimeInterval: 0.8)
                say("posting tag=\(step.tag) \(step.name)")
                event(step, at: location).post(tap: .cghidEventTap)
            }
            Thread.sleep(forTimeInterval: 0.8)
        }
        DispatchQueue.main.async {
            screenshot()
            exit(0)
        }
    }
}
app.run()
