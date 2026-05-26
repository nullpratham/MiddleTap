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
