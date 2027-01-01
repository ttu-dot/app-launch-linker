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
    return [[NSBundle.mainBundle.bundleURL URLByDeletingLastPathComponent]
        URLByAppendingPathComponent:[NSString stringWithFormat:@"Work%d.app",i]];
}
// Supply the file picker result only. Exercise the real button, validation,
// persistence, AppKit key dispatch, hit testing and production layout.
@interface LayoutHarness : Linker
@end
@implementation LayoutHarness
- (BOOL)confirmScreen:(NSDictionary *)entry { return YES; }
- (NSArray<NSURL *> *)selectedURLs:(BOOL)isTarget {
    assert(!isTarget); return @[fixture((int)works.count+1)];
}
@end
static void row(Linker *l,int n){
    render(l);
    NSView *b=[l->rows viewWithTag:n], *r=[l->rows viewWithTag:-100-n];
    NSLog(@"Layout count=%lu row=%d frame=%@ viewport=%@ checkbox=%d remove=%d",
        (unsigned long)l->works.count,n,NSStringFromRect(b.frame),NSStringFromRect(l->rows.visibleRect),reachable(b),reachable(r));
    assert(reachable(b) && reachable(r) && reachable(l->addButton));
    NSView *full=[l->rows viewWithTag:10000+n], *status=[l->rows viewWithTag:999+n];
    assert(reachable(full) && !NSIntersectsRect(b.frame,status.frame));
    assert(!NSIntersectsRect(status.frame,full.frame) && !NSIntersectsRect(full.frame,r.frame));
}
static void key(Linker *l,unichar code,unsigned short keyCode){
    NSString *s=[NSString stringWithCharacters:&code length:1];
    [l->window sendEvent:[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint
        modifierFlags:0 timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:l->window.windowNumber
        context:nil characters:s charactersIgnoringModifiers:s isARepeat:NO keyCode:keyCode]];
}
int main(int argc,char **argv){
    @autoreleasepool {
        [NSApplication sharedApplication]; [NSApp finishLaunching];
        NSUserDefaults *prefs=NSUserDefaults.standardUserDefaults;
        BOOL seed=argc==1;
        if(seed) [prefs removeObjectForKey:@"config"];
        Linker *l=[LayoutHarness new];
        [l applicationDidFinishLaunching:[NSNotification notificationWithName:NSApplicationDidFinishLaunchingNotification object:NSApp]];
        [l show:nil]; render(l);
        if(seed){
            for(int i=1;i<=10;i++){
                assert(reachable(l->addButton));
                [l->addButton performClick:nil];
                assert(l->works.count==i);
                row(l,i);
                if(i==4) {
                    [l->window close]; [l show:nil];
                    for(int j=1;j<=4;j++) row(l,j);
                }
            }
            assert(!l->works[2][@"full"]);
            [(NSButton *)[l->rows viewWithTag:10003] scrollRectToVisible:[[l->rows viewWithTag:10003] bounds]];
            [(NSButton *)[l->rows viewWithTag:10003] performClick:nil];
            assert([l->works[2][@"full"] boolValue] && !l->works[1][@"full"]);
            [prefs synchronize];
        } else {
            assert(l->works.count==10 && [l->works[2][@"full"] boolValue]);
            for(int i=1;i<=10;i++) assert([l->works[i-1][@"path"] isEqual:canonical(fixture(i)).path]);
            [l->window setContentSize:l->window.contentMinSize];
            row(l,3);
            NSScrollView *scroll=l->rows.enclosingScrollView;
            assert(scroll.hasVerticalScroller && scroll.contentSize.height<l->rows.frame.size.height);
            [l->rows scrollPoint:NSZeroPoint];
            assert([l->window makeFirstResponder:[l->rows viewWithTag:1]]);
            for(int i=2;i<=10;i++){
                key(l,NSDownArrowFunctionKey,125);
                row(l,i);
                assert(l->window.firstResponder==[l->rows viewWithTag:i]);
            }
            assert(l->rows.visibleRect.origin.y>0);
            assert(![l insert:fixture(3) asTarget:NO]);
            row(l,3);
            key(l,' ',49); render(l); assert(![l->works[2][@"on"] boolValue]);
            key(l,' ',49); render(l); assert([l->works[2][@"on"] boolValue]);
            key(l,NSRightArrowFunctionKey,124);
            assert(l->window.firstResponder==[l->rows viewWithTag:10003]);
            key(l,' ',49); render(l); assert(![l->works[2][@"full"] boolValue]);
            key(l,NSRightArrowFunctionKey,124);
            assert(l->window.firstResponder==[l->rows viewWithTag:-103]);
            key(l,' ',49); render(l);
            assert(l->works.count==9 && [l->works[2][@"path"] isEqual:canonical(fixture(4)).path]);
            assert([prefs dictionaryForKey:@"config"][@"works"] && [[prefs dictionaryForKey:@"config"][@"works"] count]==9);
            [l->window setContentSize:NSMakeSize(600,680)];
            render(l);
            NSLog(@"Expanded content %@ available %@",NSStringFromRect(l->window.contentView.bounds),NSStringFromRect(l->rows.visibleRect));
            assert(l->rows.visibleRect.size.height>=5*rowHeight);
            for(int i=1;i<=9;i++){
                if(i*rowHeight>l->rows.visibleRect.size.height) [l reveal:i-1];
                row(l,i);
            }
            NSLog(@"Layout passed: persistence, minimum and expanded size, keyboard, scroll, toggle and removal");
        }
        [l shutdown];
    }
}
