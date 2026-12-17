// SPDX-License-Identifier: MIT
// DuoStatus-like status bar indicator for iOS 17 / roothide.
// Ring = battery, bottom dots = signal, center = Wi-Fi / network type.
// Tap the ring to reveal the system status bar icons for ~2 seconds.

#import <UIKit/UIKit.h>
#import <CoreGraphics/CoreGraphics.h>
#import <CoreTelephony/CTTelephonyNetworkInfo.h>
#import <os/log.h>
#import <substrate.h>
#import <dlfcn.h>
#import <objc/runtime.h>
#import <objc/message.h>

static os_log_t TweakLog(void) {
    static os_log_t log;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        log = os_log_create(APELIN_PACKAGE_ID, "tweak");
    });
    return log;
}

static NSString *const kDomain = @"" APELIN_PACKAGE_ID;
static NSString *const kChangedNotification = @"" APELIN_PACKAGE_ID "/changed";

#pragma mark - IOKit power sources

extern CFTypeRef IOPSCopyPowerSourcesInfo(void);
extern CFArrayRef IOPSCopyPowerSourcesList(CFTypeRef blob);
extern CFDictionaryRef IOPSGetPowerSourceDescription(CFTypeRef blob, CFTypeRef ps);

#pragma mark - Configuration

@interface DuoConfig : NSObject
@property (nonatomic, assign) BOOL enabled;
@property (nonatomic, assign) BOOL enableTransitionAnimation;
@property (nonatomic, assign) BOOL showBatteryPercent;
@property (nonatomic, assign) BOOL showChargingBolt;
@property (nonatomic, assign) BOOL showChargingTime;
@property (nonatomic, assign) BOOL showVPNColor;
@property (nonatomic, assign) BOOL disableIslandOffset;
@property (nonatomic, assign) BOOL blockStatusBarTapToTop;
@property (nonatomic, assign) BOOL enableCustomColors;
@property (nonatomic, assign) CGFloat indicatorSize;
@property (nonatomic, assign) CGFloat lineWidth;
@property (nonatomic, assign) CGFloat offsetX;
@property (nonatomic, assign) CGFloat offsetY;
@property (nonatomic, assign) CGFloat batteryPercentSize;
@property (nonatomic, strong) UIColor *customSignalColor;
@property (nonatomic, strong) UIColor *customWifiColor;
@property (nonatomic, strong) UIColor *customRingProgressColor;
@property (nonatomic, strong) UIColor *customRingTrackColor;
@property (nonatomic, strong) UIColor *customBoltColor;
+ (instancetype)shared;
- (void)reload;
@end

static id DuoPref(NSString *key) {
    return (__bridge_transfer id)CFPreferencesCopyAppValue((__bridge CFStringRef)key, (__bridge CFStringRef)kDomain);
}

static BOOL DuoBool(NSString *key, BOOL fallback) {
    id v = DuoPref(key);
    if ([v isKindOfClass:[NSNumber class]]) return [v boolValue];
    if ([v isKindOfClass:[NSString class]]) return [v boolValue];
    return fallback;
}

static CGFloat DuoFloat(NSString *key, CGFloat fallback) {
    id v = DuoPref(key);
    if ([v isKindOfClass:[NSNumber class]] || [v isKindOfClass:[NSString class]]) {
        return [v doubleValue];
    }
    return fallback;
}

static UIColor *DuoColorFromHex(NSString *hex) {
    if (![hex isKindOfClass:[NSString class]]) return nil;
    NSString *s = [[hex stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] uppercaseString];
    if ([s hasPrefix:@"#"]) s = [s substringFromIndex:1];
    if ([s hasPrefix:@"0X"]) s = [s substringFromIndex:2];
    if (s.length != 6) return nil;
    unsigned int value = 0;
    NSScanner *scanner = [NSScanner scannerWithString:s];
    if (![scanner scanHexInt:&value]) return nil;
    return [UIColor colorWithRed:((value >> 16) & 0xFF) / 255.0
                           green:((value >> 8) & 0xFF) / 255.0
                            blue:(value & 0xFF) / 255.0
                           alpha:1.0];
}

@implementation DuoConfig

+ (instancetype)shared {
    static DuoConfig *cfg;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cfg = [[DuoConfig alloc] init];
        [cfg reload];
    });
    return cfg;
}

- (void)reload {
    self.enabled = DuoBool(@"enabled", YES);
    self.enableTransitionAnimation = DuoBool(@"enableTransitionAnimation", YES);
    self.showBatteryPercent = DuoBool(@"showBatteryPercent", YES);
    self.showChargingBolt = DuoBool(@"showChargingBolt", YES);
    self.showChargingTime = DuoBool(@"showChargingTime", NO);
    self.showVPNColor = DuoBool(@"showVPNColor", NO);
    self.disableIslandOffset = DuoBool(@"disableIslandOffset", NO);
    self.blockStatusBarTapToTop = DuoBool(@"blockStatusBarTapToTop", NO);
    self.enableCustomColors = DuoBool(@"enableCustomColors", NO);
    self.indicatorSize = DuoFloat(@"indicatorSize", 1.2);
    self.lineWidth = DuoFloat(@"lineWidth", 1.8);
    self.offsetX = DuoFloat(@"offsetX", 0.0);
    self.offsetY = DuoFloat(@"offsetY", 0.0);
    self.batteryPercentSize = DuoFloat(@"batteryPercentSize", 0.8);
    self.customSignalColor = DuoColorFromHex(DuoPref(@"colorSignal"));
    self.customWifiColor = DuoColorFromHex(DuoPref(@"colorWifi"));
    self.customRingProgressColor = DuoColorFromHex(DuoPref(@"colorRingProgress"));
    self.customRingTrackColor = DuoColorFromHex(DuoPref(@"colorRingTrack"));
    self.customBoltColor = DuoColorFromHex(DuoPref(@"colorBolt"));
}
@end

