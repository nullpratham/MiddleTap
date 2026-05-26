#import <CoreGraphics/CoreGraphics.h>
#import <CoreFoundation/CoreFoundation.h>
#import <dlfcn.h>
#import <stdio.h>
#import <math.h>
#import <stdbool.h>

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

// --- Gesture State ---
bool sessionActive = false;
double sessionStartTime = 0;
int sessionMaxFingers = 0;
bool sessionIsSwipe = false;
float sessionStartX = 0;
float sessionStartY = 0;

void triggerMiddleClick() {
    printf("[MiddleTap] TOUCH REGISTERED: Triggering middle click...\n");
    CGEventRef dummy = CGEventCreate(NULL);
    if (!dummy) return;
    CGPoint loc = CGEventGetLocation(dummy);
    CFRelease(dummy);

    // Explicit constants 25 (OtherMouseDown), 26 (OtherMouseUp), 2 (CenterButton)
    CGEventRef down = CGEventCreateMouseEvent(NULL, 25, loc, 2);
    CGEventRef up = CGEventCreateMouseEvent(NULL, 26, loc, 2);
    
    if (down && up) {
        CGEventPost(kCGHIDEventTap, down);
        CGEventPost(kCGHIDEventTap, up);
        CFRelease(down);
        CFRelease(up);
        printf("[MiddleTap] Click posted at %f, %f\n", loc.x, loc.y);
    }
}

int mtCallback(MTDeviceRef device, MTContact* contacts, int count, double ts, int frame) {
    if (count > 0) {
        if (!sessionActive) {
            sessionActive = true;
            sessionStartTime = ts;
            sessionMaxFingers = count;
            sessionIsSwipe = false;
            sessionStartX = contacts[0].normalizedX;
            sessionStartY = contacts[0].normalizedY;
            printf("[MiddleTap] Session started: %d fingers\n", count);
        } else {
            if (count > sessionMaxFingers) sessionMaxFingers = count;
            if (!sessionIsSwipe) {
                float dx = contacts[0].normalizedX - sessionStartX;
                float dy = contacts[0].normalizedY - sessionStartY;
                float dist = sqrt(dx*dx + dy*dy);
                if (dist > 0.04) {
                    sessionIsSwipe = true;
                    printf("[MiddleTap] Swipe detected (dist=%f)\n", dist);
                }
            }
        }
    } else {
        if (sessionActive) {
            double duration = ts - sessionStartTime;
            printf("[MiddleTap] Session ended. Max fingers: %d, Swipe: %d, Duration: %f\n", sessionMaxFingers, (int)sessionIsSwipe, duration);
            if (sessionMaxFingers == 3 && !sessionIsSwipe && duration < 0.4) {
                triggerMiddleClick();
            }
            sessionActive = false;
        }
    }
    return 0;
}

int main() {
    printf("--- MiddleTap Console Debugger ---\n");
    
    void *handle = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW);
    if (!handle) {
        printf("Error: Could not load MultitouchSupport: %s\n", dlerror());
        return 1;
    }

    MTDeviceCreateDefaultFn createDefault = dlsym(handle, "MTDeviceCreateDefault");
    MTRegisterContactFrameCallbackFn regCallback = dlsym(handle, "MTRegisterContactFrameCallback");
    MTDeviceStartFn deviceStart = dlsym(handle, "MTDeviceStart");

    MTDeviceRef device = createDefault();
    if (!device) {
        printf("Error: No trackpad device found.\n");
        return 1;
    }

    regCallback(device, mtCallback);
    deviceStart(device, 0);

    printf("Tap detection active. Try a 3-finger tap.\n");
    printf("Press Ctrl+C to stop.\n");
    
    CFRunLoopRun();
    return 0;
}
