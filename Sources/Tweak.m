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
@property (nonatomic, assign) CGFloat transitionDuration;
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
    self.transitionDuration = DuoFloat(@"transitionDuration", 1.24);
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
@property (nonatomic, assign) int signalBars;            // 0..4, native top SIM
@property (nonatomic, assign) int secondarySignalBars;   // 0..4, native bottom SIM
@property (nonatomic, assign) BOOL hasSecondaryCellular;
@property (nonatomic, assign) BOOL secondaryNoService;
@property (nonatomic, assign) BOOL wifiConnected;
@property (nonatomic, assign) int wifiBars;              // 0..3
@property (nonatomic, assign) BOOL airplaneMode;
@property (nonatomic, assign) BOOL vpnConnected;
@property (nonatomic, assign) BOOL noService;
@property (nonatomic, copy) NSString *networkTypeText;
@property (nonatomic, assign) int minutesToFull;
@property (nonatomic, strong) UIColor *systemTint;
// Native targets used by the morphing transition, in DuoRingView coordinates.
@property (nonatomic, assign) CGRect nativeBatteryRect;
@property (nonatomic, assign) CGRect nativeSignalRect;
@property (nonatomic, assign) CGRect nativeSignalTopRect;
@property (nonatomic, assign) CGRect nativeSignalBottomRect;
@property (nonatomic, assign) CGRect nativeWifiRect;
@property (nonatomic, assign) CGRect nativeNetworkRect;
@end

@implementation DuoState
@end

#pragma mark - Ring view

@interface DuoRingView : UIView
@property (nonatomic, strong) DuoState *state;
@property (nonatomic, strong) DuoConfig *config;
@property (nonatomic, assign) CGFloat topInset;
@property (nonatomic, assign) CGFloat bottomInset;
@property (nonatomic, assign) CGFloat revealProgress; // 0 = collapsed ring, 1 = native status bar
@end

static CGFloat DuoClamp01(CGFloat v) {
    return v < 0 ? 0 : (v > 1 ? 1 : v);
}
static CGFloat DuoSmooth(CGFloat a, CGFloat b, CGFloat x) {
    if (b <= a) return x >= b ? 1.0 : 0.0;
    CGFloat t = DuoClamp01((x - a) / (b - a));
    return t * t * (3.0 - 2.0 * t);
}
static CGFloat DuoLerp(CGFloat a, CGFloat b, CGFloat t) {
    return a + (b - a) * t;
}
static UIColor *DuoColorAlpha(UIColor *color, CGFloat factor) {
    factor = DuoClamp01(factor);
    CGFloat r = 0, g = 0, b = 0, a = 1;
    if ([color getRed:&r green:&g blue:&b alpha:&a])
        return [UIColor colorWithRed:r green:g blue:b alpha:a * factor];
    return [color colorWithAlphaComponent:factor];
}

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
    UIColor *col = [color colorWithAlphaComponent:alpha];
    [col setStroke];
    [col setFill];
    CGFloat radii[3] = {side * 0.27, side * 0.43, side * 0.59};
    for (int i = 0; i < 3; i++) {
        UIBezierPath *p = [UIBezierPath bezierPathWithArcCenter:base radius:radii[i] startAngle:-135.0 * M_PI / 180.0 endAngle:-45.0 * M_PI / 180.0 clockwise:YES];
        p.lineWidth = MAX(1.1, side * 0.095);
        p.lineCapStyle = kCGLineCapRound;
        [p stroke];
    }
    UIBezierPath *dot = [UIBezierPath bezierPathWithArcCenter:base radius:MAX(0.85, side * 0.075) startAngle:0 endAngle:2 * M_PI clockwise:YES];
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