#pragma mark - Status state

@interface DuoState : NSObject
@property (nonatomic, assign) CGFloat batteryLevel;      // 0..1
@property (nonatomic, assign) BOOL charging;
@property (nonatomic, assign) BOOL fullyCharged;
@property (nonatomic, assign) BOOL lowPower;
@property (nonatomic, assign) int signalBars;            // 0..4
@property (nonatomic, assign) BOOL wifiConnected;
@property (nonatomic, assign) int wifiBars;              // 0..3
@property (nonatomic, assign) BOOL airplaneMode;
@property (nonatomic, assign) BOOL vpnConnected;
@property (nonatomic, assign) BOOL noService;
@property (nonatomic, copy) NSString *networkTypeText;
@property (nonatomic, assign) int minutesToFull;
@property (nonatomic, strong) UIColor *systemTint;
@end

@implementation DuoState
@end

#pragma mark - Ring view

@interface DuoRingView : UIView
@property (nonatomic, strong) DuoState *state;
@property (nonatomic, strong) DuoConfig *config;
@end

@implementation DuoRingView

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        self.userInteractionEnabled = YES;
    }
    return self;
}

static UIColor *DuoDefaultTint(void) {
    return [UIColor colorWithWhite:1.0 alpha:0.95];
}

// 跟随系统状态栏内容的颜色：浅色背景用深色内容，深色背景用浅色内容，
// 避免自绘指示器在某些壁纸/页面下看不清。
static UIColor *DuoTintForScene(UIWindowScene *scene) {
    UIStatusBarStyle style = UIStatusBarStyleDefault;
    if (scene && scene.statusBarManager) {
        style = scene.statusBarManager.statusBarStyle;
    }
    if (style == UIStatusBarStyleDarkContent) {
        return [UIColor colorWithWhite:0.0 alpha:0.92];
    }
    if (style == UIStatusBarStyleLightContent) {
        return [UIColor colorWithWhite:1.0 alpha:0.95];
    }
    UIUserInterfaceStyle uiStyle = UIUserInterfaceStyleUnspecified;
    if (scene) uiStyle = scene.traitCollection.userInterfaceStyle;
    return (uiStyle == UIUserInterfaceStyleLight)
        ? [UIColor colorWithWhite:0.0 alpha:0.92]
        : [UIColor colorWithWhite:1.0 alpha:0.95];
}

- (void)drawArcCenter:(CGPoint)c radius:(CGFloat)r from:(CGFloat)fromDeg to:(CGFloat)toDeg color:(UIColor *)color width:(CGFloat)w {
    if (fabs(toDeg - fromDeg) < 0.01) return;
    UIBezierPath *p = [UIBezierPath bezierPathWithArcCenter:c radius:r startAngle:fromDeg * M_PI / 180.0 endAngle:toDeg * M_PI / 180.0 clockwise:YES];
    p.lineWidth = w;
    p.lineCapStyle = kCGLineCapRound;
    [color setStroke];
    [p stroke];
}

- (void)drawWifiFanCenter:(CGPoint)c maxSide:(CGFloat)side color:(UIColor *)color alpha:(CGFloat)alpha {
    if (alpha <= 0.01) return;
    CGPoint base = CGPointMake(c.x, c.y + side * 0.30);
    CGFloat r0 = side * 0.14;
    CGFloat r1 = side * 0.34;
    CGFloat r2 = side * 0.54;
    UIColor *col = [color colorWithAlphaComponent:alpha];
    [col setStroke];
    [col setFill];
    for (CGFloat r = r1; r <= r2 + 0.01; r += (r2 - r1)) {
        UIBezierPath *p = [UIBezierPath bezierPathWithArcCenter:base radius:r startAngle:-135.0 * M_PI / 180.0 endAngle:-45.0 * M_PI / 180.0 clockwise:YES];
        p.lineWidth = MAX(1.2, side * 0.10);
        p.lineCapStyle = kCGLineCapRound;
        [p stroke];
    }
    UIBezierPath *dot = [UIBezierPath bezierPathWithArcCenter:base radius:r0 * 0.55 startAngle:0 endAngle:2 * M_PI clockwise:YES];
    [dot fill];
}

- (void)drawBoltAt:(CGPoint)c side:(CGFloat)side color:(UIColor *)color {
    // Small lightning bolt polygon centered at c.
    CGFloat w = side * 0.55, h = side * 0.9;
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p moveToPoint:CGPointMake(c.x + w * 0.10, c.y - h * 0.5)];
    [p addLineToPoint:CGPointMake(c.x - w * 0.38, c.y + h * 0.06)];
    [p addLineToPoint:CGPointMake(c.x - w * 0.03, c.y + h * 0.06)];
    [p addLineToPoint:CGPointMake(c.x - w * 0.14, c.y + h * 0.5)];
    [p addLineToPoint:CGPointMake(c.x + w * 0.38, c.y - h * 0.10)];
    [p addLineToPoint:CGPointMake(c.x + w * 0.02, c.y - h * 0.10)];
    [p closePath];
    [color setFill];
    [p fill];
}

