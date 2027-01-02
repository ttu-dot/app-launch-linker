#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <Cocoa/Cocoa.h>
#import <ServiceManagement/ServiceManagement.h>
#include "Engine.hpp"

static NSWorkspace *space() { return NSWorkspace.sharedWorkspace; }
static NSURL *canonical(NSURL *u) { return u.URLByStandardizingPath.URLByResolvingSymlinksInPath; }
static NSString *identity(NSURL *u) {
    if (!u.isFileURL || ![u.pathExtension.lowercaseString isEqual:@"app"]) return nil;
    NSURL *info=[u URLByAppendingPathComponent:@"Contents/Info.plist"];
    NSDictionary *d=[NSDictionary dictionaryWithContentsOfURL:info];
    NSString *exe=d[@"CFBundleExecutable"], *key=d[@"CFBundleIdentifier"];
    if (![d[@"CFBundlePackageType"] isEqual:@"APPL"] ||
        ![exe isKindOfClass:NSString.class] || (key && ![key isKindOfClass:NSString.class]) ||
        ![exe isEqual:exe.lastPathComponent] ||
        [key isEqual:NSBundle.mainBundle.bundleIdentifier] ||
        ![NSFileManager.defaultManager isExecutableFileAtPath:
          [[u URLByAppendingPathComponent:@"Contents/MacOS"] URLByAppendingPathComponent:exe].path]) return nil;
    return key ?: @"";
}
static NSString *nameOf(NSDictionary *d) { return [d[@"path"] lastPathComponent] ?: @"尚未选择"; }
static BOOL valid(NSDictionary *d) {
    return d && [identity([NSURL fileURLWithPath:d[@"path"]]) isEqual:d[@"id"]];
}
static NSString *normalized(NSURL *u) {
    return canonical(u).path.precomposedStringWithCanonicalMapping;
}
static NSURL *mainExecutable(NSURL *u) {
    NSDictionary *info=[NSDictionary dictionaryWithContentsOfURL:[u URLByAppendingPathComponent:@"Contents/Info.plist"]];
    NSString *exe=info[@"CFBundleExecutable"];
    if(![exe isKindOfClass:NSString.class] || !exe.length || ![exe isEqual:exe.lastPathComponent]) return nil;
    return [[u URLByAppendingPathComponent:@"Contents/MacOS"] URLByAppendingPathComponent:exe];
}
static BOOL matches(NSRunningApplication *a, NSDictionary *d) {
    return !a.terminated && [a.bundleIdentifier isEqual:d[@"id"]] &&
        [normalized(a.bundleURL) isEqual:normalized([NSURL fileURLWithPath:d[@"path"]])];
}
// Work apps may be reported without one of their two identity fields.
// A known conflicting ID always vetoes a path match. A missing ID never
// permits a name or prefix match. Only a target with both fields is controlled.
static NSString *matchWork(NSDictionary *d, NSString *key, NSURL *bundle, NSURL *exe,
                           BOOL multiple, BOOL *found) {
    *found=NO;
    NSURL *chosen=[NSURL fileURLWithPath:d[@"path"]];
    BOOL samePath=[normalized(chosen) isEqual:normalized(bundle)];
    BOOL sameID=key.length && [key isEqual:d[@"id"]];
    BOOL mainOnly=!bundle && exe && [normalized(mainExecutable(chosen)) isEqual:normalized(exe)];
    if(!sameID && !samePath && !mainOnly) return nil;
    if(key.length && [d[@"id"] length] && !sameID) return @"标识不同";
    if(samePath || mainOnly){
        *found=YES;
        return mainOnly?@"主程序路径":sameID?@"标识和路径":@"应用路径";
    }
    if(!sameID || multiple) return @"安装冲突";
    if(bundle && ![bundle.pathComponents containsObject:@"AppTranslocation"] &&
       [NSFileManager.defaultManager fileExistsAtPath:chosen.path]) return @"路径不同";
    *found=YES;
    return @"唯一标识";
}
static NSString *workState(NSDictionary *d, NSArray<NSRunningApplication *> *apps,
                           NSMutableString *report, BOOL *found) {
    NSString *key=d[@"id"], *reason=nil;
    *found=NO;
    NSArray *identified=key.length?[NSRunningApplication runningApplicationsWithBundleIdentifier:key]:@[];
    NSMutableArray *candidates=[identified mutableCopy];
    NSURL *chosen=[NSURL fileURLWithPath:d[@"path"]];
    NSString *chosenPath=normalized(chosen), *exePath=normalized(mainExecutable(chosen));
    for(NSRunningApplication *a in apps){
        if(a.terminated) continue;
        if(a.bundleIdentifier.length && key.length && ![a.bundleIdentifier isEqual:key] && !report) continue;
        if((key.length && [a.bundleIdentifier isEqual:key]) ||
           [normalized(a.bundleURL) isEqual:chosenPath] ||
           (!a.bundleURL && [normalized(a.executableURL) isEqual:exePath])){
            if(![candidates containsObject:a]) [candidates addObject:a];
        }
    }
    BOOL multiple=identified.count>1;
    for(NSRunningApplication *a in candidates){
        if(a.terminated) continue;
        if(key.length && ![normalized(a.bundleURL) isEqual:chosenPath]){
            NSMutableSet *locations=[NSMutableSet set];
            for(NSURL *u in [space() URLsForApplicationsWithBundleIdentifier:key])
                if([NSFileManager.defaultManager fileExistsAtPath:u.path] && ![u.pathComponents containsObject:@"AppTranslocation"])
                    [locations addObject:normalized(u)];
            multiple=multiple || locations.count>1;
        }
        BOOL ok=NO;
        NSString *why=matchWork(d,a.bundleIdentifier,a.bundleURL,a.executableURL,multiple,&ok);
        if(!why) continue;
        if(report) [report appendFormat:@"\n  PID %d · %@ · %@ · %@ · %@",a.processIdentifier,
            a.bundleIdentifier ?: @"无标识",a.bundleURL.path ?: @"无包路径",a.executableURL.path ?: @"无程序路径",why];
        if(ok || !reason) reason=why;
        *found=*found || ok;
    }
    return reason ?: (valid(d)?@"未运行":@"路径失效");
}
#import "FullScreen.h"
static NSImage *glyph() {
    NSImage *i=[NSImage imageWithSize:NSMakeSize(20,18) flipped:NO drawingHandler:^BOOL(NSRect rect){
        [NSColor.blackColor setStroke];
        for(int n=0;n<2;n++){
            NSBezierPath *p=[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(1+n*7,3+n*4,11,8) xRadius:4 yRadius:4];
            p.lineWidth=2; [p stroke];
        }
        return YES;
    }];
    [i setTemplate:YES];
    return i;
}
static constexpr NSInteger rowHeight=35;
@interface WorkList : NSView
@end
@implementation WorkList
- (BOOL)isFlipped { return YES; }
@end

