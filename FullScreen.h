#pragma once
#import <Carbon/Carbon.h>
#import <ApplicationServices/ApplicationServices.h>
#include <dlfcn.h>

// The runtime may be newer than the build SDK. Resolve only the public
// per-target option. Without it, never fall back to a global trust check.
static NSString *targetOption() {
    if(![NSProcessInfo.processInfo isOperatingSystemAtLeastVersion:(NSOperatingSystemVersion){27,3,0}]) return nil;
    const CFStringRef *key=(const CFStringRef *)dlsym(RTLD_DEFAULT,"kAXTrustedCheckOptionTargetBundleIdentifier");
    return key && *key?(__bridge NSString *)*key:nil;
}
static BOOL scopedTrust(NSString *bundleID) {
    NSString *key=targetOption();
    if(!key.length || !bundleID.length) return NO;
    NSDictionary *opts=@{key:bundleID,(__bridge NSString *)kAXTrustedCheckOptionPrompt:@NO};
    return AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)opts);
}
static id readAX(AXUIElementRef element,CFStringRef attribute,AXError *error) {
    CFTypeRef value=nullptr;
    *error=AXUIElementCopyAttributeValue(element,attribute,&value);
    return CFBridgingRelease(value);
}
static BOOL coversDisplay(CGRect frame,NSArray<NSValue *> *screens) {
    for(NSValue *screen in screens){
        CGRect r=screen.rectValue;
        if(fabs(r.origin.x-frame.origin.x)<=2 && fabs(r.origin.y-frame.origin.y)<=2 &&
           fabs(r.size.width-frame.size.width)<=2 && fabs(r.size.height-frame.size.height)<=2) return YES;
    }
    return NO;
}
static BOOL wholeWindow(AXUIElementRef win,NSArray *screens) {
    AXError err;
    id pos=readAX(win,kAXPositionAttribute,&err);
    id size=readAX(win,kAXSizeAttribute,&err);
    CGRect r=CGRectZero;
    return pos && size && CFGetTypeID((__bridge CFTypeRef)pos)==AXValueGetTypeID() &&
        CFGetTypeID((__bridge CFTypeRef)size)==AXValueGetTypeID() &&
        AXValueGetValue((__bridge AXValueRef)pos,(AXValueType)kAXValueCGPointType,&r.origin) &&
        AXValueGetValue((__bridge AXValueRef)size,(AXValueType)kAXValueCGSizeType,&r.size) && coversDisplay(r,screens);
}

enum class ScreenStep { wait, ready, full, partial, denied, unavailable, changed, failed };
struct ScreenPlan {
    bool sent=false, done=false;
    // The single permitted write is consumed even if the server times out.
    bool advance(ScreenStep step, bool expired, bool cancelled) {
        if(done) return false;
        if(expired || cancelled || (step!=ScreenStep::wait && step!=ScreenStep::ready && !(step==ScreenStep::partial && sent))){
            done=true; return false;
        }
        if(step!=ScreenStep::ready || sent) return false;
        sent=true; return true;
    }
};