- (void)drawText:(NSString *)text atCenter:(CGPoint)c maxWidth:(CGFloat)maxW maxHeight:(CGFloat)maxH color:(UIColor *)color weight:(UIFontWeight)weight {
    if (text.length == 0) return;
    CGFloat size = maxH * 0.95;
    UIFont *font = [UIFont systemFontOfSize:MAX(5.0, size) weight:weight];
    NSMutableParagraphStyle *ps = [NSMutableParagraphStyle new];
    ps.alignment = NSTextAlignmentCenter;
    NSDictionary *attrs = @{ NSFontAttributeName: font, NSForegroundColorAttributeName: color, NSParagraphStyleAttributeName: ps };
    CGSize ts = [text sizeWithAttributes:attrs];
    if (ts.width > maxW && ts.width > 0) {
        CGFloat scale = maxW / ts.width;
        font = [UIFont systemFontOfSize:MAX(4.5, size * scale) weight:weight];
        attrs = @{ NSFontAttributeName: font, NSForegroundColorAttributeName: color, NSParagraphStyleAttributeName: ps };
        ts = [text sizeWithAttributes:attrs];
    }
    [text drawInRect:CGRectMake(c.x - ts.width / 2.0, c.y - ts.height / 2.0, ts.width, ts.height) withAttributes:attrs];
}

- (void)drawRect:(CGRect)rect {
    (void)rect;
    DuoState *s = self.state;
    DuoConfig *cfg = self.config;
    if (!s || !cfg) return;

    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;

    CGFloat side = MIN(self.bounds.size.width, self.bounds.size.height);
    CGFloat scale = MAX(0.5, cfg.indicatorSize);
    CGPoint center = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds) - side * 0.04);

    // Ring radius leaves room at the bottom for the signal dots.
    CGFloat lineW = MAX(0.8, cfg.lineWidth * scale * 0.72);
    lineW = MIN(lineW, side * 0.14);
    CGFloat radius = side * 0.5 - lineW / 2.0 - side * 0.10;

    // Colors.
    UIColor *tint = s.systemTint ? s.systemTint : DuoDefaultTint();
    UIColor *ringTrack = cfg.enableCustomColors && cfg.customRingTrackColor ? cfg.customRingTrackColor : [tint colorWithAlphaComponent:0.28];
    UIColor *progress;
    if (cfg.enableCustomColors && cfg.customRingProgressColor) {
        progress = cfg.customRingProgressColor;
    } else if (s.lowPower) {
        progress = [UIColor colorWithRed:1.0 green:0.78 blue:0.10 alpha:1.0];
    } else if (s.batteryLevel <= 0.20) {
        progress = [UIColor colorWithRed:1.0 green:0.27 blue:0.27 alpha:1.0];
    } else if (s.charging) {
        progress = [UIColor colorWithRed:0.20 green:0.90 blue:0.39 alpha:1.0];
    } else {
        progress = [UIColor colorWithRed:0.30 green:0.85 blue:0.45 alpha:1.0];
    }
    UIColor *signalColor = cfg.enableCustomColors && cfg.customSignalColor ? cfg.customSignalColor : tint;
    UIColor *wifiColor = cfg.enableCustomColors && cfg.customWifiColor ? cfg.customWifiColor : tint;
    UIColor *boltColor = cfg.enableCustomColors && cfg.customBoltColor ? cfg.customBoltColor : [UIColor colorWithRed:1.0 green:0.82 blue:0.20 alpha:1.0];
    if (cfg.showVPNColor && s.vpnConnected && !cfg.enableCustomColors) {
        wifiColor = [UIColor colorWithRed:0.72 green:0.52 blue:1.0 alpha:1.0];
    }

    // Track.
    [self drawArcCenter:center radius:radius from:-90.0 to:270.0 color:ringTrack width:lineW];

    // Battery progress ring (starting at top, clockwise).
    CGFloat progressFraction = MAX(0.0, MIN(1.0, s.batteryLevel));
    if (s.charging && progressFraction <= 0.0) progressFraction = 0.01;
    if (progressFraction > 0.0) {
        [self drawArcCenter:center radius:radius from:-90.0 to:-90.0 + 360.0 * progressFraction color:progress width:lineW];
    }

    // Signal dots along the bottom of the ring.
    CGFloat dotR = MAX(1.1, side * 0.055);
    CGFloat gap = dotR * 2.7;
    CGFloat dotsY = center.y + radius + lineW / 2.0 + dotR * 0.6;
    if (dotsY + dotR > self.bounds.size.height - 0.5) {
        dotsY = self.bounds.size.height - dotR - 0.5;
    }
    int totalDots = 4;
    int lit = s.airplaneMode ? 0 : MAX(0, MIN(totalDots, s.signalBars));
    for (int i = 0; i < totalDots; i++) {
        CGFloat x = center.x + (i - (totalDots - 1) / 2.0) * gap;
        UIBezierPath *d = [UIBezierPath bezierPathWithArcCenter:CGPointMake(x, dotsY) radius:dotR startAngle:0 endAngle:2 * M_PI clockwise:YES];
        UIColor *c = (i < lit) ? signalColor : [tint colorWithAlphaComponent:0.25];
        if (s.noService && i == 0) c = [tint colorWithAlphaComponent:0.25];
        [c setFill];
        [d fill];
    }

    // Center content: charging bolt, Wi-Fi fan or network text.
    CGFloat inner = radius * 2.0 - lineW * 1.8;
    if (inner < 4) inner = MAX(4, radius * 1.2);
    CGPoint symbolCenter = CGPointMake(center.x, center.y - inner * 0.04);

    if (s.charging && cfg.showChargingBolt) {
        [self drawBoltAt:CGPointMake(center.x, center.y - inner * 0.12) side:inner * 0.62 color:boltColor];
        if (s.wifiConnected) {
            [self drawWifiFanCenter:CGPointMake(center.x, center.y + inner * 0.22) maxSide:inner * 0.32 color:wifiColor alpha:0.95];
        } else if (s.networkTypeText.length) {
            [self drawText:s.networkTypeText atCenter:CGPointMake(center.x, center.y + inner * 0.24) maxWidth:inner * 0.95 maxHeight:inner * 0.30 color:wifiColor weight:UIFontWeightHeavy];
        }
    } else if (s.airplaneMode) {
        [self drawText:@"✈" atCenter:symbolCenter maxWidth:inner * 0.85 maxHeight:inner * 0.5 color:wifiColor weight:UIFontWeightSemibold];
    } else if (s.wifiConnected) {
        [self drawWifiFanCenter:CGPointMake(center.x, center.y - inner * 0.06) maxSide:inner * 0.72 color:wifiColor alpha:0.95];
    } else if (s.networkTypeText.length) {
        [self drawText:s.networkTypeText atCenter:CGPointMake(center.x, center.y - inner * 0.06) maxWidth:inner * 0.9 maxHeight:inner * 0.48 color:wifiColor weight:UIFontWeightHeavy];
    }

    // Battery percent / charging time text.
    NSString *small = nil;
    if (s.charging && cfg.showChargingTime && s.minutesToFull > 0) {
        int m = s.minutesToFull;
        if (m >= 60) small = [NSString stringWithFormat:@"%dh%d", m / 60, m % 60];
        else small = [NSString stringWithFormat:@"%dm", m];
    } else if (cfg.showBatteryPercent) {
        small = [NSString stringWithFormat:@"%d", (int)lround(s.batteryLevel * 100.0)];
    }
    if (small.length) {
        CGFloat pctSize = inner * MAX(0.25, cfg.batteryPercentSize) * 0.42;
        UIFont *font = [UIFont systemFontOfSize:MAX(5.0, pctSize) weight:UIFontWeightBold];
        NSMutableParagraphStyle *ps = [NSMutableParagraphStyle new];
        ps.alignment = NSTextAlignmentCenter;
        NSDictionary *attrs = @{ NSFontAttributeName: font, NSForegroundColorAttributeName: [tint colorWithAlphaComponent:0.9], NSParagraphStyleAttributeName: ps };
        CGSize ts = [small sizeWithAttributes:attrs];
        if (ts.width > inner * 0.95 && ts.width > 0) {
            font = [UIFont systemFontOfSize:MAX(4.5, pctSize * (inner * 0.95 / ts.width)) weight:UIFontWeightBold];
            attrs = @{ NSFontAttributeName: font, NSForegroundColorAttributeName: [tint colorWithAlphaComponent:0.9], NSParagraphStyleAttributeName: ps };
            ts = [small sizeWithAttributes:attrs];
        }
        CGFloat y = center.y + inner * 0.26;
        [small drawInRect:CGRectMake(center.x - ts.width / 2.0, y - ts.height / 2.0, ts.width, ts.height) withAttributes:attrs];
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self setNeedsDisplay];
}
@end

