#import <ApplicationServices/ApplicationServices.h>
#import <AppKit/AppKit.h>
#import <ScreenCaptureKit/ScreenCaptureKit.h>
#import "desktop.h"
#include "daily.h"

// These CoreGraphics classes are private. Resolve by name on supported Macs only.
@protocol VirtualDisplayAPI
- (void)setQueue:(dispatch_queue_t)queue;
- (void)setName:(NSString *)name;
- (void)setVendorID:(uint32_t)value;
- (void)setProductID:(uint32_t)value;
- (void)setSerialNum:(uint32_t)value;
- (void)setSizeInMillimeters:(CGSize)size;
- (void)setMaxPixelsWide:(uint32_t)value;
- (void)setMaxPixelsHigh:(uint32_t)value;
- (id)initWithDescriptor:(id)descriptor;
- (id)initWithWidth:(uint32_t)width height:(uint32_t)height refreshRate:(double)hz;
- (void)setHiDPI:(uint32_t)value;
- (void)setModes:(NSArray *)modes;
- (BOOL)applySettings:(id)settings;
- (CGDirectDisplayID)displayID;
@end

static id<VirtualDisplayAPI> display;
static SCStream *capture;
static CVPixelBufferRef latest;
static dispatch_queue_t frames;
static _Atomic(bool) failed;

static void requireDesktop(BOOL ok, NSString *reason) {
    if(!ok) { fprintf(stderr,"NoteP desktop: %s\n",reason.UTF8String); exit(1); }
}

// Keep the main run loop available for display and ScreenCaptureKit callbacks.
static void pump(double duration) {
    NSDate *end=[NSDate dateWithTimeIntervalSinceNow:duration];
    do {
        @autoreleasepool {
            [[NSRunLoop mainRunLoop] runMode:NSDefaultRunLoopMode beforeDate:end];
        }
    } while(end.timeIntervalSinceNow>0);
}
static void waitFor(dispatch_semaphore_t sem, NSString *what) {
    for(int i=0;i<500;i++) {
        if(!dispatch_semaphore_wait(sem,DISPATCH_TIME_NOW)) return;
        pump(.02);
    }
    requireDesktop(NO,what);
}
static BOOL independent(void) {
    CGDirectDisplayID d=display.displayID;
    return d && CGDisplayIsActive(d)==1 && !CGDisplayIsMain(d) && !CGDisplayIsInMirrorSet(d);
}

@interface DesktopFrames : NSObject <SCStreamOutput,SCStreamDelegate>
@end
@implementation DesktopFrames
- (void)stream:(SCStream *)stream didStopWithError:(NSError *)error {
    NSLog(@"Capture stopped: %@",error.localizedDescription);
    failed=YES;
}
- (void)stream:(SCStream *)stream didOutputSampleBuffer:(CMSampleBufferRef)sample ofType:(SCStreamOutputType)type {
    if(type!=SCStreamOutputTypeScreen || !CMSampleBufferIsValid(sample)) return;
    NSArray *info=(NSArray *)CMSampleBufferGetSampleAttachmentsArray(sample,false);
    NSNumber *status=info.firstObject[SCStreamFrameInfoStatus];
    if(!status || status.integerValue!=SCFrameStatusComplete) return;
    CVPixelBufferRef pixel=CMSampleBufferGetImageBuffer(sample);
    if(!pixel || CVPixelBufferGetWidth(pixel)!=1404 || CVPixelBufferGetHeight(pixel)!=1872) return;
    CVPixelBufferRelease(latest);
    latest=CVPixelBufferRetain(pixel);
}
@end
static DesktopFrames *sink;

