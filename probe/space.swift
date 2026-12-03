// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: 0BSD OR CC0-1.0

// Reads the active desktop from the window server, independently of yabai,
// and presses keys as the keyboard would:
//
//   space index              prints "index=N count=M" for the main display
//   space press DIGIT MODS   presses DIGIT with MODS, such as cmd or cmd,alt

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

let keyCodes: [Character: CGKeyCode] = ["1": 18, "2": 19, "3": 20, "4": 21, "5": 23, "6": 22]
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

func press(_ digit: Character, _ names: [String]) {
  guard let code = keyCodes[digit] else { fatalError("no key code for \(digit)") }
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
  post(source, code, true, held, modifier: false)
  post(source, code, false, held, modifier: false)
  for mod in mods.reversed() {
    held.remove(mod.flag)
    post(source, mod.code, false, held, modifier: true)
  }
}

func click(_ point: CGPoint) {
  let source = CGEventSource(stateID: .hidSystemState)
  for type in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] {
    guard let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: .left)
    else { fatalError("cannot create the mouse event") }
    event.post(tap: .cghidEventTap)
    usleep(200_000)
  }
}

let arguments = CommandLine.arguments
switch arguments.count > 1 ? arguments[1] : "" {
case "index":
  let (index, count) = desktops()
  print("index=\(index) count=\(count)")
case "press" where arguments.count == 4 && arguments[2].count == 1:
  press(arguments[2].first!, arguments[3].split(separator: ",").map(String.init))
case "screen":
  let bounds = CGDisplayBounds(CGMainDisplayID())
  print("\(Int(bounds.width)) \(Int(bounds.height))")
case "click" where arguments.count == 4:
  guard let x = Double(arguments[2]), let y = Double(arguments[3]) else { exit(2) }
  click(CGPoint(x: x, y: y))
default:
  FileHandle.standardError.write(
    "usage: space index | space press DIGIT MODS | space screen | space click X Y\n".data(using: .utf8)!)
  exit(2)
}
