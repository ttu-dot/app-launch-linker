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
static constexpr NSInteger rowHeight=42;
@interface WorkList : NSView
@end
@implementation WorkList
- (BOOL)isFlipped { return YES; }
@end


@interface TargetState : NSObject {
@public
    Engine engine;
    BOOL witnessed;
    NSUInteger generation;
    NSString *reason,*status;
    NSRunningApplication *launching,*opened;
}
@end
@implementation TargetState
@end
@interface RowCheck : NSButton
@end
@implementation RowCheck
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)becomeFirstResponder {
    [self scrollRectToVisible:self.bounds]; return [super becomeFirstResponder];
}
- (void)keyDown:(NSEvent *)event {
    unichar c=event.keyCode;
    if(c==125 || c==126){
        NSView *next=[self.superview viewWithTag:self.tag+(c==125?1:-1)];
        if([next isKindOfClass:RowCheck.class]) [self.window makeFirstResponder:next];
    } else [super keyDown:event];
}
@end
static NSString *productTitle() {
    NSString *version=[NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    return [@"App Launch Linker v" stringByAppendingString:version ?: @"—"];
}
@interface Linker : NSObject <NSApplicationDelegate, NSMenuDelegate> {
@public

    NSMutableArray<NSMutableDictionary *> *targets;
    NSMutableDictionary<NSString *,TargetState *> *states;
    NSView *linkedRows;
    NSMutableDictionary<NSString *,NSImage *> *icons;
    NSMutableSet<NSString *> *loadingIcons;
    NSPopover *pop;
    NSMutableDictionary *editing;
    BOOL resetting;
    NSMutableDictionary<NSString *,FullScreenSession *> *sessions;
    NSMutableDictionary<NSString *,NSDate *> *armed;
    NSMutableDictionary<NSString *,NSArray *> *baseline;
    NSMutableArray<NSDictionary *> *works;
    BOOL paused, observing, busy;
    NSTimer *timer;
    NSStatusItem *item;
    NSWindow *window,*guide;
    NSTextView *guideText;
    NSButton *guideButton,*closeGuideButton;
    NSMenuItem *versionItem,*guideItem;
    NSView *rows;
    NSTextField *summary,*detail,*seconds,*destination,*approval;
    NSButton *pauseButton,*login,*addButton;
    NSStepper *step;
    NSMenuItem *mode,*active,*actual,*toggle;
}
@end

@implementation Linker
- (void)alert:(NSString *)s {
    NSAlert *a=[NSAlert new]; a.messageText=s;
    [NSApp activateIgnoringOtherApps:YES]; [a runModal];
}
- (void)save {

    if(resetting) return;
    [NSUserDefaults.standardUserDefaults setObject:@{@"works":works,@"targets":targets,@"paused":@(paused)} forKey:@"config"];
}
- (void)applicationDidFinishLaunching:(NSNotification *)note {
    NSDictionary *d=[NSUserDefaults.standardUserDefaults dictionaryForKey:@"config"];
    works=[d[@"works"] mutableCopy] ?: [NSMutableArray new];

    paused=[d[@"paused"] boolValue];
    targets=[NSMutableArray new]; states=[NSMutableDictionary new];
    for(NSDictionary *row in d[@"targets"]) [targets addObject:[row mutableCopy]];
    if(!d[@"targets"] && d[@"target"]){
        NSMutableDictionary *row=[d[@"target"] mutableCopy];
        row[@"on"]=d[@"linked"] ?: @YES;
        row[@"start"]=@YES; row[@"exit"]=d[@"autoExit"] ?: @YES;
        row[@"delay"]=d[@"delay"] ?: @3;
        row[@"sources"]=[works valueForKey:@"path"];
        [targets addObject:row];
    }
    BOOL migrated=NO;
    for(NSUInteger i=0;i<works.count;i++){
        if(!works[i][@"screenKey"]) continue;
        NSMutableDictionary *row=[works[i] mutableCopy];
        [row removeObjectForKey:@"screenKey"];
        row[@"full"]=@NO;
        works[i]=row;
        migrated=YES;
    }
    if(migrated || (d && !d[@"targets"])) [self save];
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
    observing=NO;
    for(FullScreenSession *task in sessions.allValues) task.cancelled=YES;
    [sessions removeAllObjects]; [armed removeAllObjects]; [baseline removeAllObjects];
    [self discardStates];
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

- (void)forget:(NSString *)path {
    TargetState *r=states[path];
    if(!r) return;
    r->generation++;
    [r->launching removeObserver:self forKeyPath:@"finishedLaunching"];
    [states removeObjectForKey:path];
}
- (void)discardStates {
    for(NSString *key in states.allKeys) [self forget:key];
    [timer invalidate]; timer=nil;
}
- (void)edited:(NSDictionary *)row {
    TargetState *r=states[row[@"path"]];
    if(!r) return;
    r->witnessed=NO; r->engine.due=0; r->generation++;
}
- (void)sync:(BOOL)retry {
    if(resetting) return;
    if(!observing) return;
    [timer invalidate]; timer=nil;
    NSArray *apps=space().runningApplications;
    [self syncScreens:apps];
    NSMutableArray *names=[NSMutableArray new];
    NSMutableSet *running=[NSMutableSet new];
    for(NSUInteger i=0;i<works.count;i++){
        NSDictionary *d=works[i];
        BOOL found=NO;
        NSString *why=workState(d,apps,nil,&found);
        BOOL enabled=[d[@"on"] boolValue];
        if(found && enabled) [names addObject:nameOf(d)];
        if(enabled && found) [running addObject:d[@"path"]];
        NSTextField *label=(NSTextField *)[rows viewWithTag:1000+i];
        label.stringValue=!enabled?@"已禁用":!found?why:
            [why isEqual:@"标识和路径"]?@"运行中":[why isEqual:@"唯一标识"]?@"运行·标识":@"运行·路径";
        label.toolTip=why;
    }

    double earliest=0;
    NSMutableArray *reports=[NSMutableArray new];
    BOOL warning=NO;
    for(NSUInteger i=0;i<targets.count;i++){
        NSDictionary *target=targets[i];
        NSString *key=target[@"path"];
        TargetState *r=states[key];
        if(!r) states[key]=r=[TargetState new];
        Engine &engine=r->engine;
        NSRunningApplication *__strong &launching=r->launching;
        NSString *__strong &reason=r->reason;
        BOOL demand=NO,eligible=NO;
        for(NSDictionary *w in works) if([w[@"on"] boolValue] && [target[@"sources"] containsObject:w[@"path"]]){
            eligible=YES;
            if([running containsObject:w[@"path"]]) demand=YES;
        }
        BOOL start=[target[@"start"] boolValue],stop=[target[@"exit"] boolValue];
        BOOL enabled=[target[@"on"] boolValue] && eligible && (start || stop);
        NSRunningApplication *app=nil;
        BOOL conflict=NO;
        for(NSRunningApplication *a in apps) if(!a.terminated && [a.bundleIdentifier isEqual:target[@"id"]]){
            if(!matches(a,target) || app) conflict=YES;
            else app=a;
        }
        // Launch Services completion can precede the workspace snapshot.
        // Keep the exact returned process until the snapshot catches up.
        if(r->opened && (r->opened.terminated || app || engine.pending==Engine::stop)){
            if(!app && r->opened.terminated && engine.pending==Engine::start){
                engine.fail(); engine.issue=Engine::disappeared;
            }
            r->opened=nil;
        }
        if(!app && !conflict && r->opened && matches(r->opened,target)) app=r->opened;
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

        BOOL suspend=paused || !enabled || blocked!=nil;
        if(suspend) r->witnessed=NO;
        else if(demand) r->witnessed=YES;
        if(!app && !demand && engine.pending!=Engine::start) r->witnessed=NO;
        Engine::Action action=engine.update(now,demand,app.processIdentifier,suspend,retry,
            (int)MAX(1,MIN(5,[target[@"delay"] integerValue])),app.finishedLaunching,start,stop && r->witnessed);
        if(engine.issue==Engine::ok) reason=nil;
        if(action==Engine::start){
            NSUInteger token=++r->generation;
            NSWorkspaceOpenConfiguration *c=[NSWorkspaceOpenConfiguration configuration];
            c.activates=NO; c.createsNewApplicationInstance=NO;
            [space() openApplicationAtURL:[NSURL fileURLWithPath:target[@"path"]] configuration:c
              completionHandler:^(NSRunningApplication *result,NSError *error){
                dispatch_async(dispatch_get_main_queue(), ^{
                    if(self->states[key]!=r || token!=r->generation || !self->observing) return;
                    if(r->engine.pending==Engine::start && (error || !result)){
                        r->engine.fail(); r->reason=error.localizedDescription ?: @"启动失败";
                    }
                    if(result && r->engine.pending==Engine::start) r->opened=result;
                    [self sync:NO];
                });
            }];
        } else if(action==Engine::stop && !app.terminated && ![app terminate]){
            engine.fail(); reason=@"目标拒绝退出";
        }
        double deadline=engine.due ?: engine.timeout;

        if(deadline && (!earliest || earliest>deadline)) earliest=deadline;
    NSString *issue=reason ?: (engine.issue==Engine::disappeared?@"目标已退出，本轮不再重启":
        engine.issue==Engine::launchFailed?@"启动超时或失败":engine.issue==Engine::quitFailed?@"退出超时或被拒绝":nil);
    NSString *status=blocked ?: issue ?: (engine.pending==Engine::start?@"正在启动":
        engine.pending==Engine::stop?@"已请求退出":engine.due?@"等待退出":app?@"运行中":@"未运行");

        if(engine.pending==Engine::stop || engine.issue==Engine::quitFailed) r->witnessed=NO;
        if(!enabled) status=app?@"运行中":@"未运行";
        if(enabled && (blocked || issue)) warning=YES;
        r->status=status;
        NSTextField *field=(NSTextField *)[linkedRows viewWithTag:1000+i];
        field.stringValue=status; field.toolTip=status;
        [reports addObject:[NSString stringWithFormat:@"%@ · %@%@",nameOf(target),status,
            ![target[@"on"] boolValue]?@" · 已禁用":!eligible?@" · 无启用触发项":!start&&!stop?@" · 无操作":@""]];
    }
    if(earliest){
        double deadline=earliest;
        timer=[NSTimer timerWithTimeInterval:MAX(0.01,deadline-NSProcessInfo.processInfo.systemUptime)
            repeats:NO block:^(NSTimer *t){ [self sync:NO]; }];
        [NSRunLoop.mainRunLoop addTimer:timer forMode:NSRunLoopCommonModes];
    }

    mode.title=paused?@"全部自动化已暂停":@"自动化已开启";
    item.button.title=paused?@" Ⅱ":warning?@" !":@"";
    toggle.title=paused?@"恢复全部自动化":@"暂停全部自动化";
    pauseButton.title=toggle.title;
    active.title=[@"触发中 · " stringByAppendingString:names.count?[names componentsJoinedByString:@"、"]:@"无"];

    actual.title=reports.count?[reports componentsJoinedByString:@"、"]:@"未设置联动应用";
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

        section(@"触发应用",@"添加实际使用的应用。勾选启动后全屏即可独立使用，无需选择目标。关闭窗口不等于退出应用。");
        section(@"联动应用",@"添加应用，点已选数量指定触发项。全选只包含当前列表。任一启用的关联应用运行时可自动启动目标，最后一个退出后可延迟 1 至 5 秒请求正常退出。只选自动退出也会管理该次使用中手动打开的目标。");
        section(@"暂停和移除",@"暂停全部自动化会取消待处理的全屏和退出倒计时。移除规则不会关闭应用。已发出的请求无法撤回。恢复默认将清空配置并注销本工具的登录项。");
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
    window=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,860,640)
        styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable|NSWindowStyleMaskResizable
        backing:NSBackingStoreBuffered defer:NO];
    window.title=productTitle(); window.releasedWhenClosed=NO;
    window.contentMinSize=NSMakeSize(860,528);
    window.contentMaxSize=NSMakeSize(860,1100);
    [window center];
    NSView *v=window.contentView;

    NSView *host=[[NSView alloc] initWithFrame:NSMakeRect(0,106,860,534)];
    host.autoresizingMask=NSViewHeightSizable; [v addSubview:host];
    for(int i=0;i<2;i++){
        NSView *pane=[[NSView alloc] initWithFrame:NSMakeRect(0,i?0:267,860,267)];
        pane.autoresizingMask=NSViewHeightSizable|(i?NSViewMaxYMargin:NSViewMinYMargin);
        [host addSubview:pane];
        NSTextField *title=[self label:pane x:20 y:232 width:180];
        title.font=[NSFont boldSystemFontOfSize:17]; title.stringValue=i?@"联动应用":@"触发应用";
        NSButton *plus=[self button:i?@"＋ 添加联动应用…":@"＋ 添加触发应用…" action:i?@selector(pick:):@selector(add:) view:pane x:678 y:228 width:164];
        if(!i) addButton=plus;
        NSArray *heads=i?@[@"应用",@"状态",@"启用",@"自动启动",@"自动退出",@"延迟",@"由哪些应用触发",@"移除"]:@[@"应用",@"状态",@"启用",@"启动后全屏",@"移除"];
        NSArray *cols=i?@[@34,@252,@340,@394,@474,@558,@646,@774]:@[@34,@340,@500,@610,@774];
        for(NSUInteger j=0;j<heads.count;j++){
            NSTextField *h=[self label:pane x:[cols[j] intValue] y:201 width:j==6?122:95];
            h.textColor=NSColor.secondaryLabelColor; h.stringValue=heads[j];
        }
        for(NSView *child in pane.subviews) child.autoresizingMask=NSViewMinYMargin;
        NSScrollView *scroll=[[NSScrollView alloc] initWithFrame:NSMakeRect(20,6,820,193)];
        scroll.autoresizingMask=NSViewHeightSizable;
        scroll.scrollerStyle=NSScrollerStyleLegacy; scroll.hasVerticalScroller=YES;
        scroll.borderType=NSBezelBorder;
        WorkList *list=[[WorkList alloc] initWithFrame:NSMakeRect(0,0,798,1)];
        if(i) linkedRows=list; else rows=list;
        scroll.documentView=list; [pane addSubview:scroll];
    }
    login=[NSButton checkboxWithTitle:@"登录时启动" target:self action:@selector(changeLogin:)];
    login.allowsMixedState=YES; login.frame=NSMakeRect(22,65,128,24); [v addSubview:login];
    approval=[self label:v x:158 y:65 width:120];

    [self button:@"登录项设置…" action:@selector(system:) view:v x:275 y:60 width:130];
    [self button:@"手动重试" action:@selector(retry:) view:v x:526 y:60 width:124];
    pauseButton=[self button:@"" action:@selector(flip:) view:v x:656 y:60 width:186];
    [self button:@"恢复默认…" action:@selector(reset:) view:v x:18 y:18 width:126];
    [self button:@"匹配诊断…" action:@selector(diagnose:) view:v x:153 y:18 width:126];
    guideButton=[self button:@"帮助 / Help" action:@selector(openGuide:) view:v x:290 y:18 width:139];
    [self button:@"准备卸载…" action:@selector(uninstall:) view:v x:706 y:18 width:136];
    [self rebuild];
}