static NSInteger screenMode(NSDictionary *d) {
    if(![d[@"full"] boolValue]) return 0;
    return [d[@"screenKey"] isEqual:@"F11"]?2:1;
}
static NSString *modeName(NSDictionary *d) {
    return (@[@"关闭全屏",@"系统全屏",@"F11（实验）"])[screenMode(d)];
}
// Scope only the optional work-window action. Target termination continues
// to require the original ID + path pair. Some wrapper-launched GUI apps
// have a bundle URL but report no runtime identifier.
static BOOL screenMatch(NSRunningApplication *a, NSDictionary *d) {
    if(!a || a.terminated || ![d[@"id"] length]) return NO;
    if(a.bundleIdentifier.length) return matches(a,d);
    NSURL *package=[NSURL fileURLWithPath:d[@"path"]];
    if(![normalized(a.bundleURL) isEqual:normalized(package)] || !valid(d)) return NO;
    NSURL *declared=mainExecutable(package), *actual=canonical(a.executableURL);
    if(!declared || !actual || ![NSFileManager.defaultManager isExecutableFileAtPath:actual.path]) return NO;
    NSURL *dir=[package URLByAppendingPathComponent:@"Contents/MacOS"];
    if(![normalized(actual.URLByDeletingLastPathComponent) isEqual:normalized(dir)]) return NO;
    if([normalized(actual) isEqual:normalized(declared)]) return YES;
    NSURL *wrapped=[dir URLByAppendingPathComponent:[declared.lastPathComponent stringByAppendingString:@"-bin"]];
    return [normalized(actual) isEqual:normalized(wrapped)] && [actual.lastPathComponent isEqual:wrapped.lastPathComponent];
}
static BOOL sameBirth(NSRunningApplication *original,NSRunningApplication *now,NSDictionary *d){
    return original && now && original.processIdentifier>0 &&
        original.processIdentifier==now.processIdentifier &&
        ((!original.launchDate && !now.launchDate) || [original.launchDate isEqual:now.launchDate]) &&
        [original isEqual:now] && screenMatch(original,d) && screenMatch(now,d);
}
static BOOL sendPair(pid_t pid,BOOL permitted,BOOL knownFull,BOOL (^stillValid)(void),
                     void (^post)(pid_t,CGEventRef)) {
    if(pid<=0 || !permitted || knownFull || !stillValid()) return NO;
    CGEventRef down=CGEventCreateKeyboardEvent(nullptr,kVK_F11,true);
    CGEventRef up=CGEventCreateKeyboardEvent(nullptr,kVK_F11,false);
    BOOL ready=down && up && stillValid();
    if(ready){
        CGEventSetFlags(down,kCGEventFlagMaskSecondaryFn);
        CGEventSetFlags(up,kCGEventFlagMaskSecondaryFn);
        post(pid,down); post(pid,up);
    }
    if(down) CFRelease(down);
    if(up) CFRelease(up);
    return ready;
}
@interface FullScreenSession : NSObject {
@public
    NSRunningApplication *process;
    NSDictionary *entry;
    double deadline;
    ScreenPlan plan;
    id windowRef;
    NSArray *screens;
    BOOL posted;
    NSString *diagnosis;
}
@property(atomic) BOOL cancelled;
@property(atomic,copy) NSString *status;
- (void)start;
- (void)tick;
@end

