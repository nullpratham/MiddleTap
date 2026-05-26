// No imports! This bypasses the broken SDK.

// --- 1. Private Bridging Symbols ---

@_silgen_name("dlopen")
func sys_dlopen(_ name: UnsafePointer<Int8>, _ flags: Int32) -> UnsafeMutableRawPointer?

@_silgen_name("objc_getClass")
func sys_objc_getClass(_ name: UnsafePointer<Int8>) -> UnsafeMutableRawPointer?

@_silgen_name("sel_registerName")
func sys_sel_registerName(_ name: UnsafePointer<Int8>) -> UnsafeMutableRawPointer?

// Separate declarations for different argument counts to satisfy Swift's type checker
@_silgen_name("objc_msgSend")
func sys_objc_msgSend0(_ obj: UnsafeMutableRawPointer?, _ sel: UnsafeMutableRawPointer?) -> UnsafeMutableRawPointer?

@_silgen_name("objc_msgSend")
func sys_objc_msgSend1(_ obj: UnsafeMutableRawPointer?, _ sel: UnsafeMutableRawPointer?, _ p1: UnsafeMutableRawPointer?) -> UnsafeMutableRawPointer?

@_silgen_name("objc_msgSend")
func sys_objc_msgSend_float(_ obj: UnsafeMutableRawPointer?, _ sel: UnsafeMutableRawPointer?, _ f1: Double) -> UnsafeMutableRawPointer?

@_silgen_name("objc_msgSend")
func sys_objc_msgSend_int(_ obj: UnsafeMutableRawPointer?, _ sel: UnsafeMutableRawPointer?, _ i1: Int) -> UnsafeMutableRawPointer?

// --- 2. Load Core Frameworks ---

let appkit_handle = sys_dlopen("/System/Library/Frameworks/AppKit.framework/AppKit", 2)
let _ = sys_dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", 2)
let _ = sys_dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", 2)

// --- 3. Objective-C Helpers ---

func getClass(_ name: String) -> UnsafeMutableRawPointer? {
    return name.withCString { sys_objc_getClass($0) }
}

func getSel(_ name: String) -> UnsafeMutableRawPointer? {
    return name.withCString { sys_sel_registerName($0) }
}

func nsString(_ str: String) -> UnsafeMutableRawPointer? {
    let cls = getClass("NSString")
    let sel = getSel("stringWithUTF8String:")
    return str.withCString { sys_objc_msgSend1(cls, sel, UnsafeMutableRawPointer(mutating: $0)) }
}

// --- 4. Gesture Detection Structures ---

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

typealias MTDeviceRef = UnsafeMutableRawPointer
typealias MTCallback = @convention(c) (MTDeviceRef, UnsafeMutableRawPointer, Int32, Double, Int32) -> Int32

@_silgen_name("MTDeviceCreateDefault")
func MTDeviceCreateDefault() -> MTDeviceRef?

@_silgen_name("MTRegisterContactFrameCallback")
func MTRegisterContactFrameCallback(_ device: MTDeviceRef, _ callback: MTCallback)

@_silgen_name("MTDeviceStart")
func MTDeviceStart(_ device: MTDeviceRef, _ i: Int32)

// --- 5. Middle Click Logic ---

struct CGPoint { var x: Double; var y: Double }

@_silgen_name("CGEventCreate")
func CGEventCreate(_ src: UnsafeMutableRawPointer?) -> UnsafeMutableRawPointer?
@_silgen_name("CGEventGetLocation")
func CGEventGetLocation(_ event: UnsafeMutableRawPointer?) -> CGPoint
@_silgen_name("CGEventCreateMouseEvent")
func CGEventCreateMouseEvent(_ src: UnsafeMutableRawPointer?, _ type: UInt32, _ pos: CGPoint, _ btn: UInt32) -> UnsafeMutableRawPointer?
@_silgen_name("CGEventPost")
func CGEventPost(_ tap: UInt32, _ event: UnsafeMutableRawPointer?)
@_silgen_name("CFRelease")
func CFRelease(_ obj: UnsafeMutableRawPointer?)

var lastFingers = 0
var startTime: Double = 0
var startX: Float = 0
var startY: Float = 0
var isSwipe = false

let mtCallback: MTCallback = { (device, contactsRaw, count, ts, frame) in
    let currentFingers = Int(count)
    let contacts = contactsRaw.assumingMemoryBound(to: MTContact.self)
    
    if currentFingers > 0 {
        if lastFingers == 0 {
            startTime = ts
            isSwipe = false
            startX = contacts[0].normalizedX
            startY = contacts[0].normalizedY
        }
        
        if !isSwipe {
            let dx = contacts[0].normalizedX - startX
            let dy = contacts[0].normalizedY - startY
            if (dx*dx + dy*dy) > 0.0016 { isSwipe = true }
        }
    } else {
        if lastFingers == 3 && !isSwipe && (ts - startTime) < 0.3 {
            triggerMiddleClick()
        }
    }
    
    lastFingers = currentFingers
    return 0
}

func triggerMiddleClick() {
    let dummy = CGEventCreate(nil)
    if dummy == nil { return }
    let loc = CGEventGetLocation(dummy)
    CFRelease(dummy)
    
    let down = CGEventCreateMouseEvent(nil, 25, loc, 2)
    let up = CGEventCreateMouseEvent(nil, 26, loc, 2)
    if down != nil && up != nil {
        CGEventPost(0, down!)
        CGEventPost(0, up!)
        CFRelease(down!)
        CFRelease(up!)
    }
}

// --- 6. Main UI (Menu Bar) ---

func createMenuBar() {
    let applicationClass = getClass("NSApplication")
    let app = sys_objc_msgSend0(applicationClass, getSel("sharedApplication"))
    let _ = sys_objc_msgSend_int(app, getSel("setActivationPolicy:"), 1)
    
    let statusBarClass = getClass("NSStatusBar")
    let bar = sys_objc_msgSend0(statusBarClass, getSel("systemStatusBar"))
    let item = sys_objc_msgSend_float(bar, getSel("statusItemWithLength:"), -1.0)
    
    let btn = sys_objc_msgSend0(item, getSel("button"))
    let _ = sys_objc_msgSend1(btn, getSel("setTitle:"), nsString("⚪️⚪️⚪️"))
    
    let menuClass = getClass("NSMenu")
    let menu = sys_objc_msgSend0(sys_objc_msgSend0(menuClass, getSel("alloc")), getSel("init"))
    
    let menuItemClass = getClass("NSMenuItem")
    let quitItem = sys_objc_msgSend0(sys_objc_msgSend0(menuItemClass, getSel("alloc")), getSel("init"))
    let _ = sys_objc_msgSend1(quitItem, getSel("setTitle:"), nsString("Quit MiddleTap"))
    let _ = sys_objc_msgSend1(quitItem, getSel("setSelector:"), getSel("terminate:"))
    let _ = sys_objc_msgSend1(quitItem, getSel("setKeyEquivalent:"), nsString("q"))
    
    let _ = sys_objc_msgSend1(menu, getSel("addItem:"), quitItem)
    let _ = sys_objc_msgSend1(item, getSel("setMenu:"), menu)
    
    if let device = MTDeviceCreateDefault() {
        MTRegisterContactFrameCallback(device, mtCallback)
        MTDeviceStart(device, 0)
    }
    
    let _ = sys_objc_msgSend0(app, getSel("run"))
}

if appkit_handle != nil {
    createMenuBar()
} else {
    print("Error: Could not load AppKit")
}
