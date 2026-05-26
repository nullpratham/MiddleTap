import os
import sys
import time
import ctypes
import math
from ctypes import CFUNCTYPE, POINTER, Structure, c_float, c_int, c_double, c_void_p, c_uint32, c_bool, c_char_p

# --- 1. Load System Frameworks ---

try:
    mt = ctypes.CDLL("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport")
    cg = ctypes.CDLL("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics")
    ax = ctypes.CDLL("/System/Library/Frameworks/ApplicationServices.framework/Frameworks/HIServices.framework/HIServices")
    objc = ctypes.CDLL("/usr/lib/libobjc.A.dylib")
    appkit = ctypes.CDLL("/System/Library/Frameworks/AppKit.framework/AppKit")
    foundation = ctypes.CDLL("/System/Library/Frameworks/Foundation.framework/Foundation")
except Exception as e:
    print(f"Error: Could not load required frameworks: {e}")
    sys.exit(1)

# --- 2. Objective-C Runtime Helpers ---

objc.objc_getClass.restype = c_void_p
objc.sel_registerName.restype = c_void_p
objc.objc_msgSend.restype = c_void_p
# Do NOT set argtypes for objc_msgSend to allow variadic arguments on ARM64
objc.objc_msgSend.argtypes = None 

objc.objc_allocateClassPair.restype = c_void_p
objc.objc_allocateClassPair.argtypes = [c_void_p, c_char_p, c_int]
objc.class_addMethod.restype = c_bool
objc.objc_registerClassPair.argtypes = [c_void_p]

def msg(obj, selector, *args):
    if isinstance(obj, str):
        obj = objc.objc_getClass(obj.encode('utf-8'))
    if isinstance(selector, str):
        selector = objc.sel_registerName(selector.encode('utf-8'))
    
    # Process arguments
    processed_args = []
    for arg in args:
        if isinstance(arg, str):
            # Convert Python string to NSString
            processed_args.append(msg("NSString", "stringWithUTF8String:", arg.encode('utf-8')))
        elif isinstance(arg, float):
            processed_args.append(c_double(arg))
        elif isinstance(arg, int):
            processed_args.append(c_void_p(arg))
        else:
            processed_args.append(arg)
            
    return objc.objc_msgSend(c_void_p(obj), c_void_p(selector), *processed_args)

# --- 3. Types and Structs ---

class CGPoint(Structure):
    _fields_ = [("x", c_double), ("y", c_double)]

class MTContact(Structure):
    _fields_ = [
        ("frame", c_int), ("timestamp", c_double), ("identifier", c_int),
        ("state", c_int), ("finger", c_int), ("hand", c_int),
        ("normalizedX", c_float), ("normalizedY", c_float),
        ("positionX", c_float), ("positionY", c_float),
        ("velocityX", c_float), ("velocityY", c_float),
        ("diameterX", c_float), ("diameterY", c_float),
        ("orientation", c_float), ("ellipseMajor", c_float),
        ("ellipseMinor", c_float), ("aspect", c_float),
        ("area", c_float), ("unknown1", c_int),
    ]

MTDeviceRef = c_void_p
MTContactFrameCallback = CFUNCTYPE(c_int, MTDeviceRef, POINTER(MTContact), c_int, c_double, c_int)

mt.MTDeviceCreateDefault.restype = MTDeviceRef
mt.MTRegisterContactFrameCallback.argtypes = [MTDeviceRef, MTContactFrameCallback]
mt.MTDeviceStart.argtypes = [MTDeviceRef, c_int]

cg.CGEventCreate.restype = c_void_p
cg.CGEventGetLocation.restype = CGPoint
cg.CGEventCreateMouseEvent.restype = c_void_p

# --- 4. Gesture Handler Logic ---

