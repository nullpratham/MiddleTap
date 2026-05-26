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
