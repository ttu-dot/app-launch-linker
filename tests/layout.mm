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
static void testGuide(Linker *l){
    [l->window setContentSize:l->window.contentMinSize]; render(l);
    NSString *version=NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"];
    NSString *expected=[@"App Launch Linker v" stringByAppendingString:version];
    assert(version.length && [l->window.title isEqual:expected] && l->window.visible);
    assert(l->window.titleVisibility==NSWindowTitleVisible && reachable(l->guideButton));
    CGFloat titleWidth=[expected sizeWithAttributes:@{NSFontAttributeName:[NSFont titleBarFontOfSize:0]}].width;
    assert(l->window.frame.size.width>titleWidth+180);
    NSMenu *m=l->item.menu;
    assert(m.itemArray.firstObject==l->versionItem && [l->versionItem.title isEqual:expected]);
    assert(!l->versionItem.hidden && !l->guideItem.hidden);
    __block BOOL opened=NO;
    id token=[NSNotificationCenter.defaultCenter addObserverForName:NSMenuDidBeginTrackingNotification
        object:m queue:nil usingBlock:^(NSNotification *n){opened=YES;}];
    NSTimer *stop=[NSTimer timerWithTimeInterval:.4 repeats:NO block:^(NSTimer *t){[m cancelTracking];}];
    [NSRunLoop.mainRunLoop addTimer:stop forMode:NSRunLoopCommonModes];
    [m popUpMenuPositioningItem:l->versionItem atLocation:NSMakePoint(120,375) inView:l->window.contentView];
    [NSNotificationCenter.defaultCenter removeObserver:token];
    assert(opened && m.size.width>titleWidth && l->versionItem.enabled);
    NSDictionary *before=[NSUserDefaults.standardUserDefaults dictionaryForKey:@"config"];
    [m performActionForItemAtIndex:[m indexOfItem:l->guideItem]]; render(l);
    assert(l->guide.visible && [l->guide.title containsString:expected]);
    [l->guide setContentSize:l->guide.contentMinSize];
    [l->guide display]; render(l);
    NSTextView *v=l->guideText;
    assert(reachable(l->closeGuideButton) && v.selectable && !v.editable);
    assert(v.visibleRect.size.width>300 && v.visibleRect.size.height>150);
    for(NSString *s in @[@"选择目标",@"匹配诊断",@"启动后全屏",@"全局控制",@"登录时启动",@"保留配置",@"准备卸载"])
        assert([v.string containsString:s]);
    assert([v.textStorage attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL]);
    assert(v.frame.size.height>v.visibleRect.size.height);
    [v scrollRangeToVisible:[v.string rangeOfString:@"废纸篓"]]; render(l);
    assert(v.visibleRect.origin.y>0 && NSMaxY(v.visibleRect)>v.frame.size.height-100);
    [l->closeGuideButton performClick:nil]; render(l);
    assert(!l->guide.visible && l->window.visible);
    [l->guideButton performClick:nil]; render(l);
    assert(l->guide.visible && v.visibleRect.origin.y<25);
    [l->guide performClose:nil]; render(l);
    assert(!l->guide.visible && [before isEqual:[NSUserDefaults.standardUserDefaults dictionaryForKey:@"config"]]);
    NSLog(@"Guide passed %@ menu, titles, both entrances, small window, scrolling and close",version);
}

int main(int argc,char **argv){
    @autoreleasepool {
        alarm(60);
        [NSApplication sharedApplication]; [NSApp finishLaunching];
        NSUserDefaults *prefs=NSUserDefaults.standardUserDefaults;
        BOOL seed=argc==1;
        if(seed) [prefs setObject:@{@"works":@[],@"delay":@3} forKey:@"config"];
        Linker *l=[LayoutHarness new];
        [l applicationDidFinishLaunching:[NSNotification notificationWithName:NSApplicationDidFinishLaunchingNotification object:NSApp]];
        [l show:nil]; render(l);
        if(seed){
            assert(l->linked && l->autoExit && l->exitBox.enabled);
            [l->exitBox performClick:nil]; [l->linkBox performClick:nil];
            assert(!l->linked && !l->autoExit && !l->exitBox.enabled);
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
            ModePicker *picker=(ModePicker *)[l->rows viewWithTag:10003];
            assert(picker.indexOfSelectedItem==0);
            [picker selectItemAtIndex:1]; [picker sendAction:picker.action to:picker.target];
            assert(screenMode(l->works[2])==1);
            assert(picker.numberOfItems==2);
            assert([l->works[2][@"full"] boolValue] && !l->works[1][@"full"]);
            NSMutableDictionary *legacy=[l->works[1] mutableCopy];
            legacy[@"screenKey"]=@"F11"; legacy[@"full"]=@YES;
            l->works[1]=legacy; [l save];
            [prefs synchronize];
        } else {
            assert(!l->linked && !l->autoExit && !l->target && !l->step.enabled);
            assert(![l->detail.stringValue containsString:@"请先选择"]);
            NSString *path=l->works[2][@"path"];
            assert(l->armed[path] && !l->paused && !l->linkMenu.state);
            NSMenu *menu=l->item.menu;
            for(int i=0;i<2;i++){
                [menu performActionForItemAtIndex:[menu indexOfItem:l->linkMenu]];
                assert(l->linked==(i==0) && l->linkBox.state==l->linked && l->armed[path]);
            }
            assert([l->toggle.title isEqual:@"暂停全部自动化"]);
            [l->pauseButton performClick:nil];
            assert(!l->armed.count && [l->toggle.title isEqual:@"恢复全部自动化"]);
            [l->pauseButton performClick:nil];
            assert(l->armed[path] && !l->linked);
            testGuide(l);
            assert(l->works.count==10 && [l->works[2][@"full"] boolValue]);
            NSDictionary *restored=[prefs dictionaryForKey:@"config"][@"works"][1];
            assert(!restored[@"screenKey"] && [restored[@"full"] isEqual:@NO]);
            assert(!screenMode(l->works[1]) && !l->sessions.count);
            for(int i=1;i<=10;i++) assert([l->works[i-1][@"path"] isEqual:canonical(fixture(i)).path]);
            [l->window setContentSize:l->window.contentMinSize];
            row(l,3);
            assert(reachable(l->linkBox) && reachable(l->exitBox));
            assert(!NSIntersectsRect(l->linkBox.frame,l->exitBox.frame));
            assert(l->exitBox.intrinsicContentSize.width<=l->exitBox.frame.size.width);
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
            ModePicker *picker=(ModePicker *)l->window.firstResponder;
            assert(picker.indexOfSelectedItem==1);
            [picker selectItemAtIndex:0]; [picker sendAction:picker.action to:picker.target];
            render(l); assert(![l->works[2][@"full"] boolValue]);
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
