@_silgen_name("objc_getClass")
func objc_getClass(_ name: UnsafePointer<Int8>) -> UnsafeMutableRawPointer?
@_silgen_name("sel_registerName")
func sel_registerName(_ name: UnsafePointer<Int8>) -> UnsafeMutableRawPointer?
@_silgen_name("objc_msgSend")
func objc_msgSend(_ obj: UnsafeMutableRawPointer?, _ sel: UnsafeMutableRawPointer?) -> UnsafeMutableRawPointer?

let name = "NSApplication"
let appClass = objc_getClass(name)
if appClass != nil {
    print("Success: Loaded NSApplication without imports")
} else {
    print("Failed")
}