- (void)playFormationSweep {
    DuoState *s = self.state;
    DuoConfig *cfg = self.config;
    if (!s || !cfg) return;
    for (CALayer *l in self.layer.sublayers.copy)
        if ([l.name isEqualToString:@"duoSweep"]) [l removeFromSuperlayer];
    CGFloat side = MIN(self.bounds.size.width, MAX(1.0, self.bounds.size.height - self.topInset - self.bottomInset));
    CGFloat scale = MAX(0.5, cfg.indicatorSize);
    CGPoint center = CGPointMake(CGRectGetMidX(self.bounds), self.topInset + side * 0.5 - side * 0.04);
    CGFloat lineW = MAX(0.8, cfg.lineWidth * scale * 0.72);
    lineW = MIN(lineW, side * 0.14);
    CGFloat radius = side * 0.5 - lineW / 2.0 - side * 0.10;
    UIColor *tint = s.systemTint ? s.systemTint : DuoDefaultTint();
    UIColor *col = cfg.enableCustomColors && cfg.customRingProgressColor ? cfg.customRingProgressColor : tint;
    CAShapeLayer *sweep = [CAShapeLayer layer];
    sweep.name = @"duoSweep";
    sweep.frame = self.bounds;
    sweep.fillColor = UIColor.clearColor.CGColor;
    sweep.strokeColor = col.CGColor;
    sweep.lineWidth = lineW;
    sweep.lineCap = kCALineCapRound;
    sweep.path = [UIBezierPath bezierPathWithArcCenter:center radius:radius startAngle:-M_PI_2 endAngle:M_PI * 1.5 clockwise:YES].CGPath;
    sweep.strokeEnd = 0;
    [self.layer addSublayer:sweep];
    CABasicAnimation *draw = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
    draw.fromValue = @0.0;
    draw.toValue = @1.0;
    draw.duration = 0.85;
    draw.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    draw.fillMode = kCAFillModeForwards;
    draw.removedOnCompletion = NO;
    [sweep addAnimation:draw forKey:@"draw"];
    CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
    fade.fromValue = @1.0;
    fade.toValue = @0.0;
    fade.beginTime = CACurrentMediaTime() + 0.55;
    fade.duration = 0.55;
    fade.fillMode = kCAFillModeBoth;
    fade.removedOnCompletion = NO;
    [sweep addAnimation:fade forKey:@"fade"];
    __weak CAShapeLayer *weakSweep = sweep;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSweep removeFromSuperlayer];
    });
}

