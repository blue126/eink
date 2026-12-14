#import <AppKit/AppKit.h>
#import <ScreenCaptureKit/ScreenCaptureKit.h>
#import "desktop.h"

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

void startDesktop(void) {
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
        requireDesktop(independent(),@"Expected an independent secondary display");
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
        pump(.3);
        CGDisplayModeRef active=CGDisplayCopyDisplayMode(target);
        requireDesktop(active!=NULL,@"No active mode");
        CGRect bounds=CGDisplayBounds(target);
        printf("NoteP USB display %u at %.0f,%.0f logical %.0fx%.0f pixels %zux%zu\n",
               target,bounds.origin.x,bounds.origin.y,bounds.size.width,bounds.size.height,
               CGDisplayModeGetPixelWidth(active),CGDisplayModeGetPixelHeight(active));
        requireDesktop(bounds.size.width==702 && bounds.size.height==936 &&
                       CGDisplayModeGetPixelWidth(active)==1404 &&
                       CGDisplayModeGetPixelHeight(active)==1872,@"Unexpected display resolution");
        CGDisplayModeRelease(active);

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
        cfg.width=1404; cfg.height=1872; cfg.minimumFrameInterval=CMTimeMake(1,10);
        cfg.pixelFormat=kCVPixelFormatType_32BGRA;
        cfg.queueDepth=3; cfg.showsCursor=YES; cfg.capturesAudio=NO;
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
    requireDesktop(!failed && independent(),@"Secondary display lost");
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
