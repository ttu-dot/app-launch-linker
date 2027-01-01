#define TESTING
#include <initializer_list>
#import "../Linker.mm"
#include <cassert>
#include <unistd.h>

static void pump(double seconds){
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}
static void testPlan(){
    using S=ScreenStep;
    for(auto s:{S::denied,S::unavailable,S::changed,S::partial,S::full,S::failed}){
        ScreenPlan p;
        assert(!p.advance(s,false,false) && p.done && !p.sent);
        assert(!p.advance(S::ready,false,false));
    }
    ScreenPlan p;
    for(int i=0;i<20;i++) assert(!p.advance(S::wait,false,false));
    assert(p.advance(S::ready,false,false));
    assert(!p.advance(S::partial,false,false) && !p.done);
    assert(!p.advance(S::ready,false,false));
    assert(!p.advance(S::full,false,false) && p.done);
    assert(!p.advance(S::ready,false,false)); // user leaves full screen
    ScreenPlan timeout,cancel;
    assert(!timeout.advance(S::ready,true,false) && timeout.done);
    assert(!cancel.advance(S::ready,false,true) && cancel.done);
    NSArray *screens=@[[NSValue valueWithRect:NSMakeRect(0,0,1024,768)]];
    assert(!coversDisplay(NSMakeRect(0,0,512,768),screens));
    assert(!coversDisplay(NSMakeRect(0,26,1024,742),screens));
    assert(coversDisplay(NSMakeRect(0,0,1024,768),screens));
    NSLog(@"ScreenPlan mock tests passed");
}
@interface SyntheticLaunch : NSObject
@property(copy) NSString *bundleIdentifier;
@property(strong) NSURL *bundleURL,*executableURL;
@property(strong) NSDate *launchDate;
@property BOOL terminated,active;
@property pid_t processIdentifier;
@end
@implementation SyntheticLaunch
- (BOOL)isTerminated { return _terminated; }
- (BOOL)isActive { return _active; }
@end
@interface TestScreen : FullScreenSession {
@public
    int reads,writes;
    ScreenStep initial;
}
@end
@implementation TestScreen
- (BOOL)current { return !self.cancelled; }
- (ScreenStep)probe {
    ++reads;
    if(initial!=ScreenStep::wait) return initial;
    if(reads==1) return ScreenStep::wait;
    return writes?ScreenStep::full:ScreenStep::ready;
}
- (BOOL)writeOnce { ++writes; return YES; }
@end
static void testAsync(){
    SyntheticLaunch *front=[SyntheticLaunch new];
    front.launchDate=[NSDate date]; front.active=YES;
    TestScreen *late=[TestScreen new], *denied=[TestScreen new], *already=[TestScreen new], *away=[TestScreen new];
    denied->initial=ScreenStep::denied; already->initial=ScreenStep::full;
    for(TestScreen *task in @[late,denied,already,away]){
        task->process=(NSRunningApplication *)(id)front;
        [task start];
    }
    front.active=NO; // A foreground change must not redirect or cancel an exact PID.
    for(int n=0;n<80 && (![late.status containsString:@"已确认"] || ![away.status containsString:@"已确认"]);n++) pump(.05);
    assert(late->writes==1 && late->reads==3);
    assert(denied->writes==0 && denied->reads==1);
    assert(already->writes==0 && already->reads==1);
    assert(away->writes==1 && away->reads==3);
    [late tick]; pump(.1); assert(late->writes==1);
    NSLog(@"Screen asynchronous delay, already full, denial and switch mocks passed");
}