@interface ModePicker : NSPopUpButton
@end
@implementation ModePicker
- (BOOL)acceptsFirstResponder { return YES; }
- (void)keyDown:(NSEvent *)event {
    NSString *s=event.charactersIgnoringModifiers;
    if(s.length==1){
        NSInteger index=self.tag-10000;
        switch([s characterAtIndex:0]){
            case NSLeftArrowFunctionKey: [self.window makeFirstResponder:[self.superview viewWithTag:index]]; return;
            case NSRightArrowFunctionKey: [self.window makeFirstResponder:[self.superview viewWithTag:-100-index]]; return;
        }
    }
    [super keyDown:event];
}
@end
@interface WorkButton : NSButton
@end
@implementation WorkButton
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)becomeFirstResponder {
    BOOL ok=[super becomeFirstResponder];
    if(ok) [self scrollRectToVisible:NSInsetRect(self.bounds,0,-4)];
    return ok;
}
- (void)keyDown:(NSEvent *)event {
    NSString *s=event.charactersIgnoringModifiers;
    if(s.length==1){
        NSInteger col=self.tag<0?2:self.tag>=10000?1:0;
        NSInteger index=col==2?-self.tag-100:col==1?self.tag-10000:self.tag;
        switch([s characterAtIndex:0]){
            case NSUpArrowFunctionKey: --index; break;
            case NSDownArrowFunctionKey: ++index; break;
            case NSLeftArrowFunctionKey: col=MAX(0,col-1); break;
            case NSRightArrowFunctionKey: col=MIN(2,col+1); break;
            case ' ': [self performClick:nil]; return;
            default: [super keyDown:event]; return;
        }
        if(index<1) return;
        NSView *next=[self.superview viewWithTag:col==2?-index-100:col==1?index+10000:index];
        if([next isKindOfClass:WorkButton.class] || [next isKindOfClass:ModePicker.class]) [self.window makeFirstResponder:next];
        return;
    }
    [super keyDown:event];
}
@end

