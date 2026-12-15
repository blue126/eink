#import <AppKit/AppKit.h>
#import <ApplicationServices/ApplicationServices.h>
#import <ServiceManagement/ServiceManagement.h>
#include "daily.h"
#include "touch.h"

@interface NoteP : NSObject <NSApplicationDelegate, NSMenuDelegate> {
    NSStatusItem *item;
    NSMenuItem *status, *trust, *toggle, *login;
    NSString *candidateID, *pendingID;
    HeldMouse held;
    NSTask *child;
    Supervisor state;
    BOOL quitting, menuOpen;
    NSTimeInterval nextTry;
}
@end

@implementation NoteP
- (NSMenuItem *)add:(NSString *)title action:(SEL)action {
    NSMenuItem *row=[item.menu addItemWithTitle:title action:action keyEquivalent:@""];
    row.target=self;
    return row;
}
- (void)show:(NSString *)text {
    status.title=text;
    item.button.toolTip=text;
    item.button.accessibilityLabel=[@"NoteP，" stringByAppendingString:text];
}
- (void)applicationDidFinishLaunching:(NSNotification *)note {
    item=[NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    item.button.title=@"NoteP";
    item.menu=[NSMenu new];
    item.menu.delegate=self;
    status=[self add:@"正在启动" action:NULL];
    [item.menu addItem:NSMenuItem.separatorItem];
    trust=[self add:@"信任连接的 NoteP" action:@selector(trust:)];
    trust.hidden=YES;
    [self add:@"请求屏幕录制和设备控制权限…" action:@selector(request:)];
    [self add:@"重试连接" action:@selector(retry:)];
    toggle=[self add:@"停止连接" action:@selector(toggle:)];
    login=[self add:@"登录时打开" action:@selector(login:)];
    [self add:@"打开系统登录项设置…" action:@selector(settings:)];
    [item.menu addItem:NSMenuItem.separatorItem];
    [self add:@"退出 NoteP" action:@selector(quit:)].keyEquivalent=@"q";
    NSNotificationCenter *events=NSWorkspace.sharedWorkspace.notificationCenter;
    [events addObserver:self selector:@selector(sleep:) name:NSWorkspaceWillSleepNotification object:nil];
    [events addObserver:self selector:@selector(wake:) name:NSWorkspaceDidWakeNotification object:nil];
    [events addObserver:self selector:@selector(sleep:) name:NSWorkspaceSessionDidResignActiveNotification object:nil];
    [events addObserver:self selector:@selector(wake:) name:NSWorkspaceSessionDidBecomeActiveNotification object:nil];
    state.enabled=true;
    NSTimer *timer=[NSTimer timerWithTimeInterval:1 target:self selector:@selector(poll:) userInfo:nil repeats:YES];
    [NSRunLoop.mainRunLoop addTimer:timer forMode:NSRunLoopCommonModes];
    [self poll:nil];
}
- (void)menuWillOpen:(NSMenu *)menu {
    menuOpen=YES;
    SMAppServiceStatus s=SMAppService.mainAppService.status;
    login.state=s==SMAppServiceStatusEnabled ? NSControlStateValueOn :
        s==SMAppServiceStatusRequiresApproval ? NSControlStateValueMixed : NSControlStateValueOff;
    login.title=s==SMAppServiceStatusRequiresApproval ? @"登录时打开（等待系统批准，点击取消）" : @"登录时打开";
    toggle.title=state.enabled ? @"停止连接" : @"开始连接";
}
- (void)menuDidClose:(NSMenu *)menu { menuOpen=NO; }
- (void)settings:(id)sender { [SMAppService openSystemSettingsLoginItems]; }
- (void)login:(id)sender {
    NSError *error=nil;
    SMAppService *service=SMAppService.mainAppService;
    if(service.status==SMAppServiceStatusEnabled || service.status==SMAppServiceStatusRequiresApproval)
        [service unregisterAndReturnError:&error];
    else [service registerAndReturnError:&error];
    if(error) [[NSAlert alertWithError:error] runModal];
    if(service.status==SMAppServiceStatusRequiresApproval) [self settings:nil];
}
- (void)request:(id)sender {
    if(!CGPreflightScreenCaptureAccess()) CGRequestScreenCaptureAccess();
    if(!AXIsProcessTrusted())
        AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)@{(__bridge NSString *)kAXTrustedCheckOptionPrompt:@YES});
    else if(!CGPreflightPostEventAccess()) CGRequestPostEventAccess();
    [self retry:nil];
}
- (void)trust:(id)sender {
    if(candidateID.length!=64) return;
    pendingID=candidateID;
    [self retry:nil];
}
- (void)stop {
    trust.hidden=YES;
    candidateID=nil;
    if(!child || state.stopping) return;
    state.stopping=true;
    NSTask *old=child;
    if(old.running) [old terminate];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,5*NSEC_PER_SEC),dispatch_get_main_queue(),^{
        if(child==old && old.running) kill(old.processIdentifier,SIGKILL);
    });
}
- (void)retry:(id)sender {
    state.enabled=true;
    state.backoff=0;
    nextTry=0;
    [self stop];
    [self show:@"正在重试"];
    [self poll:nil];
}
- (void)toggle:(id)sender {
    if(!state.enabled) { [self retry:nil]; return; }
    state.enabled=false;
    [self stop];
    [self show:@"已停止"];
}
- (void)quit:(id)sender { [NSApp terminate:self]; }
- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)sender {
    state.enabled=false;
    quitting=YES;
    [self stop];
    return child ? NSTerminateLater : NSTerminateNow;
}
- (void)sleep:(NSNotification *)note {
    if([note.name isEqual:NSWorkspaceWillSleepNotification]) state.asleep=true;
    else state.inactive=true;
    pendingID=nil;
    [self stop];
    [self show:@"已暂停"];
}
- (void)wake:(NSNotification *)note {
    if([note.name isEqual:NSWorkspaceDidWakeNotification]) state.asleep=false;
    else state.inactive=false;
    if(state.asleep || state.inactive) return;
    if(state.enabled) [self retry:nil];
    else [self show:@"已停止"];
}
- (void)finished:(int)code {
    // The helper's pipe is drained before this point, even on SIGKILL.
    // Only release a press that this child reported, directly to its owner.
    HeldMouse last;
    if(takeRelease(&held,&last) && [NSRunningApplication runningApplicationWithProcessIdentifier:last.pid]) {
        CGEventRef release=CGEventCreateMouseEvent(NULL,kCGEventLeftMouseUp,CGPointMake(last.x,last.y),kCGMouseButtonLeft);
        if(release) {
            CGEventSetFlags(release,0);
            CGEventPostToPid(last.pid,release);
            CFRelease(release);
        }
    }
    // Keep a trust choice through a slow tablet permission prompt or retry;
    // it is saved only after a matching VERIFIED line.
    if(code!=TABLET && code!=RETRY) pendingID=nil;
    child=nil;
    if(quitting) { [NSApp replyToApplicationShouldTerminate:YES]; return; }
    if(state.stopping) {
        state.stopping=false;
        [self poll:nil];
        return;
    }
    NSString *reason;
    switch(code) {
        case TRUST:
            if(candidateID.length==64) {
                trust.title=[@"信任 NoteP " stringByAppendingString:[candidateID substringToIndex:8]];
                trust.hidden=NO;
                [self show:@"请确认当前连接的 NoteP"];
                nextTry=NSProcessInfo.processInfo.systemUptime+5;
                return;
            }
            // fall through
        case IDENTITY: reason=@"设备身份不符，请重新接入 NoteP"; break;
        case TABLET: reason=@"请打开新版 NoteP Video 并允许 USB"; break;
        case ACCESS: reason=@"请授权后退出并重新打开 NoteP"; break;
        case AMBIGUOUS_DEVICE: reason=@"请只连接一台 NoteP"; break;
        case BUSY: reason=@"请关闭其他 NoteP 副屏进程"; break;
        case DISPLAY_LAYOUT: reason=@"请接通或唤醒 Mac 主屏，并关闭镜像显示"; break;
        default: reason=@"连接中断，请检查数据线和系统权限"; break;
    }
    int delay=retryDelay(&state);
    nextTry=NSProcessInfo.processInfo.systemUptime+delay;
    [self show:[NSString stringWithFormat:@"%@（%d 秒后重试）",reason,delay]];
}
- (void)line:(NSString *)line {
    HeldMouse press;
    if(sscanf(line.UTF8String,"HELD %d %d %d",&press.pid,&press.x,&press.y)==3) { held=press; return; }
    if([line isEqualToString:@"RELEASED"]) { held.pid=0; return; }
    if(state.stopping) return;
    if([line hasPrefix:@"VERIFIED "] && pendingID && approved(pendingID.UTF8String,[line substringFromIndex:9].UTF8String)) {
        [NSUserDefaults.standardUserDefaults setObject:pendingID forKey:@"TrustedNoteP"];
        pendingID=nil;
    }
    if([line isEqualToString:@"TARGET_LOST"]) [self show:@"无法确认副屏窗口，请先选中文档"];
    else if([line isEqualToString:@"TARGET_OK"]) [self show:@"已连接，可触控"];
    else if([line hasPrefix:@"PAIR "]) candidateID=[line substringFromIndex:5];
    else if([line hasPrefix:@"WAIT"]) [self show:@"等待 USB 接入 NoteP"];
    else if([line isEqualToString:@"SWITCH"]) [self show:@"等待 NoteP 切换 USB 配件模式"];
    else if([line hasPrefix:@"VERIFIED "]) [self show:@"正在创建副屏"];
    else if([line hasPrefix:@"Waiting for"]) [self show:@"请在 NoteP 上允许 USB 配件"];
    else if([line hasPrefix:@"NoteP capture"]) [self show:@"正在启动视频"];
    else if([line isEqualToString:@"LIVE"]) {
        [self show:@"已连接，可触控"];
        state.backoff=0;
    }
}
- (void)poll:(NSTimer *)timer {
    // The timer also runs while the menu is open. Keep a pending trust
    // choice visible until the user closes the menu.
    if(menuOpen && !trust.hidden) return;
    if(!eligible(state,child!=nil,true) ||
       NSProcessInfo.processInfo.systemUptime<nextTry) return;
    candidateID=nil;
    trust.hidden=YES;
    BOOL capture=CGPreflightScreenCaptureAccess();
    BOOL ax=AXIsProcessTrusted();
    BOOL input=ax && CGPreflightPostEventAccess();
    if(!eligible(state,child!=nil,capture && input)) {
        if(!capture) [self show:@"请允许屏幕录制并重新打开 NoteP"];
        else if(!ax) [self show:@"设备控制（辅助功能）未生效，请重新添加 NoteP"];
        else [self show:@"请点下方请求权限，允许发送输入事件"];
        return;
    }
    NSTask *task=[NSTask new];
    task.executableURL=[NSBundle.mainBundle URLForAuxiliaryExecutable:@"video"];
    task.arguments=@[@"daily"];
    NSMutableDictionary *env=NSProcessInfo.processInfo.environment.mutableCopy;
    env[@"NOTEP_DEVICE"]=pendingID ?: [NSUserDefaults.standardUserDefaults stringForKey:@"TrustedNoteP"] ?: @"";
    task.environment=env;
    NSPipe *pipe=[NSPipe pipe];
    task.standardOutput=pipe;
    NSError *error=nil;
    if(![task launchAndReturnError:&error]) {
        [self show:error.localizedDescription];
        nextTry=NSProcessInfo.processInfo.systemUptime+retryDelay(&state);
        return;
    }
    child=task;
    // Drain output and reap this specific helper before starting its replacement.
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
        FILE *stream=fdopen(dup(pipe.fileHandleForReading.fileDescriptor),"r");
        if(stream) {
            char buffer[1024];
            while(fgets(buffer,sizeof buffer,stream)) @autoreleasepool {
                buffer[strcspn(buffer,"\n")]=0;
                NSString *line=[NSString stringWithUTF8String:buffer];
                dispatch_async(dispatch_get_main_queue(),^{ [self line:line]; });
            }
            fclose(stream);
        }
        [task waitUntilExit];
        // A signal number would collide with the Failure codes below.
        int code=task.terminationReason==NSTaskTerminationReasonUncaughtSignal ? -1 : task.terminationStatus;
        dispatch_async(dispatch_get_main_queue(),^{ [self finished:code]; });
    });
}
@end

int main(void) {
    @autoreleasepool {
        NSApplication *app=[NSApplication sharedApplication];
        __attribute__((objc_precise_lifetime)) NoteP *delegate=[NoteP new];
        app.delegate=delegate;
        [app run];
        (void)delegate;
    }
    return 0;
}