static void testLifecycle(){
    Linker *l=[Linker new];
    l->sessions=[NSMutableDictionary new]; l->armed=[NSMutableDictionary new];
    NSString *path=@"/Applications/Fixture.app";
    NSMutableDictionary *d=[@{@"id":@"org.example.Fixture",@"path":path,@"on":@YES} mutableCopy];
    l->works=[NSMutableArray arrayWithObject:d];
    SyntheticLaunch *a=[SyntheticLaunch new]; a.bundleURL=[NSURL fileURLWithPath:path];
    a.bundleIdentifier=d[@"id"]; a.launchDate=[NSDate dateWithTimeIntervalSinceNow:-1];
    NSArray *apps=@[a];
    [l syncScreens:apps]; assert(!l->sessions.count && !l->armed.count);
    d[@"full"]=@YES;
    assert(screenMode(d)==1);
    a.processIdentifier=801;
    SyntheticLaunch *reused=[SyntheticLaunch new];
    reused.bundleURL=a.bundleURL; reused.bundleIdentifier=a.bundleIdentifier;
    reused.processIdentifier=801; reused.launchDate=[NSDate date];
    assert(!sameBirth((NSRunningApplication *)(id)a,(NSRunningApplication *)(id)reused,d));
    assert(sameBirth((NSRunningApplication *)(id)a,(NSRunningApplication *)(id)a,d));
    [l syncScreens:apps]; assert(!l->sessions.count);
    a.launchDate=[NSDate dateWithTimeIntervalSinceNow:0.01];
    [l syncScreens:apps];
    FullScreenSession *first=l->sessions[path]; assert(first);
    [l syncScreens:apps]; assert(first==l->sessions[path]);
    l->paused=YES; [l syncScreens:apps]; assert(first.cancelled && !l->sessions.count);
    l->paused=NO; a.launchDate=[NSDate dateWithTimeIntervalSinceNow:-1];
    [l syncScreens:apps]; assert(!l->sessions.count);
    for(int i=0;i<3;i++){
        a.launchDate=[NSDate dateWithTimeIntervalSinceNow:0.02];
        [l syncScreens:apps]; FullScreenSession *next=l->sessions[path]; assert(next);
        if(i==0) d[@"on"]=@NO;
        if(i==1) d[@"full"]=@NO;
        if(i==2) [l->works removeAllObjects];
        [l syncScreens:apps]; assert(next.cancelled && !l->sessions.count);
        d[@"on"]=@YES; d[@"full"]=@YES;
        [l syncScreens:@[]];
    }
    NSLog(@"Screen lifecycle default, startup, cancellation and deduplication passed");
}
static void testWrapper(){
    NSURL *root=[NSBundle.mainBundle.bundleURL URLByDeletingLastPathComponent];
    NSURL *u=[root URLByAppendingPathComponent:@"Work10.app"];
    NSURL *exe=mainExecutable(u);
    NSDictionary *d=@{@"path":canonical(u).path,@"id":identity(u),@"on":@YES,@"full":@YES,@"screenKey":@"F11"};
    SyntheticLaunch *a=[SyntheticLaunch new];
    a.processIdentifier=611; a.bundleURL=u; a.executableURL=exe;
    NSRunningApplication *app=(NSRunningApplication *)(id)a;
    assert(!matches(app,d) && screenMatch(app,d));
    a.executableURL=[NSURL fileURLWithPath:[exe.path stringByAppendingString:@"-bin"]];
    assert(screenMatch(app,d));
    assert(!matches(app,d)); // normal target termination stays stricter
    a.bundleIdentifier=@"different.id"; assert(!screenMatch(app,d)); a.bundleIdentifier=nil;
    NSURL *saved=a.executableURL;
    a.executableURL=mainExecutable([root URLByAppendingPathComponent:@"Work1.app"]);
    assert(!screenMatch(app,d));
    a.executableURL=[exe.URLByDeletingLastPathComponent URLByAppendingPathComponent:@"Helper"];
    assert(!screenMatch(app,d));
    a.executableURL=saved;
    Linker *l=[Linker new];
    l->sessions=[NSMutableDictionary new]; l->armed=[NSMutableDictionary new];
    l->works=[NSMutableArray arrayWithObject:d];
    [l syncScreens:@[app]]; assert(!l->sessions.count);
    l->paused=YES; [l syncScreens:@[]];
    l->paused=NO; [l syncScreens:@[]];
    [l syncScreens:@[app]]; assert(l->sessions.count==1);
    FullScreenSession *task=l->sessions[d[@"path"]];
    assert(task->process==app && screenMode(task->entry)==2);
    a.terminated=YES; [l syncScreens:@[]]; assert(task.cancelled);
    NSLog(@"Missing runtime ID, exact package and wrapper, no launch date, exit and helper checks passed");
}

int main(){
    @autoreleasepool {
        alarm(40);
        [NSApplication sharedApplication]; [NSApp finishLaunching];
        testPlan(); testLifecycle(); testWrapper(); testAsync();
        if(![NSProcessInfo.processInfo isOperatingSystemAtLeastVersion:(NSOperatingSystemVersion){27,3,0}])
            assert(!targetOption());
        // Exercise only this fixture's own NSWindow. No external AX grant.
        NSWindow *w=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,480,320)
            styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskResizable|NSWindowStyleMaskClosable
            backing:NSBackingStoreBuffered defer:NO];
        w.title=@"ScreenFixture"; w.collectionBehavior=NSWindowCollectionBehaviorFullScreenPrimary;
        [w center]; [w makeKeyAndOrderFront:nil]; [NSApp activateIgnoringOtherApps:YES]; pump(.7);
        assert(w.visible && !(w.styleMask & NSWindowStyleMaskFullScreen));
        __block BOOL entered=NO;
        id token=[NSNotificationCenter.defaultCenter addObserverForName:NSWindowDidEnterFullScreenNotification object:w
            queue:nil usingBlock:^(NSNotification *n){entered=YES;}];
        [w toggleFullScreen:nil];
        for(int i=0;i<100 && !entered;i++) pump(.1);
        NSLog(@"ScreenFixture entered=%d frame=%@ screen=%@",entered,NSStringFromRect(w.frame),NSStringFromRect(w.screen.frame));
        assert(entered && (w.styleMask & NSWindowStyleMaskFullScreen));
        assert(coversDisplay(w.frame,@[[NSValue valueWithRect:w.screen.frame]]));
        [NSNotificationCenter.defaultCenter removeObserver:token];
        NSLog(@"ScreenFixture native self-window passed, no cross-process AX attempted");
    }
}
