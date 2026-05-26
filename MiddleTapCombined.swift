import Foundation

// --- Bridge to Private MultitouchSupport.framework via dlopen ---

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

// Function pointers
private var _MTDeviceCreateDefault: (@convention(c) () -> MTDeviceRef?)? = nil
private var _MTDeviceStart: (@convention(c) (MTDeviceRef, Int32) -> Void)? = nil
private var _MTRegisterContactFrameCallback: (@convention(c) (MTDeviceRef, MTContactFrameCallback) -> Void)? = nil
private var _MTDeviceIsBuiltIn: (@convention(c) (MTDeviceRef) -> Bool)? = nil

func loadMultitouchSupport() -> Bool {
    handle = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW)
    guard let handle = handle else {
        print("Error: Could not load MultitouchSupport.framework")
        return false
    }
    
    func load<T>(_ name: String) -> T? {
        guard let sym = dlsym(handle, name) else {
            print("Warning: Symbol \(name) not found")
            return nil
        }
        return unsafeBitCast(sym, to: T.self)
    }
    
    _MTDeviceCreateDefault = load("MTDeviceCreateDefault")
    _MTDeviceStart = load("MTDeviceStart")
    _MTRegisterContactFrameCallback = load("MTRegisterContactFrameCallback")
    _MTDeviceIsBuiltIn = load("MTDeviceIsBuiltIn")
    
    return _MTDeviceCreateDefault != nil && _MTDeviceStart != nil && _MTRegisterContactFrameCallback != nil
}

func MTDeviceCreateDefault() -> MTDeviceRef? {
    return _MTDeviceCreateDefault?()
}

func MTDeviceStart(_ device: MTDeviceRef, _ unknown: Int32) {
    _MTDeviceStart?(device, unknown)
}

func MTRegisterContactFrameCallback(_ device: MTDeviceRef, _ callback: @convention(c) (MTDeviceRef, UnsafeMutablePointer<MTContact>, Int32, Double, Int32) -> Int32) {
    _MTRegisterContactFrameCallback?(device, callback)
}

func MTDeviceIsBuiltIn(_ device: MTDeviceRef) -> Bool {
    return _MTDeviceIsBuiltIn?(device) ?? false
}
import Foundation
import CoreGraphics
import AppKit

class GestureHandler {
    static let shared = GestureHandler()
    
    private var lastFingerCount = 0
    private var tapStartTime: Double = 0
    private var isPotentialTap = false
    private let tapThreshold: Double = 0.25 // 250ms max for a tap
    
    func handleContacts(device: MTDeviceRef, contacts: UnsafeMutablePointer<MTContact>, count: Int32) {
        let fingerCount = Int(count)
        
        // Use the middle click logic: 3 fingers detected -> all released -> trigger.
        if fingerCount == 3 && lastFingerCount != 3 {
            // Started a 3-finger touch
            tapStartTime = Date().timeIntervalSince1970
            isPotentialTap = true
        } else if fingerCount == 0 && lastFingerCount == 3 {
            // Released all fingers
            let duration = Date().timeIntervalSince1970 - tapStartTime
            if isPotentialTap && duration < tapThreshold {
                triggerMiddleClick()
            }
            isPotentialTap = false
        } else if fingerCount > 0 && fingerCount != 3 {
            // Any other number of fingers cancels the 3-finger tap
            isPotentialTap = false
        }
        
        lastFingerCount = fingerCount
    }
    
    private func triggerMiddleClick() {
        // Get current mouse position
        let currentPos = NSEvent.mouseLocation
        // Note: NSEvent coordinate system is bottom-left, but CGEvent uses top-left.
        // However, CGEvent(mouseEventSource:nil, ...) expects screen coordinates which are top-left?
        // Actually, we can just use the current mouse position from CGEvent.
        
        // Higher-level approach: use CGEvent directly
        let source = CGEventSource(stateID: .hidSystemState)
        
        // We need the location in global display coordinates (top-left)
        // NSEvent.mouseLocation is bottom-left. We can convert or just use nil to let system handle it?
        // Best way: get current cursor position via CGEvent
        guard let event = CGEvent(source: source, mouseEvent: .leftMouseDown, mouseCursorPosition: .zero, mouseButton: .left) else { return }
        let location = event.location
        
        // Post Middle Down
        let middleDown = CGEvent(mouseEventSource: nil, mouseType: .otherMouseDown, mouseCursorPosition: location, mouseButton: .center)
        // Post Middle Up
        let middleUp = CGEvent(mouseEventSource: nil, mouseType: .otherMouseUp, mouseCursorPosition: location, mouseButton: .center)
        
        middleDown?.post(tap: .cghidEventTap)
        middleUp?.post(tap: .cghidEventTap)
        
        print("Middle click triggered!")
    }
}

// C-compatible callback wrapper
func multitouchCallback(device: MTDeviceRef, contacts: UnsafeMutablePointer<MTContact>, count: Int32, timestamp: Double, frame: Int32) -> Int32 {
    GestureHandler.shared.handleContacts(device: device, contacts: contacts, count: count)
    return 0
}
import Foundation
import AppKit

// Check for Accessibility permissions
func checkPermissions() -> Bool {
    let options: [String: Any] = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
    return AXIsProcessTrustedWithOptions(options as CFDictionary)
}

print("--- MiddleTap for M1 MacBook ---")

if !loadMultitouchSupport() {
    print("Error: Failed to load the MultitouchSupport private framework.")
    exit(1)
}

if !checkPermissions() {
    print("-----------------------------------------------------------------")
    print("ACTION REQUIRED: Accessibility permissions are missing.")
    print("Please go to: System Settings > Privacy & Security > Accessibility")
    print("And grant permission to this app (or the terminal running it).")
    print("The app will continue but middle-click won't work until permission is granted.")
    print("-----------------------------------------------------------------")
}

// 1. Get the default device
guard let device = MTDeviceCreateDefault() else {
    print("Error: Could not find trackpad device.")
    exit(1)
}

print("Trackpad found: \(MTDeviceIsBuiltIn(device) ? "Built-in" : "External")")

// 2. Register the callback
// Swift callback for the private C function
let callback: @convention(c) (MTDeviceRef, UnsafeMutablePointer<MTContact>, Int32, Double, Int32) -> Int32 = { (device, contacts, count, timestamp, frame) in
    // Forward the callback to our Swift handler
    GestureHandler.shared.handleContacts(device: device, contacts: contacts, count: count)
    return 0
}

MTRegisterContactFrameCallback(device, callback)

// 3. Start the device
MTDeviceStart(device, 0)

print("MiddleTap is now running. Tap with 3 fingers to middle-click.")
print("Keep this terminal open, or use 'Control + C' to quit.")

// 4. Run the main loop
RunLoop.main.run()