void startDesktop(bool localPointer) {
    @autoreleasepool {
        requireDesktop(CGPreflightScreenCaptureAccess(),@"Screen recording permission required");
        id<VirtualDisplayAPI> spec=[NSClassFromString(@"CGVirtualDisplayDescriptor") new];
        requireDesktop(spec!=nil,@"Virtual displays unavailable");
        [spec setQueue:dispatch_get_main_queue()];
        [spec setVendorID:0x4e50]; [spec setProductID:23]; [spec setSerialNum:14041872];
        [spec setName:@"NoteP USB"];
        [spec setMaxPixelsWide:1404]; [spec setMaxPixelsHigh:1872];
        [spec setSizeInMillimeters:CGSizeMake(157,209)];
        display=[(id<VirtualDisplayAPI>)[NSClassFromString(@"CGVirtualDisplay") alloc] initWithDescriptor:spec];
        [(NSObject *)spec release];
        id<VirtualDisplayAPI> settings=[NSClassFromString(@"CGVirtualDisplaySettings") new];
        id mode=[(id<VirtualDisplayAPI>)[NSClassFromString(@"CGVirtualDisplayMode") alloc]
                 initWithWidth:702 height:936 refreshRate:60];
        requireDesktop(mode && settings && display,@"Cannot create virtual display");
        [settings setHiDPI:1];
        [settings setModes:@[mode]];
        requireDesktop([display applySettings:settings],@"Cannot set portrait mode");
        [mode release]; [(NSObject *)settings release];
        for(int i=0;i<50 && !independent();i++) pump(.05);
        if(!independent()) {
            fprintf(stderr,"NoteP needs a separate active Mac display with mirroring off.\n");
            exit(DISPLAY_LAYOUT);
        }
        CGDirectDisplayID target=display.displayID;
        NSDictionary *options=@{(id)kCGDisplayShowDuplicateLowResolutionModes:@YES};
        CFArrayRef modes=CGDisplayCopyAllDisplayModes(target,(CFDictionaryRef)options);
        for(id candidate in (NSArray *)modes) {
            CGDisplayModeRef m=(CGDisplayModeRef)candidate;
            if(CGDisplayModeGetWidth(m)==702 && CGDisplayModeGetHeight(m)==936 &&
               CGDisplayModeGetPixelWidth(m)==1404 && CGDisplayModeGetPixelHeight(m)==1872) {
                requireDesktop(CGDisplaySetDisplayMode(target,m,NULL)==kCGErrorSuccess,@"Cannot select HiDPI");
                break;
            }
        }
        if(modes) CFRelease(modes);
        // Wait up to about 1 s for the mode and arrangement to settle,
        // then log what the display reported before judging it.
        CGRect bounds=CGRectZero;
        CGDisplayModeRef active=NULL;
        bool sized=false, separate=false;
        for(int attempt=0;attempt<50;attempt++) {
            if(active) CGDisplayModeRelease(active);
            bounds=CGDisplayBounds(target);
            active=CGDisplayCopyDisplayMode(target);
            sized=active && bounds.size.width==702 && bounds.size.height==936 &&
                CGDisplayModeGetPixelWidth(active)==1404 &&
                CGDisplayModeGetPixelHeight(active)==1872;
            separate=independent();
            if(sized && separate) break;
            pump(.02);
        }
        requireDesktop(active!=NULL,@"No active mode");
        printf("NoteP USB display %u at %.0f,%.0f logical %.0fx%.0f pixels %zux%zu\n",
               target,bounds.origin.x,bounds.origin.y,bounds.size.width,bounds.size.height,
               CGDisplayModeGetPixelWidth(active),CGDisplayModeGetPixelHeight(active));
        CGDisplayModeRelease(active);
        if(!separate) {
            fprintf(stderr,"NoteP needs a separate active Mac display with mirroring off.\n");
            exit(DISPLAY_LAYOUT);
        }
        requireDesktop(sized,@"Unexpected display resolution");

        dispatch_semaphore_t sem=dispatch_semaphore_create(0);
        __block SCDisplay *screen=nil;
        [SCShareableContent getShareableContentWithCompletionHandler:^(SCShareableContent *content,NSError *err) {
            if(err) NSLog(@"%@",err.localizedDescription);
            for(SCDisplay *candidate in content.displays)
                if(candidate.displayID==target) screen=[candidate retain];
            dispatch_semaphore_signal(sem);
        }];
        waitFor(sem,@"Display discovery timeout");
        requireDesktop(screen!=nil,@"NoteP screen unavailable");
        SCContentFilter *filter=[[SCContentFilter alloc] initWithDisplay:screen excludingWindows:@[]];
        [screen release];
        SCStreamConfiguration *cfg=[SCStreamConfiguration new];
        cfg.width=1404; cfg.height=1872; cfg.minimumFrameInterval=CMTimeMake(1,20);
        cfg.pixelFormat=kCVPixelFormatType_32BGRA;
        cfg.queueDepth=3; cfg.showsCursor=!localPointer; cfg.capturesAudio=NO;
        frames=dispatch_queue_create("local.notep.frames",DISPATCH_QUEUE_SERIAL);
        sink=[DesktopFrames new];
        capture=[[SCStream alloc] initWithFilter:filter configuration:cfg delegate:sink];
        [filter release]; [cfg release];
        NSError *error=nil;
        BOOL added=[capture addStreamOutput:sink type:SCStreamOutputTypeScreen sampleHandlerQueue:frames error:&error];
        requireDesktop(added,error.localizedDescription ?: @"Cannot add screen output");
        [capture startCaptureWithCompletionHandler:^(NSError *err){
            if(err) { failed=YES; NSLog(@"%@",err.localizedDescription); }
            dispatch_semaphore_signal(sem);
        }];
        waitFor(sem,@"Start capture timeout");
        dispatch_release(sem);
        for(int i=0;i<100 && !failed;i++) {
            __block BOOL ready;
            dispatch_sync(frames,^{ready=latest!=NULL;});
            if(ready) { puts("NoteP capture ready"); return; }
            pump(.05);
        }
        requireDesktop(NO,@"No complete screen frame");
    }
}