static NSString *productTitle() {
    NSString *version=[NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    return [@"App Launch Linker v" stringByAppendingString:version ?: @"—"];
}
@interface Linker : NSObject <NSApplicationDelegate, NSMenuDelegate> {
@public
    Engine engine;
    NSMutableDictionary<NSString *,FullScreenSession *> *sessions;
    NSMutableDictionary<NSString *,NSDate *> *armed;
    NSMutableDictionary<NSString *,NSArray *> *baseline;
    NSDictionary *target;
    NSMutableArray<NSDictionary *> *works;
    BOOL paused, observing, busy;
    NSInteger delay;
    NSUInteger generation;
    NSTimer *timer;
    NSRunningApplication *launching;
    NSStatusItem *item;
    NSWindow *window,*guide;
    NSTextView *guideText;
    NSButton *guideButton,*closeGuideButton;
    NSMenuItem *versionItem,*guideItem;
    NSView *rows;
    NSTextField *summary,*detail,*seconds,*destination,*approval;
    NSButton *pauseButton,*login,*addButton,*linkBox,*exitBox;
    BOOL linked,autoExit,waitForWork;
    NSStepper *step;
    NSMenuItem *mode,*active,*actual,*toggle,*linkMenu;
    NSString *reason;
}
@end

@implementation Linker
- (void)alert:(NSString *)s {
    NSAlert *a=[NSAlert new]; a.messageText=s;
    [NSApp activateIgnoringOtherApps:YES]; [a runModal];
}
- (void)save {
    NSMutableDictionary *d=[@{@"works":works,@"delay":@(delay),@"paused":@(paused)} mutableCopy];
    d[@"target"]=target;
    d[@"linked"]=@(linked); d[@"autoExit"]=@(autoExit); d[@"waitForWork"]=@(waitForWork);
    [NSUserDefaults.standardUserDefaults setObject:d forKey:@"config"];
}
- (void)applicationDidFinishLaunching:(NSNotification *)note {
    NSDictionary *d=[NSUserDefaults.standardUserDefaults dictionaryForKey:@"config"];
    works=[d[@"works"] mutableCopy] ?: [NSMutableArray new];
    target=d[@"target"]; paused=[d[@"paused"] boolValue]; delay=[d[@"delay"] integerValue] ?: 3;
    linked=!d[@"linked"] || [d[@"linked"] boolValue];
    autoExit=!d[@"autoExit"] || [d[@"autoExit"] boolValue];
    waitForWork=[d[@"waitForWork"] boolValue];
    BOOL migrated=NO;
    for(NSUInteger i=0;i<works.count;i++){
        if(!works[i][@"screenKey"]) continue;
        NSMutableDictionary *row=[works[i] mutableCopy];
        [row removeObjectForKey:@"screenKey"];
        row[@"full"]=@NO;
        works[i]=row;
        migrated=YES;
    }
    if(migrated) [self save];
    sessions=[NSMutableDictionary new]; armed=[NSMutableDictionary new];
    item=[NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    item.button.image=glyph();
    NSMenu *m=[NSMenu new]; m.delegate=self; item.menu=m;
    versionItem=[m addItemWithTitle:productTitle() action:@selector(openGuide:) keyEquivalent:@""];
    [m addItem:NSMenuItem.separatorItem];
    mode=[m addItemWithTitle:@"" action:NULL keyEquivalent:@""];
    active=[m addItemWithTitle:@"" action:NULL keyEquivalent:@""];
    actual=[m addItemWithTitle:@"" action:NULL keyEquivalent:@""];
    [m addItem:NSMenuItem.separatorItem];
    linkMenu=[m addItemWithTitle:@"启用目标联动" action:@selector(toggleTarget:) keyEquivalent:@""];
    toggle=[m addItemWithTitle:@"" action:@selector(flip:) keyEquivalent:@""];
    [m addItemWithTitle:@"重新检查并重试" action:@selector(retry:) keyEquivalent:@""];
    [m addItemWithTitle:@"设置…" action:@selector(show:) keyEquivalent:@","];
    guideItem=[m addItemWithTitle:@"帮助 / Help" action:@selector(openGuide:) keyEquivalent:@"?"];
    [m addItemWithTitle:@"退出 App Launch Linker" action:@selector(exitTool:) keyEquivalent:@"q"];
    for(NSMenuItem *entry in m.itemArray) if(entry.action) entry.target=self;
    [self buildWindow];
    observing=YES;
    [space() addObserver:self forKeyPath:@"runningApplications" options:0 context:nullptr];
    for(NSNotificationName event in @[NSWorkspaceDidWakeNotification,NSWorkspaceDidLaunchApplicationNotification,NSWorkspaceDidTerminateApplicationNotification])
        [space().notificationCenter addObserver:self selector:@selector(wake:) name:event object:nil];
    [self sync:NO];
    if(!d) [self show:nil];
}
- (void)shutdown {
    if(!observing) return;
    observing=NO; generation++;
    for(FullScreenSession *task in sessions.allValues) task.cancelled=YES;
    [sessions removeAllObjects]; [armed removeAllObjects]; [baseline removeAllObjects];
    [launching removeObserver:self forKeyPath:@"finishedLaunching"]; launching=nil;
    [timer invalidate]; [space() removeObserver:self forKeyPath:@"runningApplications"];
    [space().notificationCenter removeObserver:self];
}
- (void)applicationWillTerminate:(NSNotification *)n { [self shutdown]; }
- (void)exitTool:(id)x { [self shutdown]; [NSApp terminate:nil]; }
- (void)observeValueForKeyPath:(NSString *)k ofObject:(id)o change:(NSDictionary *)d context:(void *)c {
    dispatch_async(dispatch_get_main_queue(), ^{ [self sync:NO]; });
}
- (void)wake:(NSNotification *)n { dispatch_async(dispatch_get_main_queue(), ^{ [self sync:NO]; }); }
- (void)applicationDidBecomeActive:(NSNotification *)n { [self sync:NO]; }
- (void)menuWillOpen:(NSMenu *)m { [self sync:NO]; }
- (void)retry:(id)x { [self sync:YES]; }
- (void)flip:(id)x { paused=!paused; [self save]; [self sync:YES]; }
- (void)toggleTarget:(id)sender { [linkBox performClick:nil]; }
- (void)changeLink:(NSButton *)button {
    if(button==linkBox) linked=button.state==NSControlStateValueOn;
    else autoExit=button.state==NSControlStateValueOn;
    waitForWork=YES;
    [self save]; [self sync:NO];
}
- (void)sync:(BOOL)retry {
    if(!observing) return;
    [timer invalidate]; timer=nil;
    NSArray *apps=space().runningApplications;
    [self syncScreens:apps];
    NSMutableArray *names=[NSMutableArray new];
    for(NSUInteger i=0;i<works.count;i++){
        NSDictionary *d=works[i];
        BOOL found=NO;
        NSString *why=workState(d,apps,nil,&found);
        BOOL enabled=[d[@"on"] boolValue];
        if(found && enabled) [names addObject:nameOf(d)];
        NSTextField *label=(NSTextField *)[rows viewWithTag:1000+i];
        label.stringValue=!enabled?@"已禁用":!found?why:
            [why isEqual:@"标识和路径"]?@"运行中":[why isEqual:@"唯一标识"]?@"运行·标识":@"运行·路径";
        label.toolTip=why;
    }
    NSRunningApplication *app=nil;
    BOOL conflict=NO;
    for(NSRunningApplication *a in apps) if(!a.terminated && [a.bundleIdentifier isEqual:target[@"id"]]){
        if(!matches(a,target) || app) conflict=YES;
        else app=a;
    }
    NSString *blocked=!target?@"请先选择联动目标":!valid(target)?@"目标路径失效，请重新选择":
        conflict?@"存在同标识的其他实例，已停止控制":nil;
    // Workspace snapshots can retain an earlier launch flag. Re-resolve only
    // the configured target, preserving the exact PID and bundle URL check.
    if(app){
        for(NSRunningApplication *fresh in [NSRunningApplication runningApplicationsWithBundleIdentifier:target[@"id"]]){
            if(fresh.processIdentifier==app.processIdentifier && matches(fresh,target) && fresh.finishedLaunching){
                app=fresh;
                break;
            }
        }
    }
    if(launching && (launching.processIdentifier!=app.processIdentifier || app.finishedLaunching)){
        [launching removeObserver:self forKeyPath:@"finishedLaunching"]; launching=nil;
    }
    if(!launching && app && !app.finishedLaunching){
        launching=app;
        [launching addObserver:self forKeyPath:@"finishedLaunching" options:0 context:nullptr];
    }
    double now=NSProcessInfo.processInfo.systemUptime;
    if(waitForWork && linked && autoExit && !paused && !blocked && names.count){
        waitForWork=NO; [self save];
    }
    Engine::Action action=engine.update(now,names.count>0,app.processIdentifier,
        paused || !linked || blocked!=nil,retry,(int)delay,app.finishedLaunching,linked && autoExit && !waitForWork);
    if(engine.issue==Engine::ok) reason=nil;
    if(action==Engine::start){
        NSUInteger token=++generation;
        NSWorkspaceOpenConfiguration *c=[NSWorkspaceOpenConfiguration configuration];
        c.activates=NO; c.createsNewApplicationInstance=NO;
        [space() openApplicationAtURL:[NSURL fileURLWithPath:target[@"path"]] configuration:c
          completionHandler:^(NSRunningApplication *result,NSError *error){
            dispatch_async(dispatch_get_main_queue(), ^{
                if(token!=self->generation || !self->observing) return;
                if(self->engine.pending==Engine::start && (error || !result)){
                    self->engine.fail(); self->reason=error.localizedDescription ?: @"启动失败";
                }
                [self sync:NO];
            });
        }];
    } else if(action==Engine::stop && !app.terminated && ![app terminate]){
        engine.fail(); reason=@"目标拒绝退出";
    }
    double deadline=engine.due ?: engine.timeout;
    if(deadline){
        timer=[NSTimer timerWithTimeInterval:MAX(0.01,deadline-NSProcessInfo.processInfo.systemUptime)
            repeats:NO block:^(NSTimer *t){ [self sync:NO]; }];
        [NSRunLoop.mainRunLoop addTimer:timer forMode:NSRunLoopCommonModes];
    }
    NSString *issue=reason ?: (engine.issue==Engine::disappeared?@"目标已退出，本轮不再重启":
        engine.issue==Engine::launchFailed?@"启动超时或失败":engine.issue==Engine::quitFailed?@"退出超时或被拒绝":nil);
    NSString *status=blocked ?: issue ?: (engine.pending==Engine::start?@"正在启动":
        engine.pending==Engine::stop?@"已请求退出":engine.due?@"等待退出":app?@"运行中":@"未运行");
    mode.title=paused?@"全部自动化已暂停":!linked?@"仅工作应用全屏":autoExit?@"目标联动 · 启动和退出":@"目标联动 · 仅启动";
    item.button.title=paused?@" Ⅱ":linked && (issue || (target && blocked))?@" !":@"";
    linkMenu.state=linked;
    toggle.title=paused?@"恢复全部自动化":@"暂停全部自动化";
    pauseButton.title=toggle.title;
    active.title=[@"工作中 · " stringByAppendingString:names.count?[names componentsJoinedByString:@"、"]:@"无"];
    actual.title=!linked?@"目标联动已关闭 · 仅检查工作应用全屏":[NSString stringWithFormat:@"%@ · %@%@",nameOf(target),status,app?@"（进程在运行）":@""];
    summary.stringValue=[NSString stringWithFormat:@"工作应用 (%lu)    %@",(unsigned long)works.count,active.title]; summary.toolTip=active.title;
    detail.stringValue=actual.title; detail.toolTip=actual.title;
#ifdef TESTING
    NSLog(@"%@ %@ %@",mode.title,active.title,actual.title);
#endif
    linkBox.state=linked; exitBox.state=autoExit; exitBox.enabled=linked;
    seconds.enabled=step.enabled=linked && autoExit;
    destination.stringValue=target[@"path"] ?: (linked?@"请选择目标，或关闭目标联动以单独使用全屏":@"无需选择目标，可直接添加工作应用");
    destination.toolTip=destination.stringValue;
    seconds.stringValue=[NSString stringWithFormat:@"退出延迟  %ld 秒",(long)delay]; step.integerValue=delay;
    SMAppServiceStatus s=SMAppService.mainAppService.status;
    login.state=s==SMAppServiceStatusEnabled?NSControlStateValueOn:s==SMAppServiceStatusRequiresApproval?NSControlStateValueMixed:NSControlStateValueOff;
    approval.stringValue=s==SMAppServiceStatusRequiresApproval?@"等待系统批准":s==SMAppServiceStatusNotFound?@"系统未找到登录项":@"";
}
- (NSTextField *)label:(NSView *)v x:(int)x y:(int)y width:(int)w {
    NSTextField *f=[NSTextField labelWithString:@""];
    f.frame=NSMakeRect(x,y,w,22); f.lineBreakMode=NSLineBreakByTruncatingMiddle;
    [v addSubview:f]; return f;
}
- (NSButton *)button:(NSString *)title action:(SEL)a view:(NSView *)v x:(int)x y:(int)y width:(int)w {
    NSButton *b=[NSButton buttonWithTitle:title target:self action:a];
    b.frame=NSMakeRect(x,y,w,32); [v addSubview:b]; return b;
}
- (void)openGuide:(id)sender {
    if(!guide){
        guide=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,500,408)
            styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskResizable
            backing:NSBackingStoreBuffered defer:NO];
        guide.title=[@"帮助 · " stringByAppendingString:productTitle()];
        guide.releasedWhenClosed=NO;
        guide.contentMinSize=NSMakeSize(390,280);
        [guide center];
        NSScrollView *scroll=[[NSScrollView alloc] initWithFrame:NSMakeRect(16,56,468,336)];
        scroll.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;
        scroll.hasVerticalScroller=YES; scroll.borderType=NSBezelBorder;
        [guide.contentView addSubview:scroll];
        guideText=[[NSTextView alloc] initWithFrame:NSMakeRect(0,0,scroll.contentSize.width,scroll.contentSize.height)];
        guideText.minSize=NSMakeSize(0,0); guideText.maxSize=NSMakeSize(CGFLOAT_MAX,CGFLOAT_MAX);
        guideText.verticallyResizable=YES; guideText.horizontallyResizable=NO;
        guideText.autoresizingMask=NSViewWidthSizable;
        guideText.textContainer.containerSize=NSMakeSize(scroll.contentSize.width,CGFLOAT_MAX);
        guideText.textContainer.widthTracksTextView=YES;
        guideText.textContainerInset=NSMakeSize(9,12);
        guideText.editable=NO; guideText.selectable=YES;
        scroll.documentView=guideText;
        NSMutableAttributedString *body=[NSMutableAttributedString new];
        auto section=^(NSString *heading,NSString *text){
            NSMutableParagraphStyle *style=[NSMutableParagraphStyle new];
            style.lineSpacing=3; style.paragraphSpacing=6;
            [body appendAttributedString:[[NSAttributedString alloc] initWithString:[heading stringByAppendingString:@"\n"]
                attributes:@{NSFontAttributeName:[NSFont boldSystemFontOfSize:15],NSForegroundColorAttributeName:NSColor.labelColor,NSParagraphStyleAttributeName:style}]];
            [body appendAttributedString:[[NSAttributedString alloc] initWithString:[text stringByAppendingString:@"\n\n"]
                attributes:@{NSFontAttributeName:[NSFont systemFontOfSize:14],NSForegroundColorAttributeName:NSColor.textColor,NSParagraphStyleAttributeName:style}]];
        };
        section(@"选择自动化方式",@"只要全屏时，取消「启用目标联动」，无需选择目标。需要联动时点「选择目标」，例如 TourBox Console。点「添加工作应用」选择主程序，勾选启用。「移除」只从列表删除。");
        section(@"启动和退出",@"联动开启时，任一工作应用运行即启动目标。取消自动退出可让目标继续运行。开启自动退出时，最后一个工作应用退出后默认等 3 秒复查（可调 1 至 5 秒），也可能关闭手动打开的目标。重新勾选后等工作应用运行再计时。菜单栏的「启用目标联动」与设置同步。「暂停全部自动化」同时暂停联动与全屏。关闭开关或暂停可取消倒计时，已发出的请求无法撤回。");
        section(@"没有触发怎么办？",@"保持工作应用打开，点「匹配诊断」检查路径、启用状态和运行情况。分享诊断前请遮盖私人路径。手动退出目标后，本轮不会反复启动，可点「手动重试」。");
        section(@"启动后全屏（默认关闭）",@"选「系统全屏」，下次启动时尝试一次。只为指定应用授权，不要授予全局控制。无法核实权限就跳过。");
        section(@"登录与升级",@"「登录时启动」默认关闭。开启后可在系统登录项中批准。升级时退出工具，再用新版替换旧版即可保留配置，不要恢复默认。");
        section(@"卸载",@"点「准备卸载」注销登录项，可选清除配置。工具退出后，将它拖到废纸篓。");
        [guideText.textStorage setAttributedString:body];
        closeGuideButton=[self button:@"关闭" action:@selector(closeGuide:) view:guide.contentView x:388 y:12 width:100];
        closeGuideButton.autoresizingMask=NSViewMinXMargin|NSViewMaxYMargin;
        closeGuideButton.keyEquivalent=@"\033";
    }
    [guide makeKeyAndOrderFront:nil];
    [guideText scrollRangeToVisible:NSMakeRange(0,0)];
    [NSApp activateIgnoringOtherApps:YES];
}
- (void)closeGuide:(id)sender { [guide close]; }

