#include <initializer_list>
#import <Cocoa/Cocoa.h>
int main(){
    @autoreleasepool {
        for(int base : {16,32,128,256,512}) for(int scale=1;scale<=2;scale++){
            int n=base*scale;
            NSBitmapImageRep *bitmap=[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
                pixelsWide:n pixelsHigh:n bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES
                isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
            [NSGraphicsContext saveGraphicsState];
            NSGraphicsContext.currentContext=[NSGraphicsContext graphicsContextWithBitmapImageRep:bitmap];
            NSAffineTransform *t=[NSAffineTransform transform]; [t scaleBy:n/100.0]; [t concat];
            NSBezierPath *bg=[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(7,7,86,86) xRadius:20 yRadius:20];
            [[[NSGradient alloc] initWithStartingColor:[NSColor colorWithSRGBRed:0.09 green:0.18 blue:0.4 alpha:1]
              endingColor:[NSColor colorWithSRGBRed:0 green:0.58 blue:0.67 alpha:1]] drawInBezierPath:bg angle:65];
            for(int j=0;j<2;j++) {
                [(j?NSColor.whiteColor:[NSColor colorWithSRGBRed:0.45 green:1 blue:0.88 alpha:1]) setStroke];
                NSBezierPath *p=[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(21+j*22,27+j*20,36,26) xRadius:13 yRadius:13];
                p.lineWidth=7; [p stroke];
            }
            [NSGraphicsContext restoreGraphicsState];
            NSString *path=[NSString stringWithFormat:@"build/Link.iconset/icon_%dx%d%@.png",base,base,scale==2?@"@2x":@""];
            [[bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:path atomically:YES];
        }
    }
}