CVPixelBufferRef copyDesktopFrame(CVPixelBufferRef previous, enum Change *change) {
    pump(.001);
    requireDesktop(!failed && independent() && CGDisplayBounds(display.displayID).size.width==702 && CGDisplayBounds(display.displayID).size.height==936,@"Secondary display lost");
    __block CVPixelBufferRef copy;
    dispatch_sync(frames,^{ copy=CVPixelBufferRetain(latest); });
    *change=MINOR;
    if(previous==copy) *change=SAME;
    else if(previous) {
        CVPixelBufferLockFlags flags=kCVPixelBufferLock_ReadOnly;
        requireDesktop(!CVPixelBufferLockBaseAddress(previous,flags),@"Cannot read previous frame");
        requireDesktop(!CVPixelBufferLockBaseAddress(copy,flags),@"Cannot read current frame");
        *change=compareBGRA(CVPixelBufferGetBaseAddress(previous),CVPixelBufferGetBytesPerRow(previous),
                            CVPixelBufferGetBaseAddress(copy),CVPixelBufferGetBytesPerRow(copy),
                            CVPixelBufferGetWidth(copy),CVPixelBufferGetHeight(copy));
        CVPixelBufferUnlockBaseAddress(copy,flags);
        CVPixelBufferUnlockBaseAddress(previous,flags);
    }
    return copy;
}
void stopDesktop(void) {
    dispatch_semaphore_t sem=dispatch_semaphore_create(0);
    [capture stopCaptureWithCompletionHandler:^(NSError *err){ dispatch_semaphore_signal(sem); }];
    waitFor(sem,@"Stop capture timeout");
    dispatch_release(sem);
    [capture release]; [sink release];
    dispatch_sync(frames,^{ CVPixelBufferRelease(latest); latest=NULL; });
    dispatch_release(frames);
    // WindowServer can keep this process-owned screen online until process exit.
    [(NSObject *)display release];
    display=nil;
}

