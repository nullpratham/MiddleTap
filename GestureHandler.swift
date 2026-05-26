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
