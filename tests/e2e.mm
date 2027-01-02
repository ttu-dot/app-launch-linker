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
        alarm(170); NSLog(@"Starting AppKit harness");
        [NSApplication sharedApplication];
        [NSApp finishLaunching];
        NSLog(@"Harness ready");
        [NSUserDefaults.standardUserDefaults removeObjectForKey:@"config"];
        Linker *l=[Linker new];
        [l applicationDidFinishLaunching:[NSNotification notificationWithName:NSApplicationDidFinishLaunchingNotification object:NSApp]];
        NSLog(@"Linker ready");
        assert(l->window.visible && !l->paused && l->delay==3);
        [l->linkBox performClick:nil];
        assert(!l->linked && !l->target && ![l->actual.title containsString:@"请先选择"]);
        assert([l insert:url(@"WorkA") asTarget:NO]);
        NSMutableDictionary *solo=[l->works[0] mutableCopy]; solo[@"full"]=@YES;
        l->works[0]=solo; [l changed]; spin(.2); launch(@"WorkA");
        checkUntil(__LINE__,^BOOL{ return l->sessions.count==1; });
        assert(!findApp(@"Target") && l->engine.pending==Engine::none);
        [l->pauseButton performClick:nil]; assert(!l->sessions.count);
        [l->pauseButton performClick:nil]; quit(@"WorkA");
        [l->works removeAllObjects]; [l changed]; [l->linkBox performClick:nil];
        assert(![l insert:NSBundle.mainBundle.bundleURL asTarget:YES]);
        assert([l insert:url(@"Target") asTarget:YES]);
        assert(![l insert:url(@"Target") asTarget:NO]);
        assert([l insert:url(@"WorkA") asTarget:NO]);
        assert(![l insert:url(@"WorkA") asTarget:NO]);
        assert([l insert:url(@"WorkB 2027") asTarget:NO]);
        assert(l->rows.subviews.count==8);
        [(NSButton *)[l->rows viewWithTag:1] performClick:nil];
        assert(![l->works[0][@"on"] boolValue]);
        [(NSButton *)[l->rows viewWithTag:1] performClick:nil];
        assert([l->works[0][@"on"] boolValue]);
        NSLog(@"login status %ld",(long)SMAppService.mainAppService.status);
        assert(SMAppService.mainAppService.status!=SMAppServiceStatusEnabled);
        __block BOOL off=NO;
        [l applyLoginEnabled:NO completion:^{off=YES;}];
        checkUntil(__LINE__,^BOOL{ return off; });
        assert([l insert:url(@"图像 Studio") asTarget:NO]);
        NSDictionary *entry=l->works[2];
        BOOL ok=NO;
        NSURL *chosen=url(@"图像 Studio");
        NSURL *alias=url(@"Shortcut");
        assert([NSFileManager.defaultManager createSymbolicLinkAtURL:alias withDestinationURL:chosen error:nil]);
        assert(![l insert:alias asTarget:NO]);
        matchWork(entry,entry[@"id"],alias,nil,NO,&ok); assert(ok);
        [NSFileManager.defaultManager removeItemAtURL:alias error:nil];
        matchWork(entry,@"another.id",chosen,nil,NO,&ok); assert(!ok);
        matchWork(entry,nil,chosen,nil,NO,&ok); assert(ok);
        matchWork(entry,entry[@"id"],url(@"WorkA"),nil,YES,&ok); assert(!ok);
        matchWork(entry,entry[@"id"],nil,nil,YES,&ok); assert(!ok);
        matchWork(entry,entry[@"id"],nil,nil,NO,&ok); assert(ok);
        matchWork(entry,nil,nil,mainExecutable(chosen),NO,&ok); assert(ok);
        matchWork(entry,nil,nil,mainExecutable(url(@"WorkA")),NO,&ok); assert(!ok);
        NSDictionary *missing=@{@"id":@"",@"path":chosen.path};
        matchWork(missing,nil,chosen,nil,NO,&ok); assert(ok);
        matchWork(missing,nil,url(@"WorkA"),nil,NO,&ok); assert(!ok);
        for(NSString *name in @[@"WorkA",@"WorkB 2027",@"图像 Studio"]){
            assert(!findApp(@"Target"));
            assert(l->sessions.count==0 && l->armed.count==0);
            launch(name);
            checkUntil(__LINE__,^BOOL{ return findApp(@"Target").finishedLaunching && [l->summary.stringValue containsString:name]; });
            assert([[l diagnosticText] containsString:@"PID "]);
            NSRunningApplication *work=findApp(name);
            pid_t pid=work.processIdentifier;
            assert(pid>0 && pid!=findApp(@"Target").processIdentifier);
            quit(name);
            checkUntil(__LINE__,^BOOL{ return !findApp(@"Target") && l->engine.pending==Engine::none; });
            NSLog(@"Independent launch passed %@",name);
        }
        [(NSButton *)[l->rows viewWithTag:-103] performClick:nil];
        assert(l->works.count==2);
        [l->linkBox performClick:nil]; launch(@"WorkA"); spin(.6);
        assert(!findApp(@"Target") && !l->engine.pending);
        [l->linkBox performClick:nil];
        checkUntil(__LINE__,^BOOL{ return findApp(@"Target").finishedLaunching; });
        quit(@"WorkA"); [l sync:NO]; assert(l->engine.due);
        [l->exitBox performClick:nil]; assert(!l->timer && !l->engine.due);
        spin(3.3); assert(findApp(@"Target")); quit(@"Target");
        launch(@"WorkA"); launch(@"WorkB 2027");
        checkUntil(__LINE__,^BOOL{ return findApp(@"Target").finishedLaunching; });
        quit(@"WorkA"); quit(@"WorkB 2027"); spin(3.3);
        assert(findApp(@"Target") && !l->engine.due);
        [l->exitBox performClick:nil]; assert(!l->engine.due);
        quit(@"Target"); spin(.5);
        NSLog(@"Fullscreen only, launch only, cancellation and idle re-enable passed");
        pid_t front=space().frontmostApplication.processIdentifier;
        launch(@"WorkA"); launch(@"WorkB 2027");
        checkUntil(__LINE__,^BOOL{ return findApp(@"Target").finishedLaunching && [l->summary.stringValue containsString:@"WorkB 2027"] && [l->summary.stringValue containsString:@"WorkA"]; });
        pid_t pid=findApp(@"Target").processIdentifier;
        assert(space().frontmostApplication.processIdentifier==front);
        [l->window close]; quit(@"WorkA"); spin(3.3);
        assert(pid==findApp(@"Target").processIdentifier);
        quit(@"WorkB 2027"); spin(1); launch(@"WorkA"); spin(2.5);
        assert(pid==findApp(@"Target").processIdentifier);
        [l show:nil];
        quit(@"WorkA"); [l->pauseButton performClick:nil]; spin(3.3);
        assert(pid==findApp(@"Target").processIdentifier);
        [l->pauseButton performClick:nil];
        checkUntil(__LINE__,^BOOL{ return !findApp(@"Target"); });
        launch(@"WorkB 2027");
        checkUntil(__LINE__,^BOOL{ return findApp(@"Target").finishedLaunching; });
        spin(.5); quit(@"Target"); spin(1);
        assert(!findApp(@"Target") && l->engine.issue==Engine::disappeared);
        [l retry:nil];
        checkUntil(__LINE__,^BOOL{ return findApp(@"Target").finishedLaunching; });
        [(NSButton *)[l->rows viewWithTag:-102] performClick:nil];
        assert(l->rows.subviews.count==4);
        checkUntil(__LINE__,^BOOL{ return !findApp(@"Target"); });
        assert(findApp(@"WorkB 2027")); quit(@"WorkB 2027");
        [l shutdown]; assert(!l->observing && !l->timer.valid);
        [NSUserDefaults.standardUserDefaults removeObjectForKey:@"config"];
        NSLog(@"fixture integration passed");
    }
}