#pragma mark - Overlay window

@interface DuoWindow : UIWindow
@end
@implementation DuoWindow
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *v = [super hitTest:point withEvent:event];
    return v;
}
@end

#pragma mark - Controller / runtime

@interface DuoController : NSObject
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) DuoRingView *ringView;
@property (nonatomic, strong) NSTimer *timer;
@property (nonatomic, strong) NSHashTable *nativeViews;
@property (nonatomic, strong) DuoState *state;
@property (nonatomic, assign) BOOL expanded;
@property (nonatomic, assign) NSTimeInterval expandUntil;
@property (nonatomic, assign) NSTimeInterval lastScanTime;
@property (nonatomic, assign) BOOL appliedAlpha;
@end

@implementation DuoController {
    BOOL _nativeHidden;
}

+ (instancetype)shared {
    static DuoController *c;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        c = [[DuoController alloc] init];
        c.state = [[DuoState alloc] init];
        c.nativeViews = [NSHashTable weakObjectsHashTable];
    });
    return c;
}

- (void)start {
    if (self.timer) return;
    self.timer = [NSTimer timerWithTimeInterval:0.4 target:self selector:@selector(tick) userInfo:nil repeats:YES];
    [[NSRunLoop mainRunLoop] addTimer:self.timer forMode:NSRunLoopCommonModes];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(prefChanged) name:kChangedNotification object:nil];
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    (__bridge const void *)self,
                                    DuoDarwinCallback,
                                    (__bridge CFStringRef)kChangedNotification,
                                    NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);
    [self tick];
}

static void DuoDarwinCallback(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    (void)center; (void)name; (void)object; (void)userInfo;
    dispatch_async(dispatch_get_main_queue(), ^{
        [(__bridge DuoController *)observer prefChanged];
    });
}

- (void)prefChanged {
    [[DuoConfig shared] reload];
    self.lastScanTime = 0;
    [self adjustVisibility];
    [self setNeedsRefresh];
}