// Keep the original AX window throughout each gesture. Two windows of the same
// reader on different displays must never be interchangeable.
static AXUIElementRef targetWindow;
static pid_t owner;
static GestureState gestureState;
static CGPoint startPoint,lastDrag;
static bool pressed, scrolling, reporting, refused;
static int clickCount=1;
bool draggingSelection(void) { return pressed && gestureState.state==DRAGGING; }
void enableControlReporting(void) { reporting=true; }
static void targetStatus(bool ok) {
    if(refused==!ok) return;
    refused=!ok;
    if(reporting) puts(ok ? "TARGET_OK" : "TARGET_LOST");
    else if(!ok) fprintf(stderr,"Cannot confirm NoteP window. Focus the document and try again.\n");
}
static CGRect initialBounds;

bool canControl(void) {
    return AXIsProcessTrusted() && CGPreflightPostEventAccess();
}
static BOOL validDisplay(void) {
    if(!display || failed || !independent()) return NO;
    CGRect b=CGDisplayBounds(display.displayID);
    return b.size.width==702 && b.size.height==936;
}
TouchPoint desktopPointer(void) {
    if(!validDisplay()) return (TouchPoint){-1,-1};
    CGEventRef event=CGEventCreate(NULL);
    if(!event) return (TouchPoint){-1,-1};
    CGPoint p=CGEventGetLocation(event);
    CFRelease(event);
    CGRect b=CGDisplayBounds(display.displayID);
    return pointerPosition(p.x,p.y,b.origin.x,b.origin.y);
}
static AXUIElementRef windowAt(CGPoint point, bool *readingArea) {
    AXUIElementRef system=AXUIElementCreateSystemWide(), item=NULL, window=NULL;
    AXUIElementSetMessagingTimeout(system,.15);
    AXUIElementCopyElementAtPosition(system,point.x,point.y,&item);
    CFRelease(system);
    if(item) {
        AXUIElementSetMessagingTimeout(item,.15);
        if(readingArea) {
            // PDFKit exposes its page as a group in a scroll area. Avoid
            // treating window titles, links or buttons as selectable text.
            CFTypeRef role=NULL,parentRole=NULL;
            AXUIElementRef parent=NULL;
            AXUIElementCopyAttributeValue(item,kAXRoleAttribute,&role);
            AXUIElementCopyAttributeValue(item,kAXParentAttribute,(CFTypeRef *)&parent);
            if(parent) AXUIElementCopyAttributeValue(parent,kAXRoleAttribute,&parentRole);
            *readingArea=role && (CFEqual(role,kAXTextAreaRole) ||
                CFEqual(role,kAXTextFieldRole) || CFEqual(role,CFSTR("AXWebArea")) ||
                (CFEqual(role,kAXStaticTextRole) && parentRole && !CFEqual(parentRole,kAXWindowRole)) ||
                (CFEqual(role,kAXGroupRole) && parentRole && CFEqual(parentRole,kAXScrollAreaRole)));
            if(role) CFRelease(role);
            if(parentRole) CFRelease(parentRole);
            if(parent) CFRelease(parent);
        }
        AXUIElementCopyAttributeValue(item,kAXWindowAttribute,(CFTypeRef *)&window);
        // An accessible hit can be the window itself, with no parent window.
        if(!window) {
            CFTypeRef role=NULL;
            AXUIElementCopyAttributeValue(item,kAXRoleAttribute,&role);
            if(role && CFEqual(role,kAXWindowRole)) window=(AXUIElementRef)CFRetain(item);
            if(role) CFRelease(role);
        }
        CFRelease(item);
    }
    return window;
}
static BOOL sameHit(CGPoint point) {
    if(!targetWindow || owner<=0) return NO;
    AXUIElementRef current=windowAt(point,NULL);
    BOOL ok=current && CFEqual(current,targetWindow);
    if(current) CFRelease(current);
    return ok;
}
static BOOL confirmedWindow(bool startHit,bool endHit,bool needsFocus) {
    if(!startHit || !endHit || !needsFocus) return targetMatches(startHit,endHit,needsFocus,false,false);
    if(!targetWindow || owner<=0) return NO;
    AXUIElementRef app=AXUIElementCreateApplication(owner), window=NULL;
    AXUIElementSetMessagingTimeout(app,.15);
    AXUIElementCopyAttributeValue(app,kAXFocusedWindowAttribute,(CFTypeRef *)&window);
    CFTypeRef active=NULL;
    AXUIElementCopyAttributeValue(app,kAXFrontmostAttribute,&active);
    BOOL ok=targetMatches(startHit,endHit,needsFocus,window && CFEqual(window,targetWindow),
        active && CFEqual(active,kCFBooleanTrue));
    if(active) CFRelease(active);
    if(window) CFRelease(window);
    CFRelease(app);
    return ok;
}
// Only activate the particular document window under a deliberate long press.
// Recheck both focus and hit after activation before synthesizing any input.
static bool focusDocument(void) {
    if(!targetWindow || owner<=0 || !sameHit(startPoint)) return false;
    AXUIElementRef app=AXUIElementCreateApplication(owner);
    AXUIElementSetMessagingTimeout(app,.15);
    AXUIElementSetAttributeValue(app,kAXFrontmostAttribute,kCFBooleanTrue);
    CFRelease(app);
    AXUIElementPerformAction(targetWindow,kAXRaiseAction);
    for(int i=0;i<4;i++) {
        pump(.015);
        if(confirmedWindow(true,true,true)) return sameHit(startPoint);
    }
    return false;
}
static BOOL safePoint(CGPoint p) {
    return validDisplay() && CGRectEqualToRect(initialBounds,CGDisplayBounds(display.displayID)) &&
           CGRectContainsPoint(initialBounds,p) && canControl();
}
static bool mouse(CGEventType type,CGPoint p) {
    CGEventRef event=CGEventCreateMouseEvent(NULL,type,p,kCGMouseButtonLeft);
    if(!event) return false;
    CGEventSetFlags(event,0);
    CGEventSetIntegerValueField(event,kCGMouseEventClickState,clickCount);
    if(safePoint(p)) CGEventPost(kCGHIDEventTap,event);
    else if(type==kCGEventLeftMouseUp && owner>0) CGEventPostToPid(owner,event);
    else { CFRelease(event); return false; }
    CFRelease(event);
    lastDrag=p;
    pressed=type!=kCGEventLeftMouseUp;
    if(reporting) {
        if(pressed) printf("HELD %d %.0f %.0f\n",owner,p.x,p.y);
        else puts("RELEASED");
    }
    return true;
}
static void scrollAtTarget(int delta, int phase) {
    if(!safePoint(startPoint) || (!delta && !sameHit(startPoint))) return;
    CGEventRef wheel=CGEventCreateScrollWheelEvent(NULL,kCGScrollEventUnitPixel,1,delta);
    if(!wheel) return;
    CGEventSetFlags(wheel,0);
    CGEventSetLocation(wheel,startPoint);
    CGEventSetIntegerValueField(wheel,kCGScrollWheelEventIsContinuous,1);
    CGEventSetIntegerValueField(wheel,kCGScrollWheelEventPointDeltaAxis1,delta);
    CGEventSetIntegerValueField(wheel,kCGScrollWheelEventScrollPhase,phase);
    if(safePoint(startPoint)) CGEventPost(kCGHIDEventTap,wheel);
    CFRelease(wheel);
}
void cancelControl(void) {
    if(scrolling) scrollAtTarget(0,kCGScrollPhaseEnded);
    scrolling=false;
    if(pressed) mouse(kCGEventLeftMouseUp,lastDrag);
    clickCount=1;
    pressed=false;
    gestureState.state=REST;
    if(targetWindow) CFRelease(targetWindow);
    targetWindow=NULL;
    owner=0;
}
void checkControl(double now) {
    if(!gestureState.state) return;
    if(now-gestureState.seen>1.5 || !safePoint(startPoint)) cancelControl();
    else if(pressed && !confirmedWindow(true,true,true)) { targetStatus(false); cancelControl(); }
}
void control(Input input,double now) {
    checkControl(now);
    if(!validDisplay() || !canControl()) { cancelControl(); return; }
    CGRect b=CGDisplayBounds(display.displayID);
    TouchPoint screen=mapped(input.p,b.origin.x,b.origin.y);
    CGPoint p=CGPointMake(screen.x,screen.y);
    int delta;
    enum Effect effect=gesture(&gestureState,input.action,input.p,input.ms,now,&delta);
    switch(effect) {
        case BEGIN:
            initialBounds=b;
            startPoint=p;
            targetWindow=windowAt(p,NULL);
            if(targetWindow) AXUIElementGetPid(targetWindow,&owner);
            if(!targetWindow || owner<=0) { targetStatus(false); cancelControl(); return; }
            break;
        case CLICK:
            if(!confirmedWindow(targetWindow!=NULL,sameHit(p),false)) { targetStatus(false); break; }
            if(mouse(kCGEventLeftMouseDown,p)) {
                mouse(kCGEventLeftMouseUp,p);
                targetStatus(true);
            }
            break;
        case PAGE: {
            if(!confirmedWindow(sameHit(startPoint),sameHit(p),true) || !safePoint(p)) {
                targetStatus(false); break;
            }
            targetStatus(true);
            CGKeyCode key=delta>0 ? 121 : 116; // Page Down / Page Up
            CGEventRef down=CGEventCreateKeyboardEvent(NULL,key,true);
            CGEventRef up=CGEventCreateKeyboardEvent(NULL,key,false);
            if(down && up) {
                CGEventSetFlags(down,0); CGEventSetFlags(up,0);
                CGEventPostToPid(owner,down);
                CGEventPostToPid(owner,up);
            }
            if(down) CFRelease(down);
            if(up) CFRelease(up);
            break;
        }
        case WHEEL:
            if(!sameHit(startPoint) || !safePoint(startPoint)) { targetStatus(false); cancelControl(); return; }
            targetStatus(true);
            scrollAtTarget(delta,scrolling ? kCGScrollPhaseChanged : kCGScrollPhaseBegan);
            scrolling=true;
            break;
        case GRAB: {
            bool text=false;
            AXUIElementRef hit=windowAt(startPoint,&text);
            BOOL matches=hit && CFEqual(hit,targetWindow);
            if(hit) CFRelease(hit);
            if(!matches || !safePoint(startPoint) ||
               (!confirmedWindow(matches,true,true) && !(text && focusDocument()))) {
                targetStatus(false); cancelControl(); return;
            }
            // A stationary hold on a button must not activate it on release.
            // UP only reports GRAB from a hold that stayed within the jitter
            // threshold, so treat it as stationary even if p moved slightly.
            if(!text && (input.action==HOLD || input.action==UP || CGPointEqualToPoint(startPoint,p))) {
                gestureState.state=PENDING;
                if(input.action==UP) cancelControl();
                break;
            }
            clickCount=text ? 2 : 1;
            if(!mouse(kCGEventLeftMouseDown,startPoint)) { cancelControl(); return; }
            targetStatus(true);
            if(input.action==HOLD || CGPointEqualToPoint(startPoint,p)) break;
            // fall through
        }
        case DRAG:
            if(!pressed || !mouse(kCGEventLeftMouseDragged,p)) { cancelControl(); return; }
            break;
        default: break;
    }
    if(!gestureState.state) cancelControl();
}