- (void)buildWindow {
    window=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,600,506)
        styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable|NSWindowStyleMaskResizable
        backing:NSBackingStoreBuffered defer:NO];
    window.title=productTitle(); window.releasedWhenClosed=NO;
    window.contentMinSize=NSMakeSize(600,480);
    window.contentMaxSize=NSMakeSize(600,900);
    [window center];
    NSView *v=window.contentView;
    detail=[self label:v x:22 y:458 width:436]; detail.font=[NSFont boldSystemFontOfSize:15];
    destination=[self label:v x:22 y:432 width:556];
    destination.textColor=NSColor.secondaryLabelColor;
    [self button:@"选择目标…" action:@selector(pick:) view:v x:458 y:454 width:124];
    summary=[self label:v x:22 y:390 width:420];
    addButton=[self button:@"添加工作应用…" action:@selector(add:) view:v x:435 y:386 width:147];
    for(NSView *control in v.subviews) control.autoresizingMask=NSViewMinYMargin;
    NSScrollView *scroll=[[NSScrollView alloc] initWithFrame:NSMakeRect(22,191,556,188)];
    scroll.autoresizingMask=NSViewHeightSizable;
    scroll.scrollerStyle=NSScrollerStyleLegacy;
    scroll.autohidesScrollers=NO;
    scroll.hasVerticalScroller=YES; scroll.borderType=NSBezelBorder;
    rows=[[WorkList alloc] initWithFrame:NSMakeRect(0,0,530,1)];
    scroll.documentView=rows; [v addSubview:scroll];
    seconds=[self label:v x:22 y:151 width:120];
    step=[[NSStepper alloc] initWithFrame:NSMakeRect(144,149,20,28)];
    step.minValue=1; step.maxValue=5; step.target=self; step.action=@selector(changeDelay:); [v addSubview:step];
    pauseButton=[self button:@"" action:@selector(flip:) view:v x:268 y:146 width:186];
    [self button:@"手动重试" action:@selector(retry:) view:v x:460 y:146 width:122];
    login=[NSButton checkboxWithTitle:@"登录时启动" target:self action:@selector(changeLogin:)];
    login.allowsMixedState=YES; login.frame=NSMakeRect(22,108,128,24); [v addSubview:login];
    approval=[self label:v x:158 y:107 width:220];
    [self button:@"打开系统登录项…" action:@selector(system:) view:v x:400 y:101 width:182];
    linkBox=[NSButton checkboxWithTitle:@"启用目标联动" target:self action:@selector(changeLink:)];
    linkBox.frame=NSMakeRect(22,66,148,26); [v addSubview:linkBox];
    linkBox.toolTip=@"取消后保留配置，仅处理工作应用全屏";
    exitBox=[NSButton checkboxWithTitle:@"最后一个工作应用退出后，关闭联动目标" target:self action:@selector(changeLink:)];
    exitBox.frame=NSMakeRect(176,66,398,26); [v addSubview:exitBox];
    exitBox.toolTip=@"也可能关闭手动启动的目标。取消可停止倒计时，已发出的请求无法撤回。";
    [self button:@"恢复默认…" action:@selector(reset:) view:v x:18 y:18 width:126];
    [self button:@"匹配诊断…" action:@selector(diagnose:) view:v x:153 y:18 width:126];
    guideButton=[self button:@"帮助 / Help" action:@selector(openGuide:) view:v x:290 y:18 width:139];
    [self button:@"准备卸载…" action:@selector(uninstall:) view:v x:446 y:18 width:136];
    [self rebuild];
}
- (void)rebuild {
    for(NSView *v in [rows.subviews copy]) [v removeFromSuperview];
    [rows setFrameSize:NSMakeSize(530,MAX(1,(NSInteger)works.count*rowHeight))];
    NSView *previous=addButton;
    for(NSUInteger i=0;i<works.count;i++){
        int y=(int)i*rowHeight+1;
        NSDictionary *d=works[i];
        WorkButton *b=[[WorkButton alloc] initWithFrame:NSMakeRect(8,y+4,206,25)];
        [b setButtonType:NSButtonTypeSwitch];
        b.title=nameOf(d); b.target=self; b.action=@selector(enable:);
        b.lineBreakMode=NSLineBreakByTruncatingMiddle;
        b.tag=i+1; b.toolTip=d[@"path"];
        b.state=[d[@"on"] boolValue]?NSControlStateValueOn:NSControlStateValueOff;
        [rows addSubview:b];
        [self label:rows x:216 y:y+5 width:94].tag=1000+i;
        ModePicker *full=[[ModePicker alloc] initWithFrame:NSMakeRect(311,y+2,123,28) pullsDown:NO];
        [full addItemsWithTitles:@[@"关闭全屏",@"系统全屏"]];
        [full selectItemAtIndex:screenMode(d)];
        full.target=self; full.action=@selector(fullScreenOption:); full.tag=10001+i;
        full.toolTip=@"下次启动时尝试一次。结果见匹配诊断。";
        [rows addSubview:full];
        WorkButton *remove=[[WorkButton alloc] initWithFrame:NSMakeRect(438,y,85,32)];
        remove.title=@"移除"; remove.target=self; remove.action=@selector(remove:);
        remove.bezelStyle=NSBezelStyleRounded; remove.tag=-(NSInteger)i-101;
        [rows addSubview:remove];
        previous.nextKeyView=b; b.nextKeyView=full; full.nextKeyView=remove; previous=remove;
    }
    previous.nextKeyView=step;
    [rows scrollPoint:NSZeroPoint];
}
- (void)reveal:(NSInteger)index {
    if(!works.count) { [window makeFirstResponder:addButton]; return; }
    NSInteger i=MIN(index,(NSInteger)works.count-1);
    NSView *b=[rows viewWithTag:i+1];
    [window makeFirstResponder:b];
    [rows scrollRectToVisible:NSMakeRect(0,i*rowHeight,530,rowHeight)];
}
- (void)show:(id)x {
    [self sync:NO]; [window makeKeyAndOrderFront:nil]; [NSApp activateIgnoringOtherApps:YES];
}
- (BOOL)applicationShouldHandleReopen:(NSApplication *)app hasVisibleWindows:(BOOL)visible {
    [self show:nil]; return YES;
}
- (void)changed { [self rebuild]; [self save]; [self sync:NO]; }
- (BOOL)confirmScreen:(NSDictionary *)entry {
    if(!targetOption() || ![entry[@"id"] length]){
        [self alert:@"需要 macOS 27.3 的分应用授权接口及有效应用标识。"];
        return NO;
    }
    if(scopedTrust(entry[@"id"])) return YES;
    NSAlert *a=[NSAlert new];
    a.messageText=[NSString stringWithFormat:@"系统设置 → 隐私与安全性 → 系统与 App 保护覆盖 → App Launch Linker → 仅选择 %@",nameOf(entry)];
    [a addButtonWithTitle:@"取消"]; [a addButtonWithTitle:@"启用"];
    return [a runModal]==NSAlertSecondButtonReturn;
}
- (void)fullScreenOption:(NSPopUpButton *)x {
    NSInteger i=x.tag-10001;
    NSMutableDictionary *d=[works[i] mutableCopy];
    NSInteger choice=x.indexOfSelectedItem;
    if(choice==screenMode(d)) return;
    if(choice && ![self confirmScreen:d]) { [x selectItemAtIndex:screenMode(d)]; return; }
    NSString *path=d[@"path"];
    sessions[path].cancelled=YES;
    [sessions removeObjectForKey:path]; [armed removeObjectForKey:path]; [baseline removeObjectForKey:path];
    d[@"full"]=@(choice==1);
    works[i]=d;
    [self save]; [self sync:NO];
}
- (void)syncScreens:(NSArray<NSRunningApplication *> *)apps {
    if(!baseline) baseline=[NSMutableDictionary new];
    NSMutableSet *enabled=[NSMutableSet new];
    for(NSDictionary *d in works){
        if(paused || ![d[@"on"] boolValue] || !screenMode(d) || ![d[@"id"] length]) continue;
        NSString *path=d[@"path"];
        [enabled addObject:path];
        if(!armed[path]){
            armed[path]=[NSDate date];
            NSMutableArray *existing=[NSMutableArray new];
            for(NSRunningApplication *a in apps)
                if([normalized(a.bundleURL) isEqual:normalized([NSURL fileURLWithPath:path])]) [existing addObject:a];
            baseline[path]=existing;
        }
        FullScreenSession *old=sessions[path];
        if(old && old->process.terminated) old.cancelled=YES;
        for(NSRunningApplication *app in apps){
            if(!screenMatch(app,d) || (old && [old->process isEqual:app])) continue;
            // Only process births after arming qualify. No startup replay,
            // no trigger from activation or from re-enabling an existing PID.
            if(app.launchDate){
                if([app.launchDate compare:armed[path]]!=NSOrderedDescending || -app.launchDate.timeIntervalSinceNow>20) continue;
            } else if([baseline[path] containsObject:app]) continue;
            if(old && !old->process.terminated) continue;
            FullScreenSession *task=[FullScreenSession new];
            task->entry=[d copy]; task->process=app; sessions[path]=task;
            [task start]; break;
        }
    }
    for(NSString *path in armed.allKeys) if(![enabled containsObject:path]){
        sessions[path].cancelled=YES;
        [sessions removeObjectForKey:path]; [armed removeObjectForKey:path]; [baseline removeObjectForKey:path];
    }
}
- (void)changeDelay:(NSStepper *)x { delay=x.integerValue; engine.due=0; [self save]; [self sync:NO]; }
- (void)enable:(NSButton *)x {
    NSMutableDictionary *d=[works[x.tag-1] mutableCopy];
    d[@"on"]=@(x.state==NSControlStateValueOn); works[x.tag-1]=d; [self save]; [self sync:NO];
}
- (void)remove:(NSButton *)x { NSInteger index=-x.tag-101; [works removeObjectAtIndex:index]; [self changed]; [self reveal:index]; }
- (BOOL)insert:(NSURL *)url asTarget:(BOOL)isTarget {
    NSURL *u=canonical(url);
    NSString *key=identity(u);
    if(!key || (isTarget && !key.length) || (!isTarget && ([target[@"id"] isEqual:key] || [target[@"path"] isEqual:u.path]))) return NO;
    for(NSUInteger i=0;i<works.count;i++) if((key.length && [works[i][@"id"] isEqual:key]) || [works[i][@"path"] isEqual:u.path]){
        [self reveal:i]; return NO;
    }
    NSDictionary *entry=@{@"id":key,@"path":u.path,@"on":@YES};
    if(isTarget){
        if([target[@"path"] isEqual:u.path]) return NO;
        generation++; engine=Engine{}; target=entry;
    } else [works addObject:entry];
    [self changed]; if(!isTarget) [self reveal:works.count-1]; return YES;
}
- (NSArray<NSURL *> *)selectedURLs:(BOOL)isTarget {
    NSOpenPanel *p=[NSOpenPanel openPanel];
    p.directoryURL=[NSURL fileURLWithPath:@"/Applications"];
    p.allowsMultipleSelection=!isTarget;
    p.allowedContentTypes=@[UTTypeApplicationBundle];
    p.message=isTarget?@"无工作应用运行时会自动请求退出此应用。":@"选择实际使用的主应用，可多选。";
    return [p runModal]==NSModalResponseOK?p.URLs:@[];
}
- (void)choose:(BOOL)isTarget {
    NSArray *selection=[self selectedURLs:isTarget];
    NSMutableArray *bad=[NSMutableArray new];
    for(NSURL *url in selection) if(![self insert:url asTarget:isTarget]) [bad addObject:url.lastPathComponent];
    if(bad.count) [self alert:[@"已跳过无效、重复或冲突的应用 · " stringByAppendingString:[bad componentsJoinedByString:@"、"]]];
}
- (void)pick:(id)x { [self choose:YES]; }
- (void)add:(id)x { [self choose:NO]; }
- (NSString *)diagnosticText {
    NSMutableString *out=[NSMutableString stringWithFormat:@"%@ · %@",mode.title,actual.title];
    [out appendFormat:@" · %@",productTitle()];
    NSArray *apps=space().runningApplications;
    for(NSDictionary *d in works){
        [out appendFormat:@"\n\n%@ · %@ · %@",[d[@"on"] boolValue]?@"启用":@"禁用",d[@"path"],d[@"id"]];
        BOOL found=NO;
        NSString *why=workState(d,apps,out,&found);
        [out appendFormat:@"\n%@ · %@",found?@"匹配":@"未匹配",why];
        if(!screenMode(d)) [out appendString:@"\n启动后全屏 · 关闭"];
        else {
            NSString *state=paused?@"已暂停":![d[@"on"] boolValue]?@"已禁用":
                (sessions[d[@"path"]].status ?: @"尚无本轮请求");
            FullScreenSession *task=sessions[d[@"path"]];
            [out appendFormat:@"\n启动后全屏 · %@ · %@",modeName(d),state];
            if(task) [out appendFormat:@" · PID %d · %@",task->process.processIdentifier,
                task->process.terminated?@"已结束":task->process.active?@"前台":@"后台"];
            if(found && !paused && [d[@"on"] boolValue]){
                BOOL eligible=NO;
                for(NSRunningApplication *a in apps) if(screenMatch(a,d)){
                    eligible=YES;
                    [out appendFormat:@" · PID %d 身份核对通过（%@）",a.processIdentifier,
                       a.bundleIdentifier.length?@"标识与路径":@"应用包与可执行文件"];
                    if(!task || ![task->process isEqual:a]){
                        BOOL existed=a.launchDate?[a.launchDate compare:armed[d[@"path"]]]!=NSOrderedDescending:
                            [baseline[d[@"path"]] containsObject:a];
                        [out appendString:existed?@" · 启用前已运行":@" · 当前未排入启动任务"];
                    }
                }
                if(!eligible) [out appendString:@" · 窗口身份核对失败，请检查应用包、标识与主程序路径"];
            }
            if(!targetOption()) [out appendString:@" · 系统缺少分应用接口"];
        }
    }
    return out;
}
- (void)diagnose:(id)sender {
    [self sync:NO];
    NSString *report=[self diagnosticText];
    NSAlert *a=[NSAlert new];
    a.messageText=@"工作应用匹配诊断";
    a.informativeText=@"仅本次检查。分享前请遮盖路径中的用户名。";
    NSScrollView *box=[[NSScrollView alloc] initWithFrame:NSMakeRect(0,0,430,215)];
    box.hasVerticalScroller=YES;
    NSTextView *view=[[NSTextView alloc] initWithFrame:NSMakeRect(0,0,405,215)];
    view.editable=NO; view.selectable=YES; view.string=report;
    view.verticallyResizable=YES; view.textContainer.widthTracksTextView=YES;
    box.documentView=view; a.accessoryView=box;
    [a addButtonWithTitle:@"关闭"]; [a addButtonWithTitle:@"复制诊断"];
    if([a runModal]==NSAlertSecondButtonReturn){
        [NSPasteboard.generalPasteboard clearContents];
        [NSPasteboard.generalPasteboard setString:report forType:NSPasteboardTypeString];
    }
}
- (void)system:(id)x { [SMAppService openSystemSettingsLoginItems]; }
- (void)applyLoginEnabled:(BOOL)on completion:(void (^)(void))done {
    if(busy) return;
    busy=YES; login.enabled=NO;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
        SMAppService *s=SMAppService.mainAppService;
        NSError *error=nil;
        BOOL success=on?[s registerAndReturnError:&error]:
            (s.status==SMAppServiceStatusNotRegistered || s.status==SMAppServiceStatusNotFound || [s unregisterAndReturnError:&error]);
        dispatch_async(dispatch_get_main_queue(), ^{
            self->busy=NO; self->login.enabled=YES; [self sync:NO];
            if(!success || (!on && s.status!=SMAppServiceStatusNotRegistered && s.status!=SMAppServiceStatusNotFound))
                [self alert:error.localizedDescription ?: @"无法确认登录项已移除，请检查系统登录项"];
            else if(done) done();
        });
    });
}
- (void)changeLogin:(id)x {
    SMAppServiceStatus s=SMAppService.mainAppService.status;
    [self applyLoginEnabled:s!=SMAppServiceStatusEnabled && s!=SMAppServiceStatusRequiresApproval completion:nil];
}
- (void)reset:(id)x {
    NSAlert *a=[NSAlert new]; a.messageText=@"清空应用、关闭登录启动、恢复目标联动和自动退出、3 秒延迟并取消暂停？";
    [a addButtonWithTitle:@"取消"]; [a addButtonWithTitle:@"恢复默认"];
    if([a runModal]!=NSAlertSecondButtonReturn) return;
    [self applyLoginEnabled:NO completion:^{
        self->generation++; self->target=nil; [self->works removeAllObjects];
        self->linked=self->autoExit=YES; self->waitForWork=NO;
        self->engine=Engine{}; self->paused=NO; self->delay=3; [self changed];
    }];
}
- (void)uninstall:(id)x {
    NSAlert *a=[NSAlert new]; a.messageText=@"注销登录项并退出工具？";
    a.informativeText=@"退出后，请将 App Launch Linker 拖到废纸篓。目标应用保持当前状态。";
    a.showsSuppressionButton=YES; a.suppressionButton.title=@"同时清除联动配置";
    [a addButtonWithTitle:@"取消"]; [a addButtonWithTitle:@"准备卸载"];
    if([a runModal]!=NSAlertSecondButtonReturn) return;
    paused=YES; [self sync:NO];
    [self applyLoginEnabled:NO completion:^{
        if(a.suppressionButton.state==NSControlStateValueOn)
            [NSUserDefaults.standardUserDefaults removeObjectForKey:@"config"];
        [self exitTool:nil];
    }];
}
@end
#ifndef TESTING
int main() {
    @autoreleasepool {
        NSApplication *app=NSApplication.sharedApplication;
        __attribute__((objc_precise_lifetime)) Linker *delegate=[Linker new];
        app.delegate=delegate; [app run];
    }
}
#endif