- (void)setNeedsRefresh {
    self.ringView.config = [DuoConfig shared];
    self.ringView.state = self.state;
    [self.ringView setNeedsDisplay];
}

#pragma mark Windows / scenes

- (UIWindowScene *)activeScene {
    UIWindowScene *best = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        UIWindowScene *ws = (UIWindowScene *)scene;
        if (!best) best = ws;
        if (ws.activationState == UISceneActivationStateForegroundActive) return ws;
    }
    return best;
}

- (void)ensureWindow {
    DuoConfig *cfg = [DuoConfig shared];
    if (!cfg.enabled) {
        if (self.window) {
            self.window.hidden = YES;
            [self restoreNativeViews];
            self.window = nil;
            self.ringView = nil;
        }
        return;
    }
    if (self.window && self.window.windowScene) return;
    UIWindowScene *scene = [self activeScene];
    if (!scene) return;
    CGFloat side = [self designSideForConfig:cfg];
    DuoWindow *win = [[DuoWindow alloc] initWithWindowScene:scene];
    win.frame = CGRectMake(0, 0, side + 20, side + 20);
    win.backgroundColor = [UIColor clearColor];
    win.opaque = NO;
    win.windowLevel = UIWindowLevelStatusBar + 5.0;
    win.userInteractionEnabled = YES;
    win.rootViewController = nil;
    DuoRingView *ring = [[DuoRingView alloc] initWithFrame:CGRectMake(10, 10, side, side)];
    ring.config = cfg;
    ring.state = self.state;
    [win addSubview:ring];
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap:)];
    tap.cancelsTouchesInView = NO;
    [win addGestureRecognizer:tap];
    win.hidden = NO;
    self.window = win;
    self.ringView = ring;
    self.lastScanTime = 0;
}

- (CGFloat)designSideForConfig:(DuoConfig *)cfg {
    CGFloat side = 24.0 * MAX(0.5, cfg.indicatorSize);
    return MIN(46.0, MAX(14.0, side));
}

#pragma mark Native status bar views

static BOOL DuoNameMatchesItem(NSString *clsName) {
    NSString *n = clsName.lowercaseString;
    if ([n hasPrefix:@"duo"]) return NO;
    if ([n containsString:@"statusbarwindow"]) return NO;
    if ([n containsString:@"battery"]) return YES;
    if ([n containsString:@"wifi"]) return YES;
    if ([n containsString:@"cellular"]) return YES;
    if ([n containsString:@"signal"]) return YES;
    return NO;
}

static void DuoCollectViews(UIView *view, NSMutableArray *out, int depth) {
    if (!view || depth > 12) return;
    if (DuoNameMatchesItem(NSStringFromClass(view.class))) {
        [out addObject:view];
    }
    for (UIView *sub in view.subviews) {
        DuoCollectViews(sub, out, depth + 1);
    }
}

- (NSArray *)allWindows {
    NSMutableArray *wins = [NSMutableArray array];
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if ([scene isKindOfClass:[UIWindowScene class]]) {
            [wins addObjectsFromArray:((UIWindowScene *)scene).windows];
        }
    }
    return wins;
}

- (void)scanNativeViewsIfNeeded {
    NSTimeInterval now = CACurrentMediaTime();
    BOOL stale = (now - self.lastScanTime > 1.5);
    BOOL alive = NO;
    for (UIView *v in self.nativeViews.allObjects) {
        if (v.window != nil) { alive = YES; break; }
    }
    if (!stale && alive) return;
    self.lastScanTime = now;
    NSMutableArray *found = [NSMutableArray array];
    NSArray *wins = [self allWindows];
    // First pass: windows that look like status bar hosts.
    NSMutableArray *candidates = [NSMutableArray array];
    for (UIWindow *w in wins) {
        if (![w isKindOfClass:[UIWindow class]]) continue;
        if (w == self.window) continue;
        NSString *wc = NSStringFromClass(w.class).lowercaseString;
        NSString *rc = NSStringFromClass(w.rootViewController.class).lowercaseString;
        BOOL looksStatus = [wc containsString:@"statusbar"] || [rc containsString:@"statusbar"] || w.windowLevel >= 900.0;
        if (looksStatus) [candidates addObject:w];
    }
    if (candidates.count == 0) {
        for (UIWindow *w in wins) {
            if (w != self.window && [w isKindOfClass:[UIWindow class]]) [candidates addObject:w];
        }
    }
    for (UIWindow *w in candidates) {
        DuoCollectViews(w, found, 0);
    }
    if (found.count == 0) {
        for (UIWindow *w in wins) {
            if (w != self.window) DuoCollectViews(w, found, 0);
        }
    }
    [self.nativeViews removeAllObjects];
    for (UIView *v in found) {
        // Ignore clearly oversized containers.
        if (v.bounds.size.width > 200 || v.bounds.size.height > 80) continue;
        [self.nativeViews addObject:v];
    }
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (UIView *v in self.nativeViews.allObjects) {
        [names addObject:NSStringFromClass(v.class)];
        if (names.count >= 6) break;
    }
    os_log(TweakLog(), "DuoScan found=%lu kept=%lu candidates=%lu classes=%{public}@",
           (unsigned long)found.count, (unsigned long)self.nativeViews.count,
           (unsigned long)candidates.count, [names componentsJoinedByString:@","]);
}

