import Darwin // We need Darwin for dlopen, but Darwin usually works even if the SDK is partially broken.
// Alternatively, @_silgen_name("dlopen")

@_silgen_name("dlopen")
func dlopen(_ name: UnsafePointer<Int8>, _ flags: Int32) -> UnsafeMutableRawPointer?
@_silgen_name("objc_getClass")
func objc_getClass(_ name: UnsafePointer<Int8>) -> UnsafeMutableRawPointer?

let handle = dlopen("/System/Library/Frameworks/AppKit.framework/AppKit", 2)
if handle != nil {
    let name = "NSApplication"
    let appClass = objc_getClass(name)
    if appClass != nil {
        print("Success: Loaded AppKit and found NSApplication")
    } else {
        print("Failed to find NSApplication")
    }
} else {
    print("Failed to dlopen AppKit")
}
