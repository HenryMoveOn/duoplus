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
@property (nonatomic, assign) CGFloat topInset;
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

    CGFloat side = MIN(self.bounds.size.width, MAX(1.0, self.bounds.size.height - self.topInset));
    CGFloat scale = MAX(0.5, cfg.indicatorSize);
    CGPoint center = CGPointMake(CGRectGetMidX(self.bounds), self.topInset + side * 0.5 - side * 0.04);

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
        progress = tint;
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
        CGFloat gap = MAX(1.5, lineW * 0.7);
        CGFloat y = center.y - radius - lineW / 2.0 - gap - ts.height / 2.0;
        [small drawInRect:CGRectMake(center.x - ts.width / 2.0, y - ts.height / 2.0, ts.width, ts.height) withAttributes:attrs];
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self setNeedsDisplay];
}
@end

#import "DuoRuntime.inc"

