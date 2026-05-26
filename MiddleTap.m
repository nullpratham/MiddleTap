#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>
#import <dlfcn.h>
#import <math.h>

// --- Private MultitouchSupport Definitions ---
typedef struct {
    int frame;
    double timestamp;
    int identifier;
    int state;
    int finger;
    int hand;
    float normalizedX;
    float normalizedY;
    float positionX;
    float positionY;
    float velocityX;
    float velocityY;
    float diameterX;
    float diameterY;
    float orientation;
    float ellipseMajor;
    float ellipseMinor;
    float aspect;
    float area;
    int unknown1;
} MTContact;

typedef void* MTDeviceRef;
typedef int (*MTContactCallback)(MTDeviceRef, MTContact*, int, double, int);

typedef MTDeviceRef (*MTDeviceCreateDefaultFn)(void);
typedef void (*MTRegisterContactFrameCallbackFn)(MTDeviceRef, MTContactCallback);
typedef void (*MTDeviceStartFn)(MTDeviceRef, int);

// --- Gesture State (Identical to Python Logic) ---
BOOL sessionActive = NO;
double sessionStartTime = 0;
int sessionMaxFingers = 0;
BOOL sessionIsSwipe = NO;

typedef struct {
    int id;
    float x;
    float y;
} StartPos;

StartPos sessionStartPos[10];
int sessionStartCount = 0;

// --- Helper Functions ---

BOOL isTrusted() {
    NSDictionary *options = @{(__bridge id)kAXTrustedCheckOptionPrompt: @NO};
    return AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)options);
}

void triggerMiddleClick() {
    CGEventRef dummy = CGEventCreate(NULL);
    if (!dummy) return;
    CGPoint loc = CGEventGetLocation(dummy);
    CFRelease(dummy);

    // Using explicit constants 25 (OtherMouseDown), 26 (OtherMouseUp), and 2 (CenterButton)
    CGEventRef down = CGEventCreateMouseEvent(NULL, 25, loc, 2);
    CGEventRef up = CGEventCreateMouseEvent(NULL, 26, loc, 2);
    
    if (down && up) {
        CGEventPost(kCGHIDEventTap, down);
        CGEventPost(kCGHIDEventTap, up);
        CFRelease(down);
        CFRelease(up);
    }
}

int mtCallback(MTDeviceRef device, MTContact* contacts, int count, double ts, int frame) {
    if (count > 0) {
        if (!sessionActive) {
            // Start Session
            sessionActive = YES;
            sessionStartTime = ts;
            sessionMaxFingers = count;
            sessionIsSwipe = NO;
            
            // Store starting positions of all fingers (Matching Python's start_positions dictionary)
            sessionStartCount = count > 10 ? 10 : count;
            for (int i = 0; i < sessionStartCount; i++) {
                sessionStartPos[i].id = contacts[i].identifier;
                sessionStartPos[i].x = contacts[i].normalizedX;
                sessionStartPos[i].y = contacts[i].normalizedY;
            }
        } else {
            // Track maximum fingers seen
            if (count > sessionMaxFingers) sessionMaxFingers = count;
            
            // Per-finger movement check (Matching Python's swipe logic)
            if (!sessionIsSwipe) {
                for (int i = 0; i < count; i++) {
                    for (int j = 0; j < sessionStartCount; j++) {
                        if (contacts[i].identifier == sessionStartPos[j].id) {
                            float dx = contacts[i].normalizedX - sessionStartPos[j].x;
                            float dy = contacts[i].normalizedY - sessionStartPos[j].y;
                            float dist = sqrt(dx*dx + dy*dy);
                            if (dist > 0.05) { // Sensitivity Threshold
                                sessionIsSwipe = YES;
                                break;
                            }
                        }
                    }
                    if (sessionIsSwipe) break;
                }
            }
        }
    } else {
        if (sessionActive) {
            double duration = ts - sessionStartTime;
            // Final check on release (3 fingers, no swipe, quick duration)
            if (sessionMaxFingers == 3 && !sessionIsSwipe && duration < 0.5) {
                triggerMiddleClick();
            }
            sessionActive = NO;
            sessionStartCount = 0;
        }
    }
    return 0;
}

// --- App Delegate ---

@interface AppDelegate : NSObject <NSApplicationDelegate>
@property (strong) NSStatusItem *statusItem;
@property (strong) NSTimer *trustTimer;
@end

@implementation AppDelegate

- (void)applicationDidFinishLaunching:(NSNotification *)aNotification {
    self.statusItem = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
    self.statusItem.button.title = @"⚪️⚪️⚪️";
    
    NSMenu *menu = [[NSMenu alloc] init];
    [menu addItemWithTitle:@"MiddleTap: Enabled" action:NULL keyEquivalent:@""];
    [menu addItemWithTitle:@"Fix Permissions..." action:@selector(openPrivacySettings:) keyEquivalent:@""];
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItemWithTitle:@"Restart MiddleTap" action:@selector(restartApp:) keyEquivalent:@"r"];
    [menu addItemWithTitle:@"Quit MiddleTap" action:@selector(terminate:) keyEquivalent:@"q"];
    self.statusItem.menu = menu;
    
    [self setupMultitouch];
    self.trustTimer = [NSTimer scheduledTimerWithTimeInterval:2.0 target:self selector:@selector(checkTrust) userInfo:nil repeats:YES];
}

- (void)checkTrust {
    if (isTrusted()) {
        self.statusItem.button.title = @"⚪️⚪️⚪️";
    } else {
        self.statusItem.button.title = @"⚠️ PERM";
        self.statusItem.button.toolTip = @"Accessibility Permissions Needed";
    }
}

- (void)setupMultitouch {
    void *handle = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW);
    if (handle) {
        MTDeviceCreateDefaultFn createDefault = dlsym(handle, "MTDeviceCreateDefault");
        MTRegisterContactFrameCallbackFn regCallback = dlsym(handle, "MTRegisterContactFrameCallback");
        MTDeviceStartFn deviceStart = dlsym(handle, "MTDeviceStart");
        
        if (createDefault && regCallback && deviceStart) {
            MTDeviceRef device = createDefault();
            if (device) {
                regCallback(device, mtCallback);
                deviceStart(device, 0);
            } else {
                [NSTimer scheduledTimerWithTimeInterval:1.0 target:self selector:@selector(setupMultitouch) userInfo:nil repeats:NO];
            }
        }
    }
}

- (void)restartApp:(id)sender {
    NSString *bundlePath = [[NSBundle mainBundle] bundlePath];
    if ([bundlePath hasSuffix:@".app"]) {
        NSTask *task = [[NSTask alloc] init];
        [task setLaunchPath:@"/usr/bin/open"];
        [task setArguments:@[@"-n", bundlePath]];
        [task launch];
    } else {
        NSString *execPath = [[NSBundle mainBundle] executablePath];
        [NSTask launchedTaskWithLaunchPath:execPath arguments:@[]];
    }
    [NSApp terminate:nil];
}

- (void)openPrivacySettings:(id)sender {
    [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"]];
}

@end

// --- Main ---

int main(int argc, const char * argv[]) {
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        AppDelegate *delegate = [[AppDelegate alloc] init];
        app.delegate = delegate;
        [app setActivationPolicy:NSApplicationActivationPolicyAccessory];
        [app run];
    }
    return 0;
}