- (CGRect)screenRectForView:(UIView *)view {
    if (!view.window) return CGRectZero;
    CGRect r = [view convertRect:view.bounds toView:view.window];
    UIWindowScene *ws = view.window.windowScene;
    if (ws) {
        @try {
            r = [view.window convertRect:r toCoordinateSpace:ws.coordinateSpace];
        } @catch (__unused NSException *e) {
        }
    }
    return r;
}

- (void)applyNativeHidden:(BOOL)hidden animated:(BOOL)animated {
    if (self.nativeViews.count == 0) return;
    BOOL animate = animated && [DuoConfig shared].enableTransitionAnimation;
    void (^block)(void) = ^{
        for (UIView *v in self.nativeViews.allObjects) {
            if (v.window == nil) continue;
            v.alpha = hidden ? 0.0 : 1.0;
        }
    };
    if (animate) {
        [UIView animateWithDuration:0.18 animations:block];
    } else {
        block();
    }
}

- (void)restoreNativeViews {
    for (UIView *v in self.nativeViews.allObjects) {
        if (v.window != nil) v.alpha = 1.0;
    }
}

- (void)adjustVisibility {
    DuoConfig *cfg = [DuoConfig shared];
    BOOL shouldHide = cfg.enabled && !self.expanded;
    if (shouldHide) {
        [self applyNativeHidden:YES animated:YES];
    } else {
        [self applyNativeHidden:NO animated:YES];
    }
}

#pragma mark Tap / reveal

- (void)handleTap:(UITapGestureRecognizer *)g {
    (void)g;
    if (![DuoConfig shared].enabled) return;
    if (self.expanded) {
        // Collapse immediately.
        self.expanded = NO;
        [self adjustVisibility];
        [self setRingAlpha:1.0 animated:YES];
        return;
    }
    self.expanded = YES;
    self.expandUntil = CACurrentMediaTime() + 2.0;
    [self adjustVisibility];
    [self setRingAlpha:0.0 animated:YES];
}

- (void)setRingAlpha:(CGFloat)alpha animated:(BOOL)animated {
    if (!self.ringView) return;
    if (animated && [DuoConfig shared].enableTransitionAnimation) {
        [UIView animateWithDuration:0.18 animations:^{
            self.ringView.alpha = alpha;
        }];
    } else {
        self.ringView.alpha = alpha;
    }
}

#pragma mark State gathering

- (void)readBattery {
    DuoState *s = self.state;
    CFTypeRef blob = IOPSCopyPowerSourcesInfo();
    BOOL got = NO;
    if (blob) {
        CFArrayRef list = IOPSCopyPowerSourcesList(blob);
        if (list) {
            CFIndex count = CFArrayGetCount(list);
            for (CFIndex i = 0; i < count; i++) {
                CFTypeRef ps = CFArrayGetValueAtIndex(list, i);
                CFDictionaryRef desc = IOPSGetPowerSourceDescription(blob, ps);
                if (!desc) continue;
                CFStringRef transport = CFDictionaryGetValue(desc, CFSTR("Transport Type"));
                BOOL internalBattery = YES;
                if (transport && CFGetTypeID(transport) == CFStringGetTypeID()) {
                    internalBattery = CFStringCompare(transport, CFSTR("Internal"), 1) == kCFCompareEqualTo;
                }
                if (!internalBattery) continue;
                CFNumberRef cap = CFDictionaryGetValue(desc, CFSTR("Current Capacity"));
                CFNumberRef max = CFDictionaryGetValue(desc, CFSTR("Max Capacity"));
                if (cap && max && CFGetTypeID(cap) == CFNumberGetTypeID() && CFGetTypeID(max) == CFNumberGetTypeID()) {
                    int c = 0, m = 100;
                    CFNumberGetValue(cap, kCFNumberIntType, &c);
                    CFNumberGetValue(max, kCFNumberIntType, &m);
                    if (m > 0) {
                        s.batteryLevel = MAX(0.0, MIN(1.0, (CGFloat)c / (CGFloat)m));
                        got = YES;
                    }
                }
                CFBooleanRef charging = CFDictionaryGetValue(desc, CFSTR("Is Charging"));
                if (charging && CFGetTypeID(charging) == CFBooleanGetTypeID()) {
                    s.charging = CFBooleanGetValue(charging);
                }
                CFBooleanRef charged = CFDictionaryGetValue(desc, CFSTR("Is Charged"));
                if (charged && CFGetTypeID(charged) == CFBooleanGetTypeID()) {
                    s.fullyCharged = CFBooleanGetValue(charged);
                }
                CFNumberRef ttf = CFDictionaryGetValue(desc, CFSTR("Time to Full Charge"));
                if (ttf && CFGetTypeID(ttf) == CFNumberGetTypeID()) {
                    int t = -1;
                    CFNumberGetValue(ttf, kCFNumberIntType, &t);
                    s.minutesToFull = t > 0 ? t : 0;
                }
                break;
            }
            CFRelease(list);
        }
        CFRelease(blob);
    }
    if (!got) {
        UIDevice *dev = UIDevice.currentDevice;
        dev.batteryMonitoringEnabled = YES;
        s.batteryLevel = dev.batteryLevel >= 0 ? dev.batteryLevel : 0.0;
        s.charging = (dev.batteryState == UIDeviceBatteryStateCharging || dev.batteryState == UIDeviceBatteryStateFull);
    }
    s.lowPower = NSProcessInfo.processInfo.isLowPowerModeEnabled;
}

