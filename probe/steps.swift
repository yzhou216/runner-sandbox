// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: 0BSD OR CC0-1.0

// Scroll events that imitate a wheel and a trackpad, shared by the probes.
import CoreGraphics

struct Step {
    let tag: Int64
    let name: String
    let units: CGScrollEventUnit
    let wheels: (Int32, Int32)
    // Fractional lines and pixels as acceleration leaves them, if set
    let fixed: (Double, Double)?
    let point: (Int64, Int64)?
    let phase: Int64
}

let steps = [
    Step(tag: 1, name: "plain notch", units: .line, wheels: (1, 0), fixed: nil, point: nil, phase: 0),
    Step(tag: 2, name: "slow notch", units: .line, wheels: (1, 0), fixed: (0.1, 0), point: (1, 0), phase: 0),
    Step(tag: 3, name: "fast spin", units: .line, wheels: (5, -2), fixed: (4.6, -1.3), point: (46, -13), phase: 0),
    Step(tag: 4, name: "trackpad", units: .pixel, wheels: (7, -25), fixed: nil, point: nil, phase: 1),
    Step(tag: 5, name: "tilt", units: .line, wheels: (0, 2), fixed: nil, point: nil, phase: 0),
    // Continuous but without a phase, as a mouse that scrolls in pixels
    Step(tag: 6, name: "pixels", units: .pixel, wheels: (30, 0), fixed: nil, point: nil, phase: 0),
]

let source = CGEventSource(stateID: .hidSystemState)

func event(_ step: Step, at location: CGPoint? = nil) -> CGEvent {
    let event = CGEvent(scrollWheelEvent2Source: source, units: step.units, wheelCount: 2,
                        wheel1: step.wheels.0, wheel2: step.wheels.1, wheel3: 0)!
    if let fixed = step.fixed {
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: fixed.0)
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2, value: fixed.1)
    }
    if let point = step.point {
        event.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: point.0)
        event.setIntegerValueField(.scrollWheelEventPointDeltaAxis2, value: point.1)
    }
    event.setIntegerValueField(.scrollWheelEventScrollPhase, value: step.phase)
    event.setIntegerValueField(.eventSourceUserData, value: step.tag)
    if let location { event.location = location }
    return event
}

func fields(_ event: CGEvent) -> String {
    func axis(_ line: CGEventField, _ fixed: CGEventField, _ point: CGEventField) -> String {
        let fraction = String(format: "%.4f", event.getDoubleValueField(fixed) + 0.0)
        return "\(event.getIntegerValueField(line))/\(fraction)/\(event.getIntegerValueField(point))"
    }
    let vertical = axis(.scrollWheelEventDeltaAxis1, .scrollWheelEventFixedPtDeltaAxis1, .scrollWheelEventPointDeltaAxis1)
    let horizontal = axis(.scrollWheelEventDeltaAxis2, .scrollWheelEventFixedPtDeltaAxis2, .scrollWheelEventPointDeltaAxis2)
    return "v=\(vertical) h=\(horizontal) cont=\(event.getIntegerValueField(.scrollWheelEventIsContinuous))"
}
