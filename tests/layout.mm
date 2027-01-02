#include <unistd.h>
#define TESTING
#import "../Linker.mm"
#include <cassert>
static void render(Linker *l) {
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.12]];
    [l->window.contentView layoutSubtreeIfNeeded];
    [l->window display];
}
static BOOL reachable(NSView *v){
    NSView *root=v.window.contentView;
    NSRect frame=[v convertRect:v.bounds toView:root];
    NSPoint mid=NSMakePoint(NSMidX(frame),NSMidY(frame));
    NSView *hit=[root hitTest:mid];
    return v && v.window.visible && !v.hiddenOrHasHiddenAncestor &&
        NSContainsRect(v.visibleRect,NSInsetRect(v.bounds,1,1)) &&
        NSContainsRect(root.bounds,frame) && (hit==v || [hit isDescendantOf:v]);
}

static NSURL *fixture(int i){
    return [[NSBundle.mainBundle.bundleURL URLByDeletingLastPathComponent] URLByAppendingPathComponent:[NSString stringWithFormat:@"Work%d.app",i]];
}
static NSDictionary *entry(int i){
    return @{@"id":identity(fixture(i)),@"path":canonical(fixture(i)).path,@"on":@YES,@"full":@YES};
}
int main(int argc,char **argv){
 @autoreleasepool{
    alarm(45); NSLog(@"Layout start"); @try {
    [NSApplication sharedApplication]; [NSApp finishLaunching];
    NSUserDefaults *prefs=NSUserDefaults.standardUserDefaults;
    if(argc==1) [prefs setObject:@{@"works":@[entry(1)],@"target":entry(11),@"delay":@4,@"paused":@YES} forKey:@"config"];
    Linker *l=[Linker new]; NSLog(@"Init"); [l applicationDidFinishLaunching:[NSNotification notificationWithName:NSApplicationDidFinishLaunchingNotification object:NSApp]]; NSLog(@"Show"); [l show:nil]; render(l);
    assert(l->paused && [l->works[0][@"full"] boolValue] && [l->targets[0][@"delay"] intValue]==4);
    if(argc==1){
        assert([l->targets[0][@"sources"] count]==1);
        for(int i=2;i<=9;i++){
            NSLog(@"Adding %d",i); assert([l insert:fixture(i) asTarget:NO]);
            assert([l insert:fixture(i+10) asTarget:YES]);
        }
        [l->linkedRows scrollPoint:NSZeroPoint]; render(l);
        NSLog(@"Open popup"); [(NSButton *)[l->linkedRows viewWithTag:50001] performClick:nil]; render(l);
        NSLog(@"Popup shown"); assert(l->pop.shown);
        for(NSButton *b in l->pop.contentViewController.view.subviews)
            if(b.tag==-1 && [b isKindOfClass:NSButton.class]) [b performClick:nil];
        NSLog(@"Closing popup"); [l->pop close];
        assert([l->targets[0][@"sources"] count]==9);
        assert([l insert:fixture(10) asTarget:NO] && [l insert:fixture(20) asTarget:YES]);
        [(NSButton *)[l->linkedRows viewWithTag:20010] performClick:nil];
        [prefs synchronize];
    } else {
        assert(l->works.count==10 && l->targets.count==10 && [l->targets[0][@"sources"] count]==9);
        assert(![l->targets[9][@"start"] boolValue]);
        [l->window setContentSize:l->window.contentMinSize]; render(l);
        for(NSView *list in @[l->rows,l->linkedRows]){
            for(int i=1;i<=10;i++){
                NSView *b=[list viewWithTag:10000+i];
                [list scrollRectToVisible:NSMakeRect(0,(i-1)*42,798,42)]; render(l);
                assert(reachable(b) && reachable([list viewWithTag:60000+i]));
                assert([l->window makeFirstResponder:b]);
            }
        }
        [l->rows scrollPoint:NSZeroPoint]; render(l);
        [(NSButton *)[l->rows viewWithTag:60003] performClick:nil];
        assert(l->works.count==9 && [l->targets[0][@"sources"] count]==8);
        [l->guideButton performClick:nil]; render(l);
        assert(l->guide.visible && [l->guideText.string containsString:@"全选"]);
        [l->closeGuideButton performClick:nil];
        [l clearSettings];
        for(int j=0;j<50 && l->busy;j++) render(l);
        assert(!l->busy && !l->targets.count && !l->works.count && ![prefs dictionaryForKey:@"config"]);
        [l shutdown];
        [prefs setObject:@{@"works":@[entry(1)],@"target":entry(11),@"linked":@NO,@"autoExit":@NO} forKey:@"config"];
        l=[Linker new]; [l applicationDidFinishLaunching:[NSNotification notificationWithName:NSApplicationDidFinishLaunchingNotification object:NSApp]];
        assert(![l->targets[0][@"on"] boolValue] && ![l->targets[0][@"exit"] boolValue]);
        assert(l->armed[entry(1)[@"path"]] && !l->timer);
        [prefs removeObjectForKey:@"config"];
    }
    [l shutdown]; NSLog(@"Migration, snapshot, multi-list layout and persistence OK");
 } @catch(NSException *e){ NSLog(@"%@ %@",e,e.callStackSymbols); abort(); }
 }
}