static id DuoSharedWiFiManager(void) {
    Class cls = NSClassFromString(@"SBWiFiManager");
    if (!cls) return nil;
    id (*msgSend0)(id, SEL) = (id (*)(id, SEL))objc_msgSend;
    if ([cls respondsToSelector:@selector(sharedInstance)]) {
        return msgSend0((id)cls, @selector(sharedInstance));
    }
    return nil;
}

static id DuoKVC(id obj, NSString *key) {
    if (!obj) return nil;
    @try {
        return [obj valueForKey:key];
    } @catch (__unused NSException *e) {
        return nil;
    }
}

- (void)readNetwork {
    DuoState *s = self.state;
    s.signalBars = 0;
    s.wifiConnected = NO;
    s.wifiBars = 0;
    s.airplaneMode = NO;
    s.noService = NO;
    s.networkTypeText = @"";

    // Airplane mode.
    Class rpClass = NSClassFromString(@"RadiosPreferences");
    if (rpClass) {
        @try {
            id rp = [[rpClass alloc] init];
            id am = DuoKVC(rp, @"airplaneMode");
            if ([am isKindOfClass:[NSNumber class]]) s.airplaneMode = [am boolValue];
        } @catch (__unused NSException *e) {
        }
    }

    // Wi-Fi.
    id wifiMgr = DuoSharedWiFiManager();
    if (wifiMgr) {
        id assoc = DuoKVC(wifiMgr, @"isAssociated");
        if ([assoc isKindOfClass:[NSNumber class]]) s.wifiConnected = [assoc boolValue];
        id wb = DuoKVC(wifiMgr, @"wiFiStrengthBars");
        if (!wb) wb = DuoKVC(wifiMgr, @"wifiStrengthBars");
        if (!wb) wb = DuoKVC(wifiMgr, @"signalStrengthBars");
        if ([wb isKindOfClass:[NSNumber class]]) {
            s.wifiBars = MAX(0, MIN(3, [wb intValue]));
            if (!assoc && s.wifiBars > 0) s.wifiConnected = YES;
        }
    }

    // Cellular.
    static CTTelephonyNetworkInfo *netInfo;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        @try {
            netInfo = [[CTTelephonyNetworkInfo alloc] init];
        } @catch (__unused NSException *e) {
        }
    });
    NSString *rat = nil;
    if (netInfo) {
        @try {
            rat = netInfo.currentRadioAccessTechnology;
        } @catch (__unused NSException *e) {
        }
    }
    NSString *text = @"";
    if ([rat isEqualToString:CTRadioAccessTechnologyNR] || [rat isEqualToString:CTRadioAccessTechnologyNRNSA]) {
        text = @"5G";
    } else if ([rat isEqualToString:CTRadioAccessTechnologyLTE]) {
        text = @"4G";
    } else if ([rat isEqualToString:CTRadioAccessTechnologyWCDMA] ||
               [rat isEqualToString:CTRadioAccessTechnologyHSDPA] ||
               [rat isEqualToString:CTRadioAccessTechnologyHSUPA] ||
               [rat isEqualToString:CTRadioAccessTechnologyCDMAEVDORev0] ||
               [rat isEqualToString:CTRadioAccessTechnologyCDMAEVDORevA] ||
               [rat isEqualToString:CTRadioAccessTechnologyCDMAEVDORevB] ||
               [rat isEqualToString:CTRadioAccessTechnologyeHRPD]) {
        text = @"3G";
    } else if ([rat isEqualToString:CTRadioAccessTechnologyEdge] ||
               [rat isEqualToString:CTRadioAccessTechnologyGPRS] ||
               [rat isEqualToString:CTRadioAccessTechnologyCDMA1x]) {
        text = @"E";
    } else if ([rat isEqualToString:@"CTRadioAccessTechnologyGSM"] ||
               [rat isEqualToString:@"CTRadioAccessTechnologyTDSCDMA"]) {
        text = @"G";
    }
    s.networkTypeText = text;

    if (!s.airplaneMode) {
        typedef int (*CTGetSignalStrengthFn)(void);
        CTGetSignalStrengthFn fn = (CTGetSignalStrengthFn)dlsym(RTLD_DEFAULT, "CTGetSignalStrength");
        if (fn) {
            int raw = 0;
            @try {
                raw = fn();
            } @catch (__unused NSException *e) {
                raw = 0;
            }
            if (raw <= 0) s.signalBars = 0;
            else if (raw >= 5) s.signalBars = 4;
            else s.signalBars = (int)lround((double)raw * 4.0 / 5.0);
        }
        if (rat == nil) {
            s.noService = YES;
            if (s.signalBars > 0) s.signalBars = 0;
        }
    }

    // VPN (best effort; NetworkExtension may be unavailable in SpringBoard).
    s.vpnConnected = NO;
    Class neClass = objc_getClass("NEVPNManager");
    if (!neClass) {
        dlopen("/System/Library/Frameworks/NetworkExtension.framework/NetworkExtension", RTLD_LAZY);
        neClass = objc_getClass("NEVPNManager");
    }
    if (neClass) {
        @try {
            id (*msgSend0)(id, SEL) = (id (*)(id, SEL))objc_msgSend;
            if ([neClass respondsToSelector:@selector(sharedManager)]) {
                id mgr = msgSend0((id)neClass, @selector(sharedManager));
                id conn = DuoKVC(mgr, @"connection");
                id status = DuoKVC(conn, @"status");
                if ([status isKindOfClass:[NSNumber class]]) {
                    s.vpnConnected = ([status integerValue] == 3); // NEVPNStatusConnected
                }
            }
        } @catch (__unused NSException *e) {
        }
    }
}