class GestureHandler:
    def __init__(self):
        self.session_active = False
        self.start_time = 0
        self.start_positions = {}
        self.is_swipe = False
        self.session_finger_count = 0
        self.enabled = True
        self.max_tap_duration = 0.3
        self.swipe_threshold = 0.04

    def handle_contacts(self, contacts_ptr, count):
        if not self.enabled: return
        if count > 0:
            if not self.session_active:
                self.session_active = True
                self.start_time = time.time()
                self.session_finger_count = count
                self.start_positions = {contacts_ptr[i].identifier: (contacts_ptr[i].normalizedX, contacts_ptr[i].normalizedY) for i in range(count)}
                self.is_swipe = False
            else:
                if count > self.session_finger_count: self.session_finger_count = count
                if not self.is_swipe:
                    for i in range(count):
                        c = contacts_ptr[i]
                        if c.identifier in self.start_positions:
                            sx, sy = self.start_positions[c.identifier]
                            if math.sqrt((c.normalizedX-sx)**2 + (c.normalizedY-sy)**2) > self.swipe_threshold:
                                self.is_swipe = True; break
        else:
            if self.session_active:
                if self.session_finger_count == 3 and not self.is_swipe and (time.time() - self.start_time) < self.max_tap_duration:
                    self.trigger_middle_click()
                self.session_active = False

    def trigger_middle_click(self):
        dummy = cg.CGEventCreate(None)
        if not dummy: return
        location = cg.CGEventGetLocation(dummy)
        cg.CFRelease(dummy)
        down = cg.CGEventCreateMouseEvent(None, 25, location, 2)
        up = cg.CGEventCreateMouseEvent(None, 26, location, 2)
        if down and up:
            cg.CGEventPost(0, down); cg.CGEventPost(0, up)
            cg.CFRelease(down); cg.CFRelease(up)

handler = GestureHandler()
@MTContactFrameCallback
def mt_callback(device, contacts, count, timestamp, frame):
    handler.handle_contacts(contacts, count)
    return 0

# --- 5. Native Menu Bar UI ---

def create_menu_bar():
    app = msg("NSApplication", "sharedApplication")
    msg(app, "setActivationPolicy:", 1) # Accessory policy

    status_bar = msg("NSStatusBar", "systemStatusBar")
    # Using c_double for the length (-1.0)
    status_item = msg(status_bar, "statusItemWithLength:", -1.0)
    
    button = msg(status_item, "button")
    msg(button, "setTitle:", "⚪️⚪️⚪️")

    menu = msg("NSMenu", "alloc")
    msg(menu, "initWithTitle:", "MiddleTap")

    # --- Create Custom Restart Handler ---
    @CFUNCTYPE(None, c_void_p, c_void_p, c_void_p)
    def restart_callback(self_ptr, _cmd, sender):
        import subprocess
        try:
            # If we're in an app bundle, restart the bundle
            app_path = os.path.abspath(os.path.join(os.path.dirname(__file__), "../.."))
            if app_path.endswith(".app"):
                subprocess.Popen(["open", "-n", app_path])
            else:
                # Terminal mode: restart the python process
                os.execl(sys.executable, sys.executable, *sys.argv)
        except Exception as e:
            print(f"Restart failed: {e}")
        os._exit(0)

    # Register the class and method
    class_name = b"RestartHandler"
    base_class = objc.objc_getClass(b"NSObject")
    restart_class = objc.objc_allocateClassPair(base_class, class_name, 0)
    objc.class_addMethod(restart_class, objc.sel_registerName(b"restart:"), restart_callback, b"v@:@")
    objc.objc_registerClassPair(restart_class)
    
    # Create an instance
    handler_instance = msg(msg(restart_class, "alloc"), "init")

    restart_item = msg("NSMenuItem", "alloc")
    msg(restart_item, "initWithTitle:action:keyEquivalent:", "Restart MiddleTap", objc.sel_registerName(b"restart:"), "r")
    msg(restart_item, "setTarget:", handler_instance)
    msg(menu, "addItem:", restart_item)

    quit_item = msg("NSMenuItem", "alloc")
    msg(quit_item, "initWithTitle:action:keyEquivalent:", "Quit MiddleTap", objc.sel_registerName(b"terminate:"), "q")
    msg(menu, "addItem:", quit_item)

    msg(status_item, "setMenu:", menu)
    return app

# --- 6. Main ---

device = mt.MTDeviceCreateDefault()
if device:
    mt.MTRegisterContactFrameCallback(device, mt_callback)
    mt.MTDeviceStart(device, 0)
    app = create_menu_bar()
    msg(app, "run")
else:
    sys.exit(1)
