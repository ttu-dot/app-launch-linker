#import <Cocoa/Cocoa.h>
#include <cassert>
int main(int argc, char **argv){
    @autoreleasepool {
        assert(argc==2);
        [NSApplication sharedApplication];
        NSURL *url=[NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[1]]];
        __block NSRunningApplication *app=nil;
        [NSWorkspace.sharedWorkspace openApplicationAtURL:url configuration:[NSWorkspaceOpenConfiguration configuration]
            completionHandler:^(NSRunningApplication *a,NSError *err){
                assert(!err && a);
                dispatch_async(dispatch_get_main_queue(),^{app=a;});
            }];
        for(int i=0;i<150 && !app.finishedLaunching;i++)
            [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.1]];
        assert(app.finishedLaunching && [app.bundleURL.URLByResolvingSymlinksInPath.path isEqual:url.URLByResolvingSymlinksInPath.path]);
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:2]];
        assert(!app.terminated && [app terminate]);
        for(int i=0;i<100 && !app.terminated;i++)
            [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.1]];
        assert(app.terminated);
        NSLog(@"downloaded app launch and quit passed");
    }
}