#pragma mark Tick

- (void)tick {
    DuoConfig *cfg = [DuoConfig shared];
    if (!cfg.enabled) {
        if (self.window) {
            self.window.hidden = YES;
            [self restoreNativeViews];
            self.window = nil;
            self.ringView = nil;
        }
        return;
    }
    [self ensureWindow];
    [self readBattery];
    [self readNetwork];

    // Re-scan for status bar views.
    [self scanNativeViewsIfNeeded];

    // Handle reveal timing.
    if (self.expanded && CACurrentMediaTime() >= self.expandUntil) {
        self.expanded = NO;
        [self adjustVisibility];
        [self setRingAlpha:1.0 animated:YES];
    }

    // Position the ring over the right-side status bar cluster.
    NSArray<UIView *> *views = self.nativeViews.allObjects;
    CGRect unionRect = CGRectNull;
    for (UIView *v in views) {
        if (v.window == nil) continue;
        CGRect r = [self screenRectForView:v];
        if (r.size.width <= 0 || r.size.height <= 0) continue;
        unionRect = CGRectIsNull(unionRect) ? r : CGRectUnion(unionRect, r);
    }
    UIWindowScene *scene = [self activeScene];
    self.state.systemTint = DuoTintForScene(scene);
    CGRect screen = scene ? scene.coordinateSpace.bounds : UIScreen.mainScreen.bounds;
    CGFloat side = [self designSideForConfig:cfg];
    CGPoint center;
    if (!CGRectIsNull(unionRect) && unionRect.size.width > 4) {
        center = CGPointMake(CGRectGetMidX(unionRect), CGRectGetMidY(unionRect));
        if (center.x < screen.size.width * 0.5) {
            // Something odd on the left side; prefer the right status area.
            center.x = screen.size.width - 44.0;
        }
    } else {
        CGFloat statusH = 54.0;
        if (scene.statusBarManager) {
            CGFloat h = scene.statusBarManager.statusBarFrame.size.height;
            if (h > 8 && h < 120) statusH = h;
        }
        center = CGPointMake(screen.size.width - 44.0, statusH * 0.5);
    }
    center.x += cfg.offsetX;
    center.y += cfg.offsetY;
    CGRect frame = CGRectMake(center.x - side / 2.0, center.y - side / 2.0, side, side);
    if (self.ringView) {
        self.ringView.frame = CGRectMake(10, 10, side, side);
    }
    if (self.window && !CGRectEqualToRect(self.window.frame, CGRectInset(frame, -10, -10))) {
        self.window.frame = CGRectInset(frame, -10, -10);
        [self.window bringSubviewToFront:self.ringView];
    }

    // Re-apply native hiding whenever collapsed so system layouts cannot undo it.
    if (!self.expanded) {
        for (UIView *v in views) {
            if (v.window == nil) continue;
            if (fabs(v.alpha) > 0.01) v.alpha = 0.0;
        }
    }

    [self setNeedsRefresh];
}

@end

#pragma mark - Tap-to-top block

static void (*OriginalApplicationSendEvent)(id, SEL, UIEvent *);
static BOOL DuoShouldBlockStatusBarTap(void) {
    return [DuoConfig shared].enabled && [DuoConfig shared].blockStatusBarTapToTop;
}

static void HookedApplicationSendEvent(UIApplication *self, SEL _cmd, UIEvent *event) {
    if (event.type == UIEventTypeTouches && DuoShouldBlockStatusBarTap()) {
        NSSet *touches = [event allTouches];
        for (UITouch *t in touches) {
            CGPoint loc = [t locationInView:nil];
            CGFloat screenW = UIScreen.mainScreen.bounds.size.width;
            if (loc.x > screenW - 140.0 && loc.y < 60.0) {
                // Swallow only the status bar tap region on the right side.
                return;
            }
        }
    }
    OriginalApplicationSendEvent(self, _cmd, event);
}

static void (*OriginalDidFinishLaunching)(id, SEL, id);

static void HookedDidFinishLaunching(id self, SEL _cmd, id application) {
    if (OriginalDidFinishLaunching) OriginalDidFinishLaunching(self, _cmd, application);
    os_log(TweakLog(), "ApelinHooked DuoStatus -[SpringBoard applicationDidFinishLaunching:]");
    [[DuoController shared] start];
}

__attribute__((constructor)) static void TweakInitialize(void) {
    os_log(TweakLog(), "ApelinLoaded %{public}s in %{public}s", APELIN_BUILD_ID, getprogname());

    Class springBoard = objc_getClass("SpringBoard");
    if (springBoard == Nil) {
        // Still allow the tweak to run if SpringBoard class lookup fails.
        dispatch_async(dispatch_get_main_queue(), ^{
            [[DuoController shared] start];
        });
        return;
    }
    MSHookMessageEx(springBoard, @selector(applicationDidFinishLaunching:), (IMP)HookedDidFinishLaunching, (IMP *)&OriginalDidFinishLaunching);

    // Best-effort tap-to-top blocking.
    Class appClass = objc_getClass("UIApplication");
    if (appClass) {
        MSHookMessageEx(appClass, @selector(sendEvent:), (IMP)HookedApplicationSendEvent, (IMP *)&OriginalApplicationSendEvent);
    }

    dispatch_async(dispatch_get_main_queue(), ^{
        [[DuoController shared] start];
    });
}
