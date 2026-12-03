// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: 0BSD OR CC0-1.0

// Reads the desktop from the window server, independently of yabai, and
// drives the keyboard and the mouse as the hardware would:
//
//   desk index                 prints "index=N count=M" for the main display
//   desk press KEY MODS        presses KEY, such as j, return, quote or f11,
//                              with MODS, such as cmd or cmd,alt, or - for none
//   desk screen                prints the width and height of the main display
//   desk click X Y             clicks at X, Y
//   desk drag X1 Y1 X2 Y2      drags with the left button from X1, Y1 to X2, Y2
//   desk locked                prints "locked=1" while the screen is locked
//   desk windows OWNER         prints the on-screen windows of OWNER, one per
//                              line, as "layer name"

import CoreGraphics
import Foundation

let skylight = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW)

func symbol<T>(_ names: [String], _ type: T.Type) -> T {
  for name in names {
    if let pointer = dlsym(skylight, name) {
      return unsafeBitCast(pointer, to: type)
    }
  }
  fatalError("none of \(names) in SkyLight")
}

typealias MainConnectionID = @convention(c) () -> Int32
typealias GetActiveSpace = @convention(c) (Int32) -> UInt64
typealias CopyManagedDisplaySpaces = @convention(c) (Int32) -> Unmanaged<CFArray>

func desktops() -> (index: Int, count: Int) {
  let connection = symbol(["SLSMainConnectionID", "CGSMainConnectionID"], MainConnectionID.self)()
  let active = symbol(["SLSGetActiveSpace", "CGSGetActiveSpace"], GetActiveSpace.self)(connection)
  let displays =
    symbol(["SLSCopyManagedDisplaySpaces", "CGSCopyManagedDisplaySpaces"], CopyManagedDisplaySpaces.self)(
      connection
    ).takeRetainedValue() as NSArray as? [[String: Any]] ?? []
  // Desktops of the first display, without fullscreen spaces (type 4)
  let spaces = (displays.first?["Spaces"] as? [[String: Any]] ?? []).filter {
    ($0["type"] as? Int ?? 0) == 0
  }
  let ids = spaces.compactMap {
    (($0["ManagedSpaceID"] ?? $0["id64"]) as? NSNumber)?.uint64Value
  }
  return ((ids.firstIndex(of: active) ?? -1) + 1, ids.count)
}

// Virtual key codes of the ANSI layout (kVK_ANSI_* and kVK_*)
let keyCodes: [String: CGKeyCode] = [
  "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9,
  "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17,
  "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "equal": 24, "9": 25,
  "7": 26, "minus": 27, "8": 28, "0": 29, "o": 31, "u": 32, "i": 34, "p": 35,
  "return": 36, "l": 37, "j": 38, "quote": 39, "k": 40, "semicolon": 41,
  "comma": 43, "n": 45, "m": 46, "period": 47, "tab": 48, "space": 49,
  "escape": 53, "f11": 103, "left": 123, "right": 124, "down": 125, "up": 126,
]
// Keys that a keyboard sends with the fn flag, as skhd expects of them
let fnKeys: Set<CGKeyCode> = [103, 123, 124, 125, 126]
let modifiers: [String: (code: CGKeyCode, flag: CGEventFlags)] = [
  "cmd": (55, .maskCommand),
  "alt": (58, .maskAlternate),
  "ctrl": (59, .maskControl),
  "shift": (56, .maskShift),
]

func post(_ source: CGEventSource?, _ code: CGKeyCode, _ down: Bool, _ flags: CGEventFlags, modifier: Bool) {
  guard let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else {
    fatalError("cannot create the event for key \(code)")
  }
  if modifier {
    event.type = .flagsChanged
  }
  event.flags = flags
  event.post(tap: .cghidEventTap)
  usleep(30_000)
}

func press(_ key: String, _ names: [String]) {
  guard let code = keyCodes[key] else { fatalError("no key code for \(key)") }
  let source = CGEventSource(stateID: .hidSystemState)
  var held: CGEventFlags = []
  let mods = names.map { name -> (code: CGKeyCode, flag: CGEventFlags) in
    guard let mod = modifiers[name] else { fatalError("unknown modifier \(name)") }
    return mod
  }
  for mod in mods {
    held.insert(mod.flag)
    post(source, mod.code, true, held, modifier: true)
  }
  let flags = fnKeys.contains(code) ? held.union(.maskSecondaryFn) : held
  post(source, code, true, flags, modifier: false)
  post(source, code, false, flags, modifier: false)
  for mod in mods.reversed() {
    held.remove(mod.flag)
    post(source, mod.code, false, held, modifier: true)
  }
}

func mouse(_ type: CGEventType, _ point: CGPoint) {
  let source = CGEventSource(stateID: .hidSystemState)
  guard let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: .left)
  else { fatalError("cannot create the mouse event") }
  event.post(tap: .cghidEventTap)
}

func click(_ point: CGPoint) {
  for type in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] {
    mouse(type, point)
    usleep(200_000)
  }
}

func drag(_ from: CGPoint, _ to: CGPoint) {
  mouse(.mouseMoved, from)
  usleep(300_000)
  mouse(.leftMouseDown, from)
  usleep(300_000)
  for step in 1...20 {
    let t = CGFloat(step) / 20
    mouse(.leftMouseDragged, CGPoint(x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t))
    usleep(30_000)
  }
  usleep(300_000)
  mouse(.leftMouseUp, to)
}

func numbers(_ strings: ArraySlice<String>) -> [Double] {
  strings.map { string in
    guard let value = Double(string) else { exit(2) }
    return value
  }
}

let arguments = CommandLine.arguments
switch arguments.count > 1 ? arguments[1] : "" {
case "index":
  let (index, count) = desktops()
  print("index=\(index) count=\(count)")
case "press" where arguments.count == 4:
  press(arguments[2], arguments[3] == "-" ? [] : arguments[3].split(separator: ",").map(String.init))
case "screen":
  let bounds = CGDisplayBounds(CGMainDisplayID())
  print("\(Int(bounds.width)) \(Int(bounds.height))")
case "click" where arguments.count == 4:
  let point = numbers(arguments[2...3])
  click(CGPoint(x: point[0], y: point[1]))
case "drag" where arguments.count == 6:
  let points = numbers(arguments[2...5])
  drag(CGPoint(x: points[0], y: points[1]), CGPoint(x: points[2], y: points[3]))
case "locked":
  let session = CGSessionCopyCurrentDictionary() as? [String: Any] ?? [:]
  print("locked=\((session["CGSSessionScreenIsLocked"] as? Bool ?? false) ? 1 : 0)")
case "windows" where arguments.count == 3:
  let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
  for window in list where window[kCGWindowOwnerName as String] as? String == arguments[2] {
    print("\(window[kCGWindowLayer as String] as? Int ?? 0) \(window[kCGWindowName as String] as? String ?? "")")
  }
default:
  FileHandle.standardError.write(
    """
    usage: desk index | desk press KEY MODS | desk screen | desk click X Y |
           desk drag X1 Y1 X2 Y2 | desk locked | desk windows OWNER

    """.data(using: .utf8)!)
  exit(2)
}