// IconServices may block even on a local bundle. Never wait on the UI thread.
- (void)loadIcon:(NSString *)path into:(NSImageView *)icon {
    if(!icons){ icons=[NSMutableDictionary new]; loadingIcons=[NSMutableSet new]; }
    icon.image=icons[path] ?: [NSImage imageWithSystemSymbolName:@"app" accessibilityDescription:nil];
    if(icons[path] || [loadingIcons containsObject:path]) return;
    [loadingIcons addObject:path];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0), ^{
        NSImage *image=[space() iconForFile:path];
        dispatch_async(dispatch_get_main_queue(), ^{
            [self->loadingIcons removeObject:path];
            if(!image || self->resetting) return;
            for(NSView *list in @[self->rows,self->linkedRows]){
                for(NSView *child in list.subviews){
                    if([child isKindOfClass:NSImageView.class] && [child.toolTip isEqual:path]){
                        self->icons[path]=image; ((NSImageView *)child).image=image;
                    }
                }
            }
        });
    });
}
- (void)rebuild {
    for(int side=0;side<2;side++){
        NSView *v=side?linkedRows:rows;
        NSArray *list=side?(NSArray *)targets:(NSArray *)works;
        for(NSView *child in v.subviews.copy) [child removeFromSuperview];
        [v setFrameSize:NSMakeSize(798,MAX(42,(NSInteger)list.count*rowHeight))];
        if(!list.count) [self label:v x:16 y:11 width:758].stringValue=side?@"可选 · 添加联动应用后，点击已选数量来指定触发应用":@"添加触发应用，可单独启用启动后全屏";
        for(NSInteger i=0;i<(NSInteger)list.count;i++){
            NSDictionary *d=list[i]; int y=(int)i*rowHeight;
            NSImageView *icon=[[NSImageView alloc] initWithFrame:NSMakeRect(10,y+7,28,28)];
            icon.toolTip=d[@"path"]; [v addSubview:icon]; [self loadIcon:d[@"path"] into:icon];
            NSTextField *name=[self label:v x:45 y:y+10 width:side?177:258];
            name.stringValue=nameOf(d).stringByDeletingPathExtension; name.toolTip=d[@"path"];
            [self label:v x:side?232:320 y:y+10 width:side?82:148].tag=1000+i;
            for(int k=0;k<(side?3:2);k++){
                NSString *key=(@[@"on",side?@"start":@"full",@"exit"])[k];
                RowCheck *b=[[RowCheck alloc] initWithFrame:NSMakeRect(side?(k==0?326:k==1?394:474):(k?612:486),y+9,26,24)];
                [b setButtonType:NSButtonTypeSwitch]; b.title=@""; b.tag=10001+k*10000+i;
                b.target=self; b.action=@selector(option:); b.state=[d[key] boolValue];
                b.toolTip=[NSString stringWithFormat:@"%@ · %@",nameOf(d),(@[@"启用",side?@"自动启动":@"启动后全屏",@"自动退出"])[k]];
                [b setAccessibilityLabel:b.toolTip]; [v addSubview:b];
            }
            if(side){
                NSPopUpButton *delay=[[NSPopUpButton alloc] initWithFrame:NSMakeRect(523,y+5,78,30) pullsDown:NO];
                for(int n=1;n<=5;n++) [delay addItemWithTitle:[NSString stringWithFormat:@"%d 秒",n]];
                [delay selectItemAtIndex:[d[@"delay"] integerValue]-1]; delay.tag=40001+i;
                delay.target=self; delay.action=@selector(option:); [delay setAccessibilityLabel:[@"退出延迟 " stringByAppendingString:nameOf(d)]];
                [v addSubview:delay];
                NSButton *select=[self button:[NSString stringWithFormat:@"已选 %lu 项 ▾",(unsigned long)[d[@"sources"] count]] action:@selector(selectSources:) view:v x:612 y:y+5 width:127];
                select.tag=50001+i; [select setAccessibilityLabel:[@"由哪些应用触发 " stringByAppendingString:nameOf(d)]];
            }
            NSButton *remove=[self button:@"−" action:@selector(remove:) view:v x:744 y:y+5 width:48];
            remove.tag=60001+i; [remove setAccessibilityLabel:[@"移除 " stringByAppendingString:nameOf(d)]];
        }
    }
}
- (void)option:(NSControl *)x {
    if(resetting) return;
    BOOL isTarget=x.superview==linkedRows;
    NSInteger i=(x.tag-1)%10000,k=x.tag/10000;
    if(isTarget){
        NSMutableDictionary *d=targets[i];
        NSString *key=(@[@"",@"on",@"start",@"exit",@"delay"])[k];
        d[key]=k==4?@([(NSPopUpButton *)x indexOfSelectedItem]+1):@([(NSButton *)x state]==NSControlStateValueOn);
        [self edited:d];
    } else {
        NSMutableDictionary *d=[works[i] mutableCopy];
        BOOL on=[(NSButton *)x state]==NSControlStateValueOn;
        if(k==2){
            if(on && ![self confirmScreen:d]) { [(NSButton *)x setState:0]; return; }
            d[@"full"]=@(on);
        } else {
            d[@"on"]=@(on);
            for(NSDictionary *row in targets) if([row[@"sources"] containsObject:d[@"path"]]) [self edited:row];
        }
        works[i]=d;
    }
    [self save]; [self sync:NO];
}
- (void)selectSources:(NSButton *)sender {
    if(resetting) return;
    [pop close]; editing=targets[sender.tag-50001];
    pop=[NSPopover new]; pop.behavior=NSPopoverBehaviorTransient;
    NSViewController *vc=[NSViewController new];
    NSView *v=[[NSView alloc] initWithFrame:NSMakeRect(0,0,340,282)]; vc.view=v;
    [self label:v x:14 y:246 width:314].stringValue=[@"由哪些应用触发 · " stringByAppendingString:nameOf(editing)];
    NSScrollView *scroll=[[NSScrollView alloc] initWithFrame:NSMakeRect(12,52,316,188)];
    scroll.hasVerticalScroller=YES; [v addSubview:scroll];
    WorkList *list=[[WorkList alloc] initWithFrame:NSMakeRect(0,0,290,MAX(32,works.count*32))];
    scroll.documentView=list;
    if(!works.count) [self label:list x:6 y:6 width:272].stringValue=@"请先添加触发应用";
    for(NSUInteger i=0;i<works.count;i++){
        NSButton *b=[NSButton checkboxWithTitle:nameOf(works[i]) target:self action:@selector(source:)];
        b.frame=NSMakeRect(4,i*32,282,30); b.tag=i+1;
        b.state=[editing[@"sources"] containsObject:works[i][@"path"]]; [list addSubview:b];
    }
    [self button:@"全选" action:@selector(source:) view:v x:8 y:10 width:82].tag=-1;
    [self button:@"全不选" action:@selector(source:) view:v x:94 y:10 width:96].tag=-2;
    [self button:@"完成" action:@selector(done:) view:v x:236 y:10 width:94];
    pop.contentViewController=vc; [pop showRelativeToRect:sender.bounds ofView:sender preferredEdge:NSMinYEdge];
}
- (void)done:(id)sender { [pop close]; }
- (void)source:(NSButton *)x {
    if(resetting) return;
    NSUInteger i=[targets indexOfObjectIdenticalTo:editing];
    if(i==NSNotFound) return;
    NSMutableArray *paths=[editing[@"sources"] mutableCopy];
    if(x.tag<0){
        paths=x.tag==-1?[[works valueForKey:@"path"] mutableCopy]:[NSMutableArray new];
        for(NSUInteger j=0;j<works.count;j++) [(NSButton *)[pop.contentViewController.view viewWithTag:j+1] setState:x.tag==-1];
    } else {
        NSString *path=works[x.tag-1][@"path"];
        [paths removeObject:path]; if(x.state) [paths addObject:path];
    }
    editing[@"sources"]=paths; [self edited:editing];
    [(NSButton *)[linkedRows viewWithTag:50001+i] setTitle:[NSString stringWithFormat:@"已选 %lu 项 ▾",(unsigned long)paths.count]];
    [self save]; [self sync:NO];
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

- (void)remove:(NSButton *)x {
    if(resetting) return;
    [pop close];
    NSUInteger i=x.tag-60001;
    if(x.superview==linkedRows){
        [self forget:targets[i][@"path"]]; [targets removeObjectAtIndex:i];
    } else {
        NSString *path=works[i][@"path"];
        for(NSMutableDictionary *t in targets) if([t[@"sources"] containsObject:path]){
            NSMutableArray *a=[t[@"sources"] mutableCopy]; [a removeObject:path]; t[@"sources"]=a;
            [self edited:t];
        }
        [works removeObjectAtIndex:i];
    }
    [self changed];
}
- (BOOL)insert:(NSURL *)url asTarget:(BOOL)isTarget {
    NSURL *u=canonical(url);
    NSString *key=identity(u);

    if(!key || (isTarget && !key.length) || resetting) return NO;
    for(NSDictionary *d in [works arrayByAddingObjectsFromArray:targets])
        if((key.length && [d[@"id"] isEqual:key]) || [d[@"path"] isEqual:u.path]) return NO;
    NSMutableDictionary *entry=[@{@"id":key,@"path":u.path,@"on":@YES} mutableCopy];
    if(isTarget){
        [entry addEntriesFromDictionary:@{@"start":@YES,@"exit":@YES,@"delay":@3,@"sources":@[]}];
        [targets addObject:entry];
    } else [works addObject:entry];
    [self changed];
    NSView *list=isTarget?linkedRows:rows;
    [list scrollRectToVisible:NSMakeRect(0,list.frame.size.height-rowHeight,798,rowHeight)];
    return YES;
}
- (NSArray<NSURL *> *)selectedURLs:(BOOL)isTarget {
    NSOpenPanel *p=[NSOpenPanel openPanel];
    p.directoryURL=[NSURL fileURLWithPath:@"/Applications"];
    p.allowsMultipleSelection=YES;
    p.allowedContentTypes=@[UTTypeApplicationBundle];
    p.message=@"选择主应用，可多选。同一应用只能出现在一个列表中。";
    return [p runModal]==NSModalResponseOK?p.URLs:@[];
}
- (void)choose:(BOOL)isTarget {
    if(resetting) return;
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
    for(NSDictionary *t in targets) [out appendFormat:@"\n%@ · %@ · %lu 个触发项",t[@"path"],t[@"id"],(unsigned long)[t[@"sources"] count]];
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

            self->busy=NO; self->login.enabled=YES; self->window.ignoresMouseEvents=NO;
            if(!success || (!on && s.status!=SMAppServiceStatusNotRegistered && s.status!=SMAppServiceStatusNotFound)){
                if(self->resetting){ self->paused=YES; self->resetting=NO; [self save]; }
                [self alert:error.localizedDescription ?: @"无法确认登录项已移除，请检查系统登录项"];
            } else if(done) done();
            [self sync:NO];
        });
    });
}
- (void)changeLogin:(id)x {
    SMAppServiceStatus s=SMAppService.mainAppService.status;
    [self applyLoginEnabled:s!=SMAppServiceStatusEnabled && s!=SMAppServiceStatusRequiresApproval completion:nil];
}
- (void)reset:(id)x {

    if(busy || resetting) return;
    NSAlert *a=[NSAlert new]; a.messageText=@"恢复默认并删除所有规则？";
    a.informativeText=@"清空触发应用、联动应用和本工具的设置，注销本工具的登录项。不会关闭其他应用或更改系统权限。";
    [a addButtonWithTitle:@"取消"]; [a addButtonWithTitle:@"恢复默认"];
    if([a runModal]!=NSAlertSecondButtonReturn) return;
    [self clearSettings];
}
- (void)clearSettings {
    if(busy || resetting) return;
    resetting=YES; window.ignoresMouseEvents=YES; [pop close]; editing=nil; [self discardStates];
    for(FullScreenSession *task in sessions.allValues) task.cancelled=YES;
    [sessions removeAllObjects]; [armed removeAllObjects]; [baseline removeAllObjects];
    [self applyLoginEnabled:NO completion:^{
        [self->works removeAllObjects]; [self->targets removeAllObjects]; [self->icons removeAllObjects];
        self->paused=NO;
        [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSBundle.mainBundle.bundleIdentifier];
        self->resetting=NO; [self rebuild]; [self sync:NO];
    }];
}
- (void)uninstall:(id)x {
    if(resetting) return;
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
