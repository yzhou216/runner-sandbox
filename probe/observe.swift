// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: 0BSD OR CC0-1.0

// Posts the steps at the HID level, through every session tap, and prints
// their fields as the annotated session tap sees them, one line per tag.
// With "post X Y", only posts the steps for applications at X, Y, half a
// second apart.
import CoreGraphics
import Foundation

let arguments = CommandLine.arguments.dropFirst()
if arguments.first == "post", arguments.count == 3,
   let x = Double(arguments[arguments.startIndex + 1]),
   let y = Double(arguments[arguments.startIndex + 2]) {
    let location = CGPoint(x: x, y: y)
    CGWarpMouseCursorPosition(location)
    for step in steps where step.phase == 0 {
        Thread.sleep(forTimeInterval: 0.5)
        print("posting tag=\(step.tag) \(step.name)")
        event(step, at: location).post(tap: .cghidEventTap)
    }
    Thread.sleep(forTimeInterval: 1)
    exit(0)
}

var seen: [Int64: String] = [:]
let callback: CGEventTapCallBack = { _, type, event, _ in
    if type == .scrollWheel {
        let tag = event.getIntegerValueField(.eventSourceUserData)
        if tag != 0 { seen[tag] = fields(event) }
    }
    return Unmanaged.passUnretained(event)
}
guard let tap = CGEvent.tapCreate(
    tap: .cgAnnotatedSessionEventTap, place: .tailAppendEventTap, options: .listenOnly,
    eventsOfInterest: CGEventMask(1 << CGEventType.scrollWheel.rawValue),
    callback: callback, userInfo: nil)
else { print("cannot create the listening tap"); exit(2) }
CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)

DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
    for step in steps {
        let posted = event(step)
        FileHandle.standardError.write("posted tag=\(step.tag) \(fields(posted)) (\(step.name))\n".data(using: .utf8)!)
        posted.post(tap: .cghidEventTap)
    }
}
DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
    for step in steps {
        print("tag=\(step.tag) \(seen[step.tag] ?? "missing")")
    }
    exit(0)
}
CFRunLoopRun()
