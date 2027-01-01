#include <unistd.h>
#define TESTING
#import "../Linker.mm"
#include <cassert>

static NSURL *url(NSString *name) {
    return [[NSBundle.mainBundle.bundleURL URLByDeletingLastPathComponent]
        URLByAppendingPathComponent:[name stringByAppendingString:@".app"]];
}
static NSRunningApplication *findApp(NSString *name) {
    NSArray *list=[NSRunningApplication runningApplicationsWithBundleIdentifier:identity(url(name))];
    assert(list.count<=1);
    return list.firstObject;
}
static void spin(double seconds){
    NSDate *until=[NSDate dateWithTimeIntervalSinceNow:seconds];
    while(until.timeIntervalSinceNow>0)
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.03]];
}
static void checkUntil(int line,BOOL (^predicate)(void)){
    NSLog(@"Waiting at line %d",line);
    for(int i=0;i<300;i++){
        if(predicate()) return;
        spin(.05);
    }
    assert(predicate());
}
static void launch(NSString *name){
    NSLog(@"Launching %@",name);
    NSWorkspaceOpenConfiguration *c=[NSWorkspaceOpenConfiguration configuration]; c.activates=NO;
    [space() openApplicationAtURL:url(name) configuration:c completionHandler:^(NSRunningApplication *a,NSError *e){
        assert(a && !e);
    }];
}
static void quit(NSString *name){
    NSLog(@"Closing %@",name);
    assert([findApp(name) terminate]);
    checkUntil(__LINE__,^BOOL{ return !findApp(name); });
}
int main(){
    @autoreleasepool {
        alarm(95); NSLog(@"Starting AppKit harness");
        [NSApplication sharedApplication];
        [NSApp finishLaunching];
        NSLog(@"Harness ready");
        [NSUserDefaults.standardUserDefaults removeObjectForKey:@"config"];
        Linker *l=[Linker new];
        [l applicationDidFinishLaunching:[NSNotification notificationWithName:NSApplicationDidFinishLaunchingNotification object:NSApp]];
        NSLog(@"Linker ready");
        assert(l->window.visible && !l->paused && l->delay==3);
        assert(![l insert:NSBundle.mainBundle.bundleURL asTarget:YES]);
        assert([l insert:url(@"Target") asTarget:YES]);
        assert(![l insert:url(@"Target") asTarget:NO]);
        assert([l insert:url(@"WorkA") asTarget:NO]);
        assert(![l insert:url(@"WorkA") asTarget:NO]);
        assert([l insert:url(@"WorkB") asTarget:NO]);
        assert(l->rows.subviews.count==6);
        [(NSButton *)[l->rows viewWithTag:1] performClick:nil];
        assert(![l->works[0][@"on"] boolValue]);
        [(NSButton *)[l->rows viewWithTag:1] performClick:nil];
        assert([l->works[0][@"on"] boolValue]);
        NSLog(@"login status %ld",(long)SMAppService.mainAppService.status);
        assert(SMAppService.mainAppService.status!=SMAppServiceStatusEnabled);
        __block BOOL off=NO;
        [l applyLoginEnabled:NO completion:^{off=YES;}];
        checkUntil(__LINE__,^BOOL{ return off; });
        spin(.5);
        pid_t front=space().frontmostApplication.processIdentifier;
        launch(@"WorkA"); launch(@"WorkB");
        checkUntil(__LINE__,^BOOL{ return findApp(@"Target").finishedLaunching && [l->summary.stringValue containsString:@"WorkB"] && [l->summary.stringValue containsString:@"WorkA"]; });
        pid_t pid=findApp(@"Target").processIdentifier;
        assert(space().frontmostApplication.processIdentifier==front);
        [l->window close]; quit(@"WorkA"); spin(3.3);
        assert(pid==findApp(@"Target").processIdentifier);
        quit(@"WorkB"); spin(1); launch(@"WorkA"); spin(2.5);
        assert(pid==findApp(@"Target").processIdentifier);
        [l show:nil];
        quit(@"WorkA"); [l->pauseButton performClick:nil]; spin(3.3);
        assert(pid==findApp(@"Target").processIdentifier);
        [l->pauseButton performClick:nil];
        checkUntil(__LINE__,^BOOL{ return !findApp(@"Target"); });
        launch(@"WorkB");
        checkUntil(__LINE__,^BOOL{ return findApp(@"Target").finishedLaunching; });
        spin(.5); quit(@"Target"); spin(1);
        assert(!findApp(@"Target") && l->engine.issue==Engine::disappeared);
        [l retry:nil];
        checkUntil(__LINE__,^BOOL{ return findApp(@"Target").finishedLaunching; });
        [(NSButton *)[l->rows viewWithTag:-2] performClick:nil];
        assert(l->rows.subviews.count==3);
        checkUntil(__LINE__,^BOOL{ return !findApp(@"Target"); });
        assert(findApp(@"WorkB")); quit(@"WorkB");
        [l shutdown]; assert(!l->observing && !l->timer.valid);
        [NSUserDefaults.standardUserDefaults removeObjectForKey:@"config"];
        NSLog(@"fixture integration passed");
    }
}