@implementation FullScreenSession
- (BOOL)current {
    if(self.cancelled || process.terminated) return NO;
    return sameBirth(process,[NSRunningApplication runningApplicationWithProcessIdentifier:process.processIdentifier],entry);
}
- (void)start {
    deadline=NSProcessInfo.processInfo.systemUptime+20+MIN(0.0,process.launchDate.timeIntervalSinceNow);
    self.status=@"等待应用完成启动";
    [self later];
}
- (void)later {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,500*NSEC_PER_MSEC),dispatch_get_main_queue(),^{ [self tick]; });
}
- (void)note:(NSString *)stage error:(AXError)error {
    diagnosis=error==kAXErrorSuccess?stage:[NSString stringWithFormat:@"%@ (AXError %d)",stage,(int)error];
}
- (BOOL)authorized {
    if(!targetOption()){ diagnosis=@"系统缺少指定应用授权接口"; return NO; }
    if(!scopedTrust(entry[@"id"])){ diagnosis=@"当前版本未通过指定应用授权检查，请核对升级后的单项授权"; return NO; }
    return YES;
}
- (id)candidate {
    pid_t pid=process.processIdentifier;
    __attribute__((objc_precise_lifetime)) id owner=CFBridgingRelease(AXUIElementCreateApplication(pid));
    if(!owner){ diagnosis=@"无法创建目标 AX 对象"; return nil; }
    AXUIElementRef app=(__bridge AXUIElementRef)owner;
    AXUIElementSetMessagingTimeout(app,.35f);
    AXError err;
    id win=readAX(app,kAXMainWindowAttribute,&err);
    if(!win && (err==kAXErrorNoValue || err==kAXErrorAttributeUnsupported)){
        AXError fallback;
        id list=readAX(app,kAXWindowsAttribute,&fallback);
        if([list isKindOfClass:NSArray.class] && [list count]==1) win=[list firstObject];
        else {
            diagnosis=[NSString stringWithFormat:@"AXMainWindow %d · AXWindows %d · 未找到唯一窗口",(int)err,(int)fallback];
            return nil;
        }
    }
    if(!win || CFGetTypeID((__bridge CFTypeRef)win)!=AXUIElementGetTypeID()){
        [self note:@"AXMainWindow 不可访问" error:err]; return nil;
    }
    AXUIElementRef w=(__bridge AXUIElementRef)win;
    pid_t actual=0;
    err=AXUIElementGetPid(w,&actual);
    if(err!=kAXErrorSuccess || actual!=pid){ [self note:@"窗口 PID 不符" error:err]; return nil; }
    AXUIElementSetMessagingTimeout(w,.35f);
    if(screenMode(entry)==2){
        id focused=readAX(app,kAXFocusedWindowAttribute,&err);
        if(focused && ![focused isEqual:win]){ diagnosis=@"目标进程的焦点窗口不是主窗口"; return nil; }
        if(!focused && err!=kAXErrorNoValue && err!=kAXErrorAttributeUnsupported){
            [self note:@"目标 AXFocusedWindow 无法核对" error:err]; return nil;
        }
    }
    id kind=readAX(w,kAXSubroleAttribute,&err);
    BOOL missingKind=!kind && (err==kAXErrorAttributeUnsupported || err==kAXErrorNoValue);
    if(missingKind){
        id role=readAX(w,kAXRoleAttribute,&err);
        if(![role isEqual:@"AXWindow"]){ [self note:@"无法识别普通窗口" error:err]; return nil; }
    } else if(![kind isEqual:@"AXStandardWindow"]){
        [self note:[NSString stringWithFormat:@"等待标准主窗口 · %@",kind ?: @"无子角色"] error:err]; return nil;
    }
    id modal=readAX(w,kAXModalAttribute,&err);
    if((missingKind && ![modal isEqual:@NO]) || [modal isEqual:@YES] || (!modal && err!=kAXErrorAttributeUnsupported)){
        [self note:@"模态窗口或无法检查 AXModal" error:err]; return nil;
    }
    id minimized=readAX(w,kAXMinimizedAttribute,&err);
    if([minimized isEqual:@YES]){ diagnosis=@"窗口已最小化"; return nil; }
    return win;
}
- (ScreenStep)probe {
    if(self.cancelled || ![self authorized]) return ScreenStep::denied;
    NSRunningApplication *running=[NSRunningApplication runningApplicationWithProcessIdentifier:process.processIdentifier];
    if(!running || (!running.finishedLaunching && running.bundleIdentifier.length)){ diagnosis=@"等待应用启动完成"; return ScreenStep::wait; }
    id win=[self candidate];
    if(!win) return ScreenStep::wait;
    if(windowRef && ![windowRef isEqual:win]){
        if(plan.sent) return ScreenStep::changed;
        windowRef=nil;
    }
    AXUIElementRef w=(__bridge AXUIElementRef)win;
    AXError err;
    id full=readAX(w,CFSTR("AXFullScreen"),&err);
    BOOL readable=full && CFGetTypeID((__bridge CFTypeRef)full)==CFBooleanGetTypeID();
    if(readable && [full boolValue]) return wholeWindow(w,screens)?ScreenStep::full:ScreenStep::partial;
    BOOL f11=screenMode(entry)==2;
    if(!readable){
        [self note:@"AXFullScreen 不可读" error:err];
        if(err==kAXErrorAPIDisabled) return ScreenStep::denied;
        if(err!=kAXErrorAttributeUnsupported && err!=kAXErrorNoValue) return ScreenStep::wait;
        if(!f11) return ScreenStep::unavailable;
    }
    if(plan.sent) return ScreenStep::wait;
    if(f11){
        if(!CGPreflightPostEventAccess()){ diagnosis=@"系统未通过按键投递预检，未发送 F11"; return ScreenStep::denied; }
    } else {
        Boolean writable=false;
        err=AXUIElementIsAttributeSettable(w,CFSTR("AXFullScreen"),&writable);
        if(err!=kAXErrorSuccess || !writable){
            [self note:@"AXFullScreen 不可写" error:err];
            return err==kAXErrorCannotComplete?ScreenStep::wait:ScreenStep::unavailable;
        }
    }
    // Do not operate on a project chooser or a splash that has no usable
    // window controls. A writable native full-screen property also works
    // when the app does not expose the green button in its AX hierarchy.
    id green=readAX(w,CFSTR("AXFullScreenButton"),&err) ?: readAX(w,kAXZoomButtonAttribute,&err);
    if(green && CFGetTypeID((__bridge CFTypeRef)green)==AXUIElementGetTypeID()){
        if(![readAX((__bridge AXUIElementRef)green,kAXEnabledAttribute,&err) isEqual:@YES]){
            [self note:@"全屏按钮不可用" error:err]; return ScreenStep::wait;
        }
    } else {
        if(err!=kAXErrorAttributeUnsupported && err!=kAXErrorNoValue){
            [self note:@"全屏按钮检查失败" error:err]; return ScreenStep::wait;
        }
        Boolean resizable=false;
        err=AXUIElementIsAttributeSettable(w,kAXSizeAttribute,&resizable);
        if(err!=kAXErrorSuccess || !resizable){
            [self note:@"无可用全屏按钮且非可调整大小窗口" error:err]; return ScreenStep::wait;
        }
    }
    // Require the same candidate across two observations before first use.
    if(!windowRef){ windowRef=win; diagnosis=@"等待窗口稳定"; return ScreenStep::wait; }
    return ScreenStep::ready;
}
- (BOOL)writeOnce {
    if(!windowRef || ![self current] || ![self authorized]) return NO;
    id fresh=[self candidate];
    if(!fresh || ![windowRef isEqual:fresh]) { if(fresh) diagnosis=@"主窗口已变化"; return NO; }
    AXUIElementRef w=(__bridge AXUIElementRef)fresh;
    AXError err;
    id full=readAX(w,CFSTR("AXFullScreen"),&err);
    BOOL known=full && CFGetTypeID((__bridge CFTypeRef)full)==CFBooleanGetTypeID();
    if(known && [full boolValue]){ diagnosis=@"窗口已全屏，未操作"; return NO; }
    if(!known && (screenMode(entry)!=2 || (err!=kAXErrorAttributeUnsupported && err!=kAXErrorNoValue))){
        [self note:@"复查 AXFullScreen 失败" error:err]; return NO;
    }
    BOOL (^validNow)(void)=^BOOL{
        return [self current] && !self.cancelled && NSProcessInfo.processInfo.systemUptime<self->deadline;
    };
    if(!validNow()){ diagnosis=@"已取消、进程变化或超时"; return NO; }
    if(screenMode(entry)==2){
        posted=sendPair(process.processIdentifier,CGPreflightPostEventAccess(),NO,validNow,
                        ^(pid_t pid,CGEventRef event){ CGEventPostToPid(pid,event); });
        diagnosis=posted?@"已调用 PID 定向 F11，送达未确认":@"投递预检或进程复查未通过，未发送";
        return posted;
    }
    err=AXUIElementSetAttributeValue(w,CFSTR("AXFullScreen"),kCFBooleanTrue);
    [self note:err==kAXErrorSuccess?@"已请求系统全屏":@"设置 AXFullScreen 失败" error:err];
    return err==kAXErrorSuccess;
}
- (void)tick {
    if(self.cancelled || plan.done) return;
    if(![self current]) { self.status=@"进程已变化，跳过"; self.cancelled=YES; return; }
    if(NSProcessInfo.processInfo.systemUptime>=deadline){
        plan.done=true; self.status=[@"超时 · " stringByAppendingString:self.status]; return;
    }
    NSMutableArray *bounds=[NSMutableArray new];
    for(NSScreen *s in NSScreen.screens){
        NSNumber *display=s.deviceDescription[@"NSScreenNumber"];
        if(display) [bounds addObject:[NSValue valueWithRect:CGDisplayBounds(display.unsignedIntValue)]];
    }
    screens=bounds;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0), ^{
        if(self.cancelled) return;
        self->diagnosis=nil;
        ScreenStep step=[self probe];
        bool expired=NSProcessInfo.processInfo.systemUptime>=self->deadline;
        if(self->plan.advance(step,expired,self.cancelled)){
            if(![self writeOnce]) {step=ScreenStep::failed; self->plan.done=true;}
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if(self.cancelled) return;
            NSString *message=self->diagnosis ?: @"等待窗口就绪";
            if(expired) message=@"已超时";
            else if(step==ScreenStep::full) message=@"已确认系统全屏和整屏范围";
            else if(step==ScreenStep::partial) message=@"检测到全屏，未确认整屏范围";
            else if(step==ScreenStep::changed) message=@"窗口已变化，未继续";
            else if(step==ScreenStep::wait && self->plan.sent && !self->diagnosis) message=@"未确认全屏，不再发送";
            if(self->posted && ![message containsString:@"PID 定向"]) message=[@"已调用定向 F11，送达未知 · " stringByAppendingString:message];
            self.status=message;
            if(!self->plan.done) [self later];
        });
    });
}
@end
