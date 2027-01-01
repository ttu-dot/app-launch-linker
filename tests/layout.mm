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
int main(int argc,char **argv){
    @autoreleasepool {
        [NSApplication sharedApplication]; [NSApp finishLaunching];
        NSUserDefaults *prefs=NSUserDefaults.standardUserDefaults;
        BOOL seed=argc==1;
        if(seed) [prefs removeObjectForKey:@"config"];
        Linker *l=[Linker new];
        [l applicationDidFinishLaunching:[NSNotification notificationWithName:NSApplicationDidFinishLaunchingNotification object:NSApp]];
        [l show:nil]; render(l);
        if(seed){
            for(int i=1;i<=10;i++){
                NSURL *u=[[NSBundle.mainBundle.bundleURL URLByDeletingLastPathComponent]
                    URLByAppendingPathComponent:[NSString stringWithFormat:@"Work%d.app",i]];
                assert([l insert:u asTarget:NO]); render(l);
                NSView *b=[l->rows viewWithTag:i];
                NSLog(@"Layout count=%d frame=%@ viewport=%@ checkbox=%d remove=%d",i,NSStringFromRect(b.frame),NSStringFromRect(l->rows.visibleRect),reachable(b),reachable([l->rows viewWithTag:-i]));
            }
            [prefs synchronize];
        }
        NSLog(@"Layout restored=%lu third=%d",(unsigned long)l->works.count,reachable([l->rows viewWithTag:3]));
        [l shutdown];
    }
}
