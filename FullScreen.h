#pragma once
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

@interface FullScreenSession : NSObject {
@public
    NSRunningApplication *process;
    NSDictionary *entry;
    double deadline;
    ScreenPlan plan;
    id windowRef;
    NSArray *screens;
    BOOL sawForeground;
}
@property(atomic) BOOL cancelled;
@property(atomic,copy) NSString *status;
- (void)start;
- (void)tick;
@end

@implementation FullScreenSession
- (BOOL)current {
    if(self.cancelled || process.terminated || !matches(process,entry)) return NO;
    NSRunningApplication *now=[NSRunningApplication runningApplicationWithProcessIdentifier:process.processIdentifier];
    return now && [now isEqual:process] && matches(now,entry);
}
- (void)start {
    deadline=NSProcessInfo.processInfo.systemUptime+13+MIN(0.0,process.launchDate.timeIntervalSinceNow);
    sawForeground=process.active; self.status=@"等待主窗口";
    [self later];
}
- (void)later {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,400*NSEC_PER_MSEC),dispatch_get_main_queue(),^{ [self tick]; });
}
- (ScreenStep)probe {
    if(self.cancelled || !scopedTrust(entry[@"id"])) return ScreenStep::denied;
    pid_t pid=process.processIdentifier;
    __attribute__((objc_precise_lifetime)) id owner=CFBridgingRelease(AXUIElementCreateApplication(pid));
    if(!owner) return ScreenStep::unavailable;
    AXUIElementRef app=(__bridge AXUIElementRef)owner;
    AXUIElementSetMessagingTimeout(app,0.35f);
    AXError err;
    __attribute__((objc_precise_lifetime)) id candidate=readAX(app,kAXMainWindowAttribute,&err);
    if(err==kAXErrorAPIDisabled) return ScreenStep::denied;
    if(!candidate || CFGetTypeID((__bridge CFTypeRef)candidate)!=AXUIElementGetTypeID()) return ScreenStep::wait;
    if(windowRef && !CFEqual((__bridge CFTypeRef)windowRef,(__bridge CFTypeRef)candidate)) return ScreenStep::changed;
    AXUIElementRef w=(__bridge AXUIElementRef)candidate;
    pid_t actual=0;
    if(AXUIElementGetPid(w,&actual)!=kAXErrorSuccess || actual!=pid) return ScreenStep::changed;
    AXUIElementSetMessagingTimeout(w,0.35f);
    if(![readAX(w,kAXSubroleAttribute,&err) isEqual:@"AXStandardWindow"]) return ScreenStep::wait;
    id full=readAX(w,CFSTR("AXFullScreen"),&err);
    if(err==kAXErrorAPIDisabled) return ScreenStep::denied;
    if(err==kAXErrorAttributeUnsupported) return ScreenStep::unavailable;
    if(!full || CFGetTypeID((__bridge CFTypeRef)full)!=CFBooleanGetTypeID()) return ScreenStep::wait;
    if([full boolValue]) return wholeWindow(w,screens)?ScreenStep::full:ScreenStep::partial;
    if(plan.sent) return ScreenStep::wait;
    if([readAX(w,kAXModalAttribute,&err) isEqual:@YES]) return ScreenStep::wait;
    id green=readAX(w,CFSTR("AXFullScreenButton"),&err) ?: readAX(w,kAXZoomButtonAttribute,&err);
    if(!green || CFGetTypeID((__bridge CFTypeRef)green)!=AXUIElementGetTypeID() ||
       ![readAX((__bridge AXUIElementRef)green,kAXEnabledAttribute,&err) isEqual:@YES]) return ScreenStep::wait;
    Boolean writable=false;
    if(AXUIElementIsAttributeSettable(w,CFSTR("AXFullScreen"),&writable)!=kAXErrorSuccess || !writable)
        return ScreenStep::unavailable;
    windowRef=candidate;
    return ScreenStep::ready;
}
- (BOOL)writeOnce {
    if(!windowRef || !scopedTrust(entry[@"id"]) || ![self current] || !process.active ||
       NSProcessInfo.processInfo.systemUptime>=deadline || self.cancelled) return NO;
    // Recheck the same standard main window immediately before the only write.
    AXUIElementRef w=(__bridge AXUIElementRef)windowRef;
    AXError error;
    if(![readAX(w,kAXMainAttribute,&error) isEqual:@YES] ||
       ![readAX(w,CFSTR("AXFullScreen"),&error) isEqual:@NO] ||
       ![self current] || !process.active || self.cancelled ||
       NSProcessInfo.processInfo.systemUptime>=deadline) return NO;
    return AXUIElementSetAttributeValue(w,CFSTR("AXFullScreen"),kCFBooleanTrue)==kAXErrorSuccess;
}
- (void)tick {
    if(self.cancelled || plan.done) return;
    if(![self current]) { self.status=@"进程已变化，跳过"; self.cancelled=YES; return; }
    if(NSProcessInfo.processInfo.systemUptime>=deadline){
        plan.done=true; self.status=plan.sent?@"未确认整个屏幕，不再尝试":@"主窗口超时或不可访问"; return;
    }
    if(!plan.sent && !process.active){
        if(sawForeground){ self.status=@"已切换应用，跳过"; self.cancelled=YES; }
        else [self later];
        return;
    }
    sawForeground=YES;
    NSMutableArray *bounds=[NSMutableArray new];
    for(NSScreen *s in NSScreen.screens){
        NSNumber *display=s.deviceDescription[@"NSScreenNumber"];
        if(display) [bounds addObject:[NSValue valueWithRect:CGDisplayBounds(display.unsignedIntValue)]];
    }
    screens=bounds;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0), ^{
        if(self.cancelled) return;
        ScreenStep step=[self probe];
        bool expired=NSProcessInfo.processInfo.systemUptime>=self->deadline;
        if(self->plan.advance(step,expired,self.cancelled)){
            if(![self writeOnce]) {step=ScreenStep::failed; self->plan.done=true;}
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if(self.cancelled) return;
            if(expired){ self.status=@"超时，未确认整个屏幕"; return; }
            switch(step){
                case ScreenStep::denied: self.status=@"无法核实指定应用授权，已跳过"; break;
                case ScreenStep::unavailable: self.status=@"主窗口不支持可写的系统全屏"; break;
                case ScreenStep::full: self.status=@"已确认系统全屏和整屏范围"; break;
                case ScreenStep::changed: self.status=@"窗口已改变，已跳过"; break;
                case ScreenStep::failed: self.status=@"请求未确认或已切换应用，不重试"; break;
                default:
                    if(self->plan.done) self.status=@"已有全屏状态，未确认整个屏幕";
                    else { if(self->plan.sent) self.status=@"正在核实全屏"; [self later]; }
            }
        });
    });
}
@end
