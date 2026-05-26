import Foundation
import CoreGraphics
import AppKit

// --- 1. Bridge to Private MultitouchSupport.framework via dlopen ---

typealias MTDeviceRef = UnsafeMutableRawPointer

struct MTContact {
    var frame: Int32
    var timestamp: Double
    var identifier: Int32
    var state: Int32
    var finger: Int32
    var hand: Int32
    var normalizedX: Float
    var normalizedY: Float
    var positionX: Float
    var positionY: Float
    var velocityX: Float
    var velocityY: Float
    var diameterX: Float
    var diameterY: Float
    var orientation: Float
    var ellipseMajor: Float
    var ellipseMinor: Float
    var aspect: Float
    var area: Float
    var unknown1: Int32
}

typealias MTContactFrameCallback = @convention(c) (MTDeviceRef, UnsafeMutablePointer<MTContact>, Int32, Double, Int32) -> Int32

private var handle: UnsafeMutableRawPointer? = nil
private var _MTDeviceCreateDefault: (@convention(c) () -> MTDeviceRef?)? = nil
private var _MTDeviceStart: (@convention(c) (MTDeviceRef, Int32) -> Void)? = nil
private var _MTRegisterContactFrameCallback: (@convention(c) (MTDeviceRef, MTContactFrameCallback) -> Void)? = nil
private var _MTDeviceIsBuiltIn: (@convention(c) (MTDeviceRef) -> Bool)? = nil

func loadMultitouchSupport() -> Bool {
    handle = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW)
    guard let handle = handle else { return false }
    
    func load<T>(_ name: String) -> T? {
        guard let sym = dlsym(handle, name) else { return nil }
        return unsafeBitCast(sym, to: T.self)
    }
    
    _MTDeviceCreateDefault = load("MTDeviceCreateDefault")
    _MTDeviceStart = load("MTDeviceStart")
    _MTRegisterContactFrameCallback = load("MTRegisterContactFrameCallback")
    _MTDeviceIsBuiltIn = load("MTDeviceIsBuiltIn")
    
    return _MTDeviceCreateDefault != nil
}

func MTDeviceCreateDefault() -> MTDeviceRef? { return _MTDeviceCreateDefault?() }
func MTDeviceStart(_ device: MTDeviceRef, _ unknown: Int32) { _MTDeviceStart?(device, unknown) }
func MTRegisterContactFrameCallback(_ device: MTDeviceRef, _ callback: MTContactFrameCallback) { _MTRegisterContactFrameCallback?(device, callback) }
func MTDeviceIsBuiltIn(_ device: MTDeviceRef) -> Bool { return _MTDeviceIsBuiltIn?(device) ?? false }

// --- 2. Gesture Handler and Click Detection ---

class GestureHandler {
    static let shared = GestureHandler()
    private var lastFingerCount = 0
    private var tapStartTime: Double = 0
    private var isPotentialTap = false
    private let tapThreshold: Double = 0.25 
    
    func handleContacts(count: Int32) {
        let fingerCount = Int(count)
        if fingerCount == 3 && lastFingerCount != 3 {
            tapStartTime = Date().timeIntervalSince1970
            isPotentialTap = true
        } else if fingerCount == 0 && lastFingerCount == 3 {
            let duration = Date().timeIntervalSince1970 - tapStartTime
            if isPotentialTap && duration < tapThreshold { triggerMiddleClick() }
            isPotentialTap = false
        } else if fingerCount > 0 && fingerCount != 3 {
            isPotentialTap = false
        }
        lastFingerCount = fingerCount
    }
    
    private func triggerMiddleClick() {
        guard let event = CGEvent(source: nil, mouseEvent: .leftMouseDown, mouseCursorPosition: .zero, mouseButton: .left) else { return }
        let location = event.location
        let middleDown = CGEvent(mouseEventSource: nil, mouseType: .otherMouseDown, mouseCursorPosition: location, mouseButton: .center)
        let middleUp = CGEvent(mouseEventSource: nil, mouseType: .otherMouseUp, mouseCursorPosition: location, mouseButton: .center)
        middleDown?.post(tap: .cghidEventTap)
        middleUp?.post(tap: .cghidEventTap)
        print("Middle Click Synthesized!")
    }
}

// --- 3. Main Entry Point ---

func checkPermissions() -> Bool {
    let options: [String: Any] = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
    return AXIsProcessTrustedWithOptions(options as CFDictionary)
}

print("--- MiddleTap for macOS ---")
if !loadMultitouchSupport() { print("Error: Failed to load MultitouchSupport."); exit(1) }
if !checkPermissions() { print("Please grant Accessibility permission for this tool."); }

guard let device = MTDeviceCreateDefault() else { print("No trackpad found."); exit(1) }
let callback: MTContactFrameCallback = { (device, contacts, count, ts, frame) in
    GestureHandler.shared.handleContacts(count: count)
    return 0
}
MTRegisterContactFrameCallback(device, callback)
MTDeviceStart(device, 0)
print("MiddleTap running. 3-finger tap = middle click.")
RunLoop.main.run()
