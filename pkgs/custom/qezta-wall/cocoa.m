// Plays a .qwl loop on the desktop of every display. Two small IOSurfaces take
// turns as the contents of one Core Animation layer per display; the rest of
// the desktop is a plain black layer with no pixels of its own.
// Stops drawing while windows cover the desktop everywhere, and on battery.
// The lock screen shows the system's desktop picture, not this window, so
// STILL.png becomes that picture.
#include "loop.h"
#import <Cocoa/Cocoa.h>
#import <IOKit/ps/IOPSKeys.h>
#import <IOKit/ps/IOPowerSources.h>
#import <IOSurface/IOSurfaceObjC.h>
#import <QuartzCore/QuartzCore.h>

static const struct loop *loop;
static NSURL *still;

@interface Wall : NSObject <NSApplicationDelegate>
- (void)update;
@end
static Wall *wall;

@implementation Wall {
  NSMutableArray<NSWindow *> *_windows;
  NSMutableArray<CALayer *> *_logos;
  IOSurface *_surfaces[2];
  struct canvas _canvases[2];
  NSTimer *_timer;
  unsigned _frame, _back;
}

static void powerChanged(void *context) { [wall update]; }

- (void)applicationDidFinishLaunching:(NSNotification *)note {
  for (int i = 0; i < 2; i++) {
    _surfaces[i] = [[IOSurface alloc] initWithProperties:@{
      IOSurfacePropertyKeyWidth : @(loop_width(loop)),
      IOSurfacePropertyKeyHeight : @(loop_height(loop)),
      IOSurfacePropertyKeyBytesPerElement : @4,
      IOSurfacePropertyKeyPixelFormat : @((uint32_t)'BGRA'),
    }];
    if (!_surfaces[i]) {
      fputs("no IOSurface\n", stderr);
      exit(1);
    }
    canvas_init(&_canvases[i], loop, _surfaces[i].baseAddress, _surfaces[i].bytesPerRow / 4);
  }
  _windows = [NSMutableArray new];
  _logos = [NSMutableArray new];
  NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
  [center addObserver:self selector:@selector(rebuild) name:NSApplicationDidChangeScreenParametersNotification object:nil];
  [center addObserver:self selector:@selector(update) name:NSWindowDidChangeOcclusionStateNotification object:nil];
  // macOS can only set the picture of the Space on screen, so the others get it when they show.
  [NSWorkspace.sharedWorkspace.notificationCenter addObserver:self
                                                     selector:@selector(setPicture)
                                                         name:NSWorkspaceActiveSpaceDidChangeNotification
                                                       object:nil];
  CFRunLoopSourceRef power = IOPSNotificationCreateRunLoopSource(powerChanged, NULL);
  if (power) {
    CFRunLoopAddSource(CFRunLoopGetMain(), power, kCFRunLoopDefaultMode);
    CFRelease(power);
  }
  [self rebuild];
}

- (void)rebuild {
  for (NSWindow *window in _windows) [window close];
  [_windows removeAllObjects];
  [_logos removeAllObjects];
  for (NSScreen *screen in NSScreen.screens) {
    NSRect area = screen.frame;
    NSWindow *window = [[NSWindow alloc] initWithContentRect:area
                                                   styleMask:NSWindowStyleMaskBorderless
                                                     backing:NSBackingStoreBuffered
                                                       defer:NO];
    window.releasedWhenClosed = NO;
    window.level = CGWindowLevelForKey(kCGDesktopWindowLevelKey);
    window.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorStationary |
                                NSWindowCollectionBehaviorIgnoresCycle;
    window.ignoresMouseEvents = YES;
    window.hasShadow = NO;
    window.animationBehavior = NSWindowAnimationBehaviorNone;
    window.backgroundColor = NSColor.blackColor;

    CALayer *root = [CALayer layer];
    root.backgroundColor = CGColorGetConstantColor(kCGColorBlack);
    CALayer *logo = [CALayer layer];
    CGFloat scale = area.size.height / (loop->grid_rows * loop->cell_h);
    CGFloat width = loop_width(loop) * scale, height = loop_height(loop) * scale;
    logo.frame = CGRectMake(round((area.size.width - width) / 2), round((area.size.height - height) / 2), width, height);
    logo.opaque = YES;
    logo.actions = @{@"contents" : NSNull.null};
    [root addSublayer:logo];
    NSView *view = window.contentView;
    view.layer = root; // layer-hosting: AppKit draws nothing itself
    view.wantsLayer = YES;

    [window setFrame:area display:NO];
    [window orderFront:nil];
    [_windows addObject:window];
    [_logos addObject:logo];
  }
  [self show];
  [self update];
  [self setPicture];
}

- (void)setPicture {
  if (!still) return;
  NSWorkspace *workspace = NSWorkspace.sharedWorkspace;
  NSDictionary *fill = @{
    NSWorkspaceDesktopImageScalingKey : @(NSImageScaleProportionallyUpOrDown),
    NSWorkspaceDesktopImageAllowClippingKey : @YES,
    NSWorkspaceDesktopImageFillColorKey : NSColor.blackColor,
  };
  for (NSScreen *screen in NSScreen.screens) {
    if ([[workspace desktopImageURLForScreen:screen].path isEqualToString:still.path]) continue;
    NSError *error = nil;
    if (![workspace setDesktopImageURL:still forScreen:screen options:fill error:&error])
      fprintf(stderr, "desktop picture: %s\n", error.localizedDescription.UTF8String);
  }
}

- (void)show {
  [_surfaces[_back] lockWithOptions:0 seed:nil];
  canvas_paint(&_canvases[_back], loop, _frame);
  [_surfaces[_back] unlockWithOptions:0 seed:nil];
  [CATransaction begin];
  [CATransaction setDisableActions:YES];
  for (CALayer *logo in _logos) logo.contents = _surfaces[_back];
  [CATransaction commit];
  _back ^= 1;
}

- (void)tick {
  _frame = (_frame + 1) % loop->frames;
  [self show];
}

- (void)update {
  BOOL visible = NO;
  for (NSWindow *window in _windows) visible |= (window.occlusionState & NSWindowOcclusionStateVisible) != 0;
  CFTypeRef info = IOPSCopyPowerSourcesInfo();
  BOOL battery = info && CFEqual(IOPSGetProvidingPowerSourceType(info), CFSTR(kIOPMBatteryPowerKey));
  if (info) CFRelease(info);
  BOOL run = visible && !battery;
  if (run && !_timer) {
    _timer = [NSTimer scheduledTimerWithTimeInterval:1.0 / loop->fps target:self selector:@selector(tick) userInfo:nil repeats:YES];
    _timer.tolerance = 0.3 / loop->fps;
  } else if (!run && _timer) {
    [_timer invalidate];
    _timer = nil;
  }
}
@end

int main(int argc, char **argv) {
  if (argc != 2 && argc != 3) {
    fprintf(stderr, "usage: %s LOOP.qwl [STILL.png]\n", argv[0]);
    return 2;
  }
  loop = loop_open(argv[1]);
  @autoreleasepool {
    if (argc == 3) still = [NSURL fileURLWithPath:@(argv[2])];
    NSApplication *app = NSApplication.sharedApplication;
    app.activationPolicy = NSApplicationActivationPolicyAccessory;
    wall = [Wall new];
    app.delegate = wall;
    [app run];
  }
  return 0;
}
