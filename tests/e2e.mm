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

        assert(![l insert:NSBundle.mainBundle.bundleURL asTarget:YES]);
        assert([l insert:url(@"WorkA") asTarget:NO]);
        NSMutableDictionary *a=[l->works[0] mutableCopy]; a[@"full"]=@YES;
        l->works[0]=a; [l changed]; spin(.3);
        launch(@"WorkA"); checkUntil(__LINE__,^BOOL{return l->sessions.count==1;});
        [l flip:nil]; assert(!l->sessions.count); [l flip:nil]; quit(@"WorkA");
        a[@"full"]=@NO;
        assert([l insert:url(@"WorkB 2027") asTarget:NO]);
        assert([l insert:url(@"Target") asTarget:YES] && [l insert:url(@"Other") asTarget:YES]);
        assert(![l insert:url(@"WorkA") asTarget:YES] && ![l insert:url(@"Other") asTarget:NO]);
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

        NSMutableDictionary *one=l->targets[0], *two=l->targets[1];
        launch(@"WorkA"); spin(.5); assert(!findApp(@"Target"));
        [l flip:nil]; assert(l->paused);
        one[@"on"]=@NO;
        one[@"sources"]=@[a[@"path"]]; [l changed]; [l flip:nil];
        spin(.5); assert(!findApp(@"Target"));
        quit(@"WorkA"); one[@"on"]=@YES;
        NSArray *paths=[l->works valueForKey:@"path"];
        one[@"sources"]=@[paths[0],paths[1]]; two[@"sources"]=@[paths[1],paths[2]];
        one[@"delay"]=@1; two[@"delay"]=@2; [l changed];
        launch(@"WorkA"); checkUntil(__LINE__,^BOOL{return findApp(@"Target").finishedLaunching;});
        assert(!findApp(@"Other"));
        pid_t pid=findApp(@"Target").processIdentifier;
        launch(@"WorkB 2027"); checkUntil(__LINE__,^BOOL{return findApp(@"Other").finishedLaunching;});
        quit(@"WorkA"); spin(1.3); assert(findApp(@"Target").processIdentifier==pid);
        launch(@"图像 Studio"); spin(.4); quit(@"WorkB 2027");
        checkUntil(__LINE__,^BOOL{return !findApp(@"Target");}); assert(findApp(@"Other"));
        quit(@"图像 Studio"); spin(.3);
        assert(l->states[two[@"path"]]->engine.due);
        [(NSButton *)[l->linkedRows viewWithTag:30002] performClick:nil];
        spin(2.3); assert(findApp(@"Other")); quit(@"Other");
        launch(@"图像 Studio"); checkUntil(__LINE__,^BOOL{return findApp(@"Other").finishedLaunching;});
        quit(@"图像 Studio"); spin(2.3); assert(findApp(@"Other")); quit(@"Other");
        [(NSButton *)[l->linkedRows viewWithTag:20002] performClick:nil];
        launch(@"图像 Studio"); spin(.7); assert(!findApp(@"Other"));
        [(NSButton *)[l->linkedRows viewWithTag:30002] performClick:nil];
        spin(.4); assert(!findApp(@"Other")); launch(@"Other");
        checkUntil(__LINE__,^BOOL{return findApp(@"Other").finishedLaunching;});
        quit(@"图像 Studio"); checkUntil(__LINE__,^BOOL{return !findApp(@"Other");});
        launch(@"WorkA"); checkUntil(__LINE__,^BOOL{return findApp(@"Target").finishedLaunching;});
        quit(@"Target");
        checkUntil(__LINE__,^BOOL{ return l->states[one[@"path"]]->engine.issue==Engine::disappeared; });
        assert(!findApp(@"Target"));
        [l retry:nil]; checkUntil(__LINE__,^BOOL{return findApp(@"Target").finishedLaunching;});
        [(NSButton *)[l->rows viewWithTag:10001] performClick:nil];
        spin(1.3); assert(findApp(@"Target"));
        [(NSButton *)[l->rows viewWithTag:10001] performClick:nil];
        [(NSButton *)[l->rows viewWithTag:60001] performClick:nil];
        spin(1.3); assert(findApp(@"Target")); quit(@"WorkA");
        launch(@"WorkB 2027"); spin(.6); quit(@"WorkB 2027");
        [l clearSettings]; checkUntil(__LINE__,^BOOL{return !l->busy;});
        spin(1.4); assert(findApp(@"Target") && !l->timer && !l->states.count);
        quit(@"Target"); [l shutdown];
        NSLog(@"Independent groups, shared triggers, cancellation, exit-only and reset passed");
    }
}