- (void)drawRect:(CGRect)rect {
    (void)rect;
    DuoState *s = self.state;
    DuoConfig *cfg = self.config;
    if (!s || !cfg) return;

    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;

    CGFloat p = DuoClamp01(self.revealProgress);
    // Entrance timeline: e = 0 is the native status bar, e = 1 the final ring.
    // The change runs in three clear beats: the signal / Wi-Fi / battery icons
    // change into their simple forms, then the dots and the Wi-Fi fan travel to
    // their places on the ring, then the battery line swells into the ring that
    // encloses them.
    CGFloat e = 1.0 - p;
    // Beat 1: the native glyphs turn into their simple counterparts in place.
    CGFloat tIcons = DuoSmooth(0.00, 0.28, e);
    // Beat 2: those counterparts travel to their places on the ring.
    CGFloat tMove  = DuoSmooth(0.24, 0.62, e);
    // Beat 3: the battery bar swells into the ring that encloses them.
    CGFloat tRing  = DuoSmooth(0.40, 0.82, e);
    // The percentage first appears inside the native battery, where its own
    // number is, and then rides up to the top rim of the ring.
    CGFloat tText  = DuoSmooth(0.05, 0.32, e);
    CGFloat tNumMove = DuoSmooth(0.28, 0.86, e);
    CGFloat side = MIN(self.bounds.size.width, MAX(1.0, self.bounds.size.height - self.topInset - self.bottomInset));
    CGFloat scale = MAX(0.5, cfg.indicatorSize);
    CGPoint center = CGPointMake(CGRectGetMidX(self.bounds), self.topInset + side * 0.5 - side * 0.04);

    // Keep the established ring geometry; signal dots straddle its bottom rim.
    CGFloat lineW = MAX(0.8, cfg.lineWidth * scale * 0.72);
    lineW = MIN(lineW, side * 0.14);
    CGFloat radius = side * 0.5 - lineW / 2.0 - side * 0.10;

    CGRect batteryTarget = s.nativeBatteryRect;
    BOOL hasBatteryTarget = !CGRectIsNull(batteryTarget) && batteryTarget.size.width > 1.0 && batteryTarget.size.height > 1.0;
    CGPoint batteryCenter = hasBatteryTarget ? CGPointMake(CGRectGetMidX(batteryTarget), CGRectGetMidY(batteryTarget)) : center;
    // The ring swells out of the battery's spot into the full circle.
    CGFloat ringAlpha = tRing;
    CGPoint ringCenter = CGPointMake(DuoLerp(batteryCenter.x, center.x, tRing), DuoLerp(batteryCenter.y, center.y, tRing));
    CGFloat startRadius = hasBatteryTarget ? MAX(1.2, MIN(batteryTarget.size.width, batteryTarget.size.height) * 0.45) : MAX(1.0, radius * 0.12);
    CGFloat ringRadius = DuoLerp(startRadius, radius, tRing);
    CGFloat ringW = lineW * DuoLerp(0.55, 1.0, tRing);
    CGFloat span = 360.0 * tRing;

    // Colors.
    UIColor *tint = s.systemTint ? s.systemTint : DuoDefaultTint();
    UIColor *ringTrack = cfg.enableCustomColors && cfg.customRingTrackColor ? cfg.customRingTrackColor : [tint colorWithAlphaComponent:0.28];
    UIColor *progress = cfg.enableCustomColors && cfg.customRingProgressColor ? cfg.customRingProgressColor : tint;
    UIColor *signalColor = cfg.enableCustomColors && cfg.customSignalColor ? cfg.customSignalColor : tint;
    UIColor *wifiColor = cfg.enableCustomColors && cfg.customWifiColor ? cfg.customWifiColor : tint;
    UIColor *boltColor = cfg.enableCustomColors && cfg.customBoltColor ? cfg.customBoltColor : tint;

    // The number straddles the top rim. Cut the stroke away instead of painting
    // an opaque background over it: this stays correct on translucent backdrops.
    CGFloat inner = MAX(4.0, radius * 2.0 - lineW * 1.8);
    NSString *small = nil;
    if (s.charging && cfg.showChargingTime && s.minutesToFull > 0) {
        int m = s.minutesToFull;
        small = m >= 60 ? [NSString stringWithFormat:@"%dh%d", m / 60, m % 60] : [NSString stringWithFormat:@"%dm", m];
    } else if (cfg.showBatteryPercent) {
        small = [NSString stringWithFormat:@"%d", (int)lround(s.batteryLevel * 100.0)];
    }
    CGFloat textAlpha = tText;
    CGRect textRect = CGRectZero;
    NSDictionary *textAttrs = nil;
    if (small.length) {
        CGFloat finalFontSize = MAX(3.5, inner * MAX(0.25, cfg.batteryPercentSize) * 0.42);
        // Same number, same spot at first: the digits that sat inside the native
        // battery become the ring's number, then climb onto the top rim.
        CGFloat startFontSize = hasBatteryTarget ? MAX(3.0, batteryTarget.size.height * 0.55) : finalFontSize;
        CGFloat fontSize = DuoLerp(startFontSize, finalFontSize, tNumMove);
        UIFont *font = [UIFont systemFontOfSize:fontSize weight:UIFontWeightBold];
        UIColor *textColor = DuoColorAlpha(tint, textAlpha);
        textAttrs = @{NSFontAttributeName:font, NSForegroundColorAttributeName:textColor};
        CGSize size = [small sizeWithAttributes:textAttrs];
        if (size.width > inner * 0.95) {
            font = [UIFont systemFontOfSize:MAX(3.0, fontSize * inner * 0.95 / size.width) weight:UIFontWeightBold];
            textAttrs = @{NSFontAttributeName:font, NSForegroundColorAttributeName:textColor};
            size = [small sizeWithAttributes:textAttrs];
        }
        CGPoint numEnd = CGPointMake(ringCenter.x, ringCenter.y - ringRadius);
        CGPoint numStart = hasBatteryTarget ? batteryCenter : numEnd;
        CGFloat nx = DuoLerp(numStart.x, numEnd.x, tNumMove);
        CGFloat ny = DuoLerp(numStart.y, numEnd.y, tNumMove);
        textRect = CGRectMake(nx - size.width / 2, ny - size.height / 2, size.width, size.height);
    }
    // Center the entire SIM block on the bottom stroke, just as the percentage
    // is centered on the top stroke. Clip a transparent opening around both rows.
    CGFloat dotR = MAX(0.85, side * 0.043);
    CGFloat gap = dotR * 2.8;
    int rows = s.hasSecondaryCellular ? 2 : 1;
    CGFloat rowSpacing = dotR * 2.8;
    CGFloat dotsY = center.y + radius - MAX(0.8, side * 0.045) - 1.0 - (rows - 1) * rowSpacing / 2.0;
    CGRect signalRect = CGRectMake(center.x - 1.5 * gap - dotR, dotsY - dotR,
                                   3 * gap + 2 * dotR, (rows - 1) * rowSpacing + 2 * dotR);
    CGContextSaveGState(ctx);
    if (small.length && textAlpha > 0.01) {
        CGContextAddRect(ctx, self.bounds);
        CGContextAddRect(ctx, CGRectInset(textRect, -MAX(1.5, ringW * 0.65), -ringW / 2));
        CGContextEOClip(ctx);
    }
    if (tIcons > 0.01) {
        CGRect gapRect;
        if (s.airplaneMode) {
            // The plane is drawn from an emoji whose glyph box runs taller than
            // the dot rows, so open a slot that fits it rather than letting the
            // stroke show through the glyph.
            CGFloat iconH = MAX(signalRect.size.height, MAX(dotR * 3.0, side * 0.18) * 1.35);
            CGFloat halfH = iconH * 0.5 + MAX(0.6, lineW * 0.5);
            CGFloat halfW = signalRect.size.width * 0.5 + MAX(1.0, lineW * 0.6);
            gapRect = CGRectMake(CGRectGetMidX(signalRect) - halfW, CGRectGetMidY(signalRect) - halfH, halfW * 2.0, halfH * 2.0);
        } else {
            gapRect = CGRectInset(signalRect, -MAX(1.0, lineW * 0.5), -MAX(0.6, lineW * 0.35));
        }
        CGContextAddRect(ctx, self.bounds);
        CGContextAddRect(ctx, gapRect);
        CGContextEOClip(ctx);
    }
    if (ringAlpha > 0.01 && span > 0.5) {
        CGFloat startDeg = -90.0;
        CGFloat endDeg = startDeg + span;
        [self drawArcCenter:ringCenter radius:ringRadius from:startDeg to:endDeg color:DuoColorAlpha(ringTrack, ringAlpha) width:ringW];
        // Battery progress ring (starting at top, clockwise).
        CGFloat progressFraction = MAX(0.0, MIN(1.0, s.batteryLevel));
        if (s.charging && progressFraction <= 0.0) progressFraction = 0.01;
        if (progressFraction > 0.0) {
            [self drawArcCenter:ringCenter radius:ringRadius from:startDeg to:startDeg + span * progressFraction color:DuoColorAlpha(progress, ringAlpha) width:ringW];
        }
    }
    CGContextRestoreGState(ctx);

    // The battery starts as a straight horizontal bar with its charge as the
    // filled length, then fades out as the ring swells from the same spot.
    // The bar only grows once the number has left the battery's spot.
    CGFloat lineAlpha = DuoSmooth(0.12, 0.45, tNumMove) * (1.0 - DuoSmooth(0.20, 0.70, tRing));
    if (lineAlpha > 0.01) {
        CGFloat lineHalf = hasBatteryTarget ? MAX(5.0, batteryTarget.size.width * 0.5) : MAX(5.0, side * 0.26);
        CGFloat y = batteryCenter.y;
        CGFloat lw = MAX(1.4, lineW * 1.05);
        UIBezierPath *bar = [UIBezierPath bezierPath];
        [bar moveToPoint:CGPointMake(batteryCenter.x - lineHalf, y)];
        [bar addLineToPoint:CGPointMake(batteryCenter.x + lineHalf, y)];
        bar.lineWidth = lw;
        bar.lineCapStyle = kCGLineCapRound;
        [DuoColorAlpha(ringTrack, lineAlpha) setStroke];
        [bar stroke];
        CGFloat frac = MAX(0.0, MIN(1.0, s.batteryLevel));
        if (s.charging && frac <= 0.0) frac = 0.01;
        if (frac > 0.0) {
            UIBezierPath *fill = [UIBezierPath bezierPath];
            [fill moveToPoint:CGPointMake(batteryCenter.x - lineHalf, y)];
            [fill addLineToPoint:CGPointMake(batteryCenter.x - lineHalf + 2 * lineHalf * frac, y)];
            fill.lineWidth = lw;
            fill.lineCapStyle = kCGLineCapRound;
            [DuoColorAlpha(progress, lineAlpha) setStroke];
            [fill stroke];
        }
    }

    // Signal dots: four per row (eight for a dual-SIM device). In airplane mode
    // a single plane replaces them; otherwise each dot starts on its native bar
    // and travels to the ring's bottom rim.
    if (tIcons > 0.005) {
        if (s.airplaneMode) {
            CGFloat blockW = 3 * gap + 2 * dotR;
            CGFloat blockH = MAX(dotR * 3.0, side * 0.18);
            CGPoint planeC = CGPointMake(center.x, dotsY + (rows - 1) * rowSpacing * 0.5);
            [self drawText:@"✈" atCenter:planeC maxWidth:blockW maxHeight:blockH color:DuoColorAlpha(signalColor, tIcons) weight:UIFontWeightSemibold];
        } else {
            for (int row = 0; row < rows; row++) {
                BOOL noService = row == 0 ? s.noService : s.secondaryNoService;
                int bars = row == 0 ? s.signalBars : s.secondarySignalBars;
                int lit = noService ? 0 : MAX(0, MIN(4, bars));
                CGRect rowRect = row == 0 ? s.nativeSignalTopRect : s.nativeSignalBottomRect;
                if (CGRectIsNull(rowRect) || rowRect.size.width < 1.0 || rowRect.size.height < 1.0) rowRect = s.nativeSignalRect;
                BOOL hasTarget = !CGRectIsNull(rowRect) && rowRect.size.width > 0.5 && rowRect.size.height > 0.5;
                CGFloat targetDotR = hasTarget ? MAX(0.55, MIN(dotR * 2.0, rowRect.size.height * 0.20)) : dotR;
                for (int i = 0; i < 4; i++) {
                    CGPoint ringPoint = CGPointMake(center.x + (i - 1.5) * gap, dotsY + row * rowSpacing);
                    CGPoint point = ringPoint;
                    CGFloat rNow = dotR;
                    if (hasTarget) {
                        CGFloat tx = CGRectGetMinX(rowRect) + CGRectGetWidth(rowRect) * (i + 0.5) / 4.0;
                        CGFloat ty = CGRectGetMidY(rowRect);
                        point = CGPointMake(DuoLerp(tx, ringPoint.x, tMove), DuoLerp(ty, ringPoint.y, tMove));
                        rNow = DuoLerp(targetDotR, dotR, tMove);
                    }
                    UIBezierPath *dot = [UIBezierPath bezierPathWithArcCenter:point radius:rNow startAngle:0 endAngle:2 * M_PI clockwise:YES];
                    UIColor *color = i < lit ? DuoColorAlpha(signalColor, tIcons) : DuoColorAlpha(tint, tIcons * 0.25);
                    [color setFill];
                    [dot fill];
                }
            }
        }
    }

    // In-ring Wi-Fi / network icon. It starts at the native item and settles in
    // the middle of the ring. In airplane mode the centre shows Wi-Fi only, or
    // nothing when there is no Wi-Fi.
    CGRect symbolTarget = CGRectNull;
    if (s.charging && cfg.showChargingBolt) symbolTarget = batteryTarget;
    else if (s.wifiConnected) symbolTarget = s.nativeWifiRect;
    else if (!s.airplaneMode && s.networkTypeText.length) symbolTarget = s.nativeNetworkRect;
    if (CGRectIsNull(symbolTarget) || symbolTarget.size.width < 0.5 || symbolTarget.size.height < 0.5) symbolTarget = s.nativeNetworkRect;
    BOOL hasSymbolTarget = !CGRectIsNull(symbolTarget) && symbolTarget.size.width > 0.5 && symbolTarget.size.height > 0.5;
    CGPoint symTargetCenter = hasSymbolTarget ? CGPointMake(CGRectGetMidX(symbolTarget), CGRectGetMidY(symbolTarget)) : center;
    CGPoint symbolCenter = CGPointMake(DuoLerp(symTargetCenter.x, center.x, tMove),
                                       DuoLerp(symTargetCenter.y, center.y, tMove));
    CGFloat symAlpha = tIcons;
    CGFloat symInner = MAX(2.0, inner);
    // Each symbol starts at the size of the native glyph it replaces, so beat 1
    // reads as the same icon turning into its simple form, not a swap.
    CGFloat symStartSide = hasSymbolTarget ? MAX(2.0, MIN(symbolTarget.size.width, symbolTarget.size.height)) : symInner * 0.5;
    CGFloat fanSide = DuoLerp(symStartSide, symInner * 0.64, tMove);
    CGFloat boltSide = DuoLerp(MAX(3.0, symbolTarget.size.height * 0.8), symInner * 0.52, tMove);
    CGFloat netTextH = DuoLerp(MAX(3.0, symbolTarget.size.height), symInner * 0.46, tMove);

    if (symAlpha > 0.005) {
        if (s.charging && cfg.showChargingBolt) {
            [self drawBoltAt:CGPointMake(symbolCenter.x, symbolCenter.y - symInner * 0.12) side:boltSide color:DuoColorAlpha(boltColor, symAlpha)];
            if (s.wifiConnected) {
                [self drawWifiFanCenter:CGPointMake(symbolCenter.x, symbolCenter.y + symInner * 0.23) maxSide:MIN(fanSide, symInner * 0.30) color:wifiColor alpha:0.95 * symAlpha];
            } else if (!s.airplaneMode && s.networkTypeText.length) {
                [self drawText:s.networkTypeText atCenter:CGPointMake(symbolCenter.x, symbolCenter.y + symInner * 0.24) maxWidth:symInner * 0.9 maxHeight:MIN(netTextH, symInner * 0.28) color:DuoColorAlpha(wifiColor, symAlpha) weight:UIFontWeightHeavy];
            }
        } else if (s.wifiConnected) {
            [self drawWifiFanCenter:symbolCenter maxSide:fanSide color:wifiColor alpha:0.95 * symAlpha];
        } else if (!s.airplaneMode && s.networkTypeText.length) {
            [self drawText:s.networkTypeText atCenter:symbolCenter maxWidth:symInner * 0.9 maxHeight:netTextH color:DuoColorAlpha(wifiColor, symAlpha) weight:UIFontWeightHeavy];
        }
    }
    if (small.length && textAlpha > 0.005) [small drawInRect:textRect withAttributes:textAttrs];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self setNeedsDisplay];
}
@end

#import "DuoRuntime.inc"

