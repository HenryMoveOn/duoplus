// Included after the configuration and drawing classes in Tweak.m.
// Each status bar owns its replacement. No global window or screen coordinates.
static char DuoAttachmentKey, DuoNativeAlphaKey;
static BOOL DuoRuntimeReady;
static NSHashTable<UIView *> *DuoBars;

static id DuoValue(id obj, NSString *key) {
    if (!obj) return nil;
    @try { return [obj valueForKey:key]; }
    @catch (__unused NSException *e) { return nil; }
}
static int DuoBarsForEntry(id entry) {
    if (![DuoValue(entry, @"enabled") boolValue]) return 0;
    NSNumber *bars = DuoValue(entry, @"displayValue") ?: DuoValue(entry, @"integerValue");
    return MAX(0, MIN(4, bars.intValue));
}
static BOOL DuoIsNamed(id object, NSArray<NSString *> *names) {
    if (!object) return NO;
    for (NSString *name in names) {
        Class cls = NSClassFromString(name);
        if (cls && [object isKindOfClass:cls]) return YES;
    }
    return NO;
}
static BOOL DuoIsBatteryItem(id item) {
    return DuoIsNamed(item, @[@"_UIStatusBarBatteryItem", @"STUIStatusBarBatteryItem"]);
}
static BOOL DuoIsCellularItem(id item) {
    return DuoIsNamed(item, @[@"_UIStatusBarCellularItem", @"STUIStatusBarCellularItem"]);
}
static BOOL DuoIsWifiItem(id item) {
    return DuoIsNamed(item, @[@"_UIStatusBarWifiItem", @"STUIStatusBarWifiItem"]);
}
static BOOL DuoReplacesItem(id item) {
    return DuoIsBatteryItem(item) || DuoIsCellularItem(item) || DuoIsWifiItem(item);
}
static NSArray *DuoDisplayItems(UIView *bar) {
    id items = DuoValue(bar, @"items");
    if (![items isKindOfClass:NSDictionary.class]) return @[];
    NSMutableArray *result = [NSMutableArray array];
    for (id item in [items allValues]) {
        if (!DuoReplacesItem(item)) continue;
        id displays = DuoValue(item, @"displayItems");
        if ([displays isKindOfClass:NSDictionary.class]) [result addObjectsFromArray:[displays allValues]];
    }
    return result;
}

static BOOL DuoCCControllerPresenting(void) {
    Class cc = NSClassFromString(@"SBControlCenterController");
    if (!cc) return NO;
    id shared = nil;
    SEL sharedSel = NSSelectorFromString(@"sharedInstance");
    if ([cc respondsToSelector:sharedSel]) shared = ((id (*)(id, SEL))objc_msgSend)(cc, sharedSel);
    for (NSString *name in @[@"isPresenting", @"_isPresenting", @"isPresented", @"_isPresented"]) {
        SEL s = NSSelectorFromString(name);
        if (shared && [shared respondsToSelector:s] && ((BOOL (*)(id, SEL))objc_msgSend)(shared, s)) return YES;
    }
    return NO;
}
static BOOL DuoCCWindowVisible(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (w.isHidden || w.alpha < 0.05 || !w.windowScene) continue;
            if (w.bounds.size.width < 200 || w.bounds.size.height < 200) continue;
            if ([NSStringFromClass(w.class) rangeOfString:@"ControlCenter" options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
        }
    }
    return NO;
}
static BOOL DuoInControlCenter(UIView *host) {
    UIWindow *win = host.window;
    NSString *wn = win ? NSStringFromClass(win.class) : @"";
    if ([wn rangeOfString:@"ControlCenter" options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    for (UIView *v = host; v; v = v.superview) {
        if ([NSStringFromClass(v.class) rangeOfString:@"ControlCenter" options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    }
    if (DuoCCControllerPresenting()) return YES;
    if (DuoCCWindowVisible()) return YES;
    if (host.frame.size.height > 66.0) return YES;
    return NO;
}
static NSTimeInterval DuoCCExitStamp;
@interface DuoAttachment : NSObject
@property (nonatomic, weak) UIView *bar;
@property (nonatomic, strong) DuoRingView *ring;
@property (nonatomic, strong) DuoState *state;
@property (nonatomic, strong) NSHashTable<UIView *> *managedViews;
@property (nonatomic) NSTimeInterval revealUntil;
@property (nonatomic) NSTimeInterval lastLog;
@property (nonatomic) BOOL updating;
@property (nonatomic) BOOL hasCollapseState;
@property (nonatomic) BOOL lastCollapsed;
@property (nonatomic) NSTimeInterval lastCCStamp;
- (void)update;
- (void)applyDisplay:(id)display captureAlpha:(BOOL)capture;
- (void)applyDisplay:(id)display captureAlpha:(BOOL)capture collapsed:(int)flag animated:(BOOL)animated;
@end

static DuoAttachment *DuoAttachmentForBar(UIView *bar, BOOL create) {
    if (!bar) return nil;
    DuoAttachment *a = objc_getAssociatedObject(bar, &DuoAttachmentKey);
    if (!a && create && DuoRuntimeReady) {
        a = [DuoAttachment new];
        a.bar = bar;
        a.state = [DuoState new];
        a.managedViews = [NSHashTable weakObjectsHashTable];
        objc_setAssociatedObject(bar, &DuoAttachmentKey, a, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [DuoBars addObject:bar];
    }
    return a;
}

@implementation DuoAttachment
- (BOOL)collapsed {
    return [DuoConfig shared].enabled && CACurrentMediaTime() >= self.revealUntil && self.ring.superview;
}
- (void)applyDisplay:(id)display captureAlpha:(BOOL)capture {
    [self applyDisplay:display captureAlpha:capture collapsed:-1 animated:NO];
}
- (void)applyDisplay:(id)display captureAlpha:(BOOL)capture collapsed:(int)flag animated:(BOOL)animated {
    UIView *view = DuoValue(display, @"view");
    if (![view isKindOfClass:UIView.class] || !DuoReplacesItem(DuoValue(display, @"item"))) return;
    NSNumber *original = objc_getAssociatedObject(view, &DuoNativeAlphaKey);
    if (!original || capture) {
        original = @(view.alpha);
        objc_setAssociatedObject(view, &DuoNativeAlphaKey, original, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [self.managedViews addObject:view];
    BOOL hidden = flag >= 0 ? flag != 0 : [self collapsed];
    CGFloat alpha = hidden ? 0 : original.doubleValue;
    if (animated && fabs(view.alpha - alpha) > 0.001) {
        CALayer *layer = view.layer;
        [layer removeAnimationForKey:@"duoIcon"];
        CGPoint ringPoint = view.center;
        if (self.ring.superview && view.superview) ringPoint = [self.ring.superview convertPoint:self.ring.center toView:view.superview];
        CGFloat dx = (ringPoint.x - view.center.x) * 0.62;
        CGFloat dy = (ringPoint.y - view.center.y) * 0.62;
        if (hidden) {
            // Old native icons stream into the ring's centre as it spins up.
            view.alpha = 0;
            CATransform3D to = CATransform3DConcat(CATransform3DMakeTranslation(dx, dy, 0), CATransform3DMakeScale(0.22, 0.22, 1));
            CABasicAnimation *flight = [CABasicAnimation animationWithKeyPath:@"transform"];
            flight.fromValue = [NSValue valueWithCATransform3D:CATransform3DIdentity];
            flight.toValue = [NSValue valueWithCATransform3D:to];
            CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
            fade.fromValue = @1.0;
            fade.toValue = @0.0;
            CAAnimationGroup *group = [CAAnimationGroup animation];
            group.animations = @[flight, fade];
            group.duration = 0.56;
            group.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseIn];
            [layer addAnimation:group forKey:@"duoIcon"];
        } else {
            // Native icons bloom out of the ring back to their own spots.
            view.alpha = alpha;
            CATransform3D from = CATransform3DConcat(CATransform3DMakeTranslation(dx, dy, 0), CATransform3DMakeScale(0.22, 0.22, 1));
            CASpringAnimation *flight = [CASpringAnimation animationWithKeyPath:@"transform"];
            flight.fromValue = [NSValue valueWithCATransform3D:from];
            flight.toValue = [NSValue valueWithCATransform3D:CATransform3DIdentity];
            flight.damping = 12.0;
            flight.stiffness = 190.0;
            flight.mass = 1.0;
            flight.initialVelocity = 0.0;
            flight.duration = flight.settlingDuration;
            CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
            fade.fromValue = @0.0;
            fade.toValue = @(alpha);
            fade.duration = 0.4;
            CAAnimationGroup *group = [CAAnimationGroup animation];
            group.animations = @[flight, fade];
            group.duration = flight.settlingDuration;
            [layer addAnimation:group forKey:@"duoIcon"];
        }
    } else {
        if (fabs(view.alpha - alpha) > 0.001) view.alpha = alpha;
        if (!CGAffineTransformIsIdentity(view.transform)) view.transform = CGAffineTransformIdentity;
    }
}
- (void)animateRingEntrance:(BOOL)entering {
    CALayer *layer = self.ring.layer;
    [layer removeAnimationForKey:@"duoTransition"];
    [layer removeAnimationForKey:@"duoFade"];
    if (entering) {
        self.ring.alpha = 1;
        // Slow spin-up: the ring swings in from a rotated, shrunken arc
        // while the sweep layer draws the full circle.
        CAKeyframeAnimation *spring = [CAKeyframeAnimation animationWithKeyPath:@"transform"];
        static const CGFloat scales[] = {0.46, 0.86, 1.06, 0.97, 1.0};
        static const CGFloat spins[] = {-2.8, -0.9, 0.12, -0.04, 0.0};
        NSMutableArray *values = [NSMutableArray array];
        for (int i = 0; i < 5; i++) {
            CATransform3D t = CATransform3DMakeScale(scales[i], scales[i], 1.0);
            t = CATransform3DRotate(t, spins[i], 0, 0, 1);
            [values addObject:[NSValue valueWithCATransform3D:t]];
        }
        spring.values = values;
        spring.keyTimes = @[@0.0, @0.42, @0.70, @0.88, @1.0];
        spring.duration = 0.95;
        spring.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        [layer addAnimation:spring forKey:@"duoTransition"];
        CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
        fade.fromValue = @0.0;
        fade.toValue = @1.0;
        fade.duration = 0.32;
        [layer addAnimation:fade forKey:@"duoFade"];
        [self.ring playFormationSweep];
    } else {
        self.ring.alpha = 0;
        CAAnimationGroup *group = [CAAnimationGroup animation];
        CABasicAnimation *scale = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
        scale.fromValue = @1.0;
        scale.toValue = @0.18;
        CABasicAnimation *spin = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
        spin.fromValue = @0.0;
        spin.toValue = @2.4;
        CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
        fade.fromValue = @1.0;
        fade.toValue = @0.0;
        group.animations = @[scale, spin, fade];
        group.duration = 0.42;
        group.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseIn];
        [layer addAnimation:group forKey:@"duoTransition"];
    }
}
- (void)restore {
    for (UIView *v in self.managedViews) {
        NSNumber *alpha = objc_getAssociatedObject(v, &DuoNativeAlphaKey);
        if (alpha) v.alpha = alpha.doubleValue;
        if (!CGAffineTransformIsIdentity(v.transform)) v.transform = CGAffineTransformIdentity;
        [v.layer removeAnimationForKey:@"duoIcon"];
    }
}
- (void)tapped:(UITapGestureRecognizer *)tap {
    if (tap.state != UIGestureRecognizerStateRecognized) return;
    self.revealUntil = CACurrentMediaTime() + 2.0;
    [self update];
    __weak DuoAttachment *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        [weakSelf update];
    });
}
- (void)readState:(NSArray *)displays {
    id data = DuoValue(self.bar, @"currentData");
    if (!DuoValue(data, @"mainBatteryEntry")) data = DuoValue(self.bar, @"currentAggregatedData");
    id battery = DuoValue(data, @"mainBatteryEntry");
    id cell = DuoValue(data, @"cellularEntry");
    id secondaryCell = DuoValue(data, @"secondaryCellularEntry");
    id wifi = DuoValue(data, @"wifiEntry");
    DuoState *s = self.state;
    NSNumber *capacity = DuoValue(battery, @"capacity");
    UIDevice *device = UIDevice.currentDevice;
    device.batteryMonitoringEnabled = YES;
    s.batteryLevel = capacity ? MAX(0, MIN(1, capacity.doubleValue / 100.0)) : MAX(0, device.batteryLevel);
    s.lowPower = battery ? [DuoValue(battery, @"saverModeActive") boolValue] : NSProcessInfo.processInfo.lowPowerModeEnabled;
    s.wifiConnected = [DuoValue(wifi, @"enabled") boolValue];
    s.airplaneMode = [DuoValue(DuoValue(data, @"airplaneModeEntry"), @"enabled") boolValue];
    s.vpnConnected = [DuoValue(DuoValue(data, @"vpnEntry"), @"enabled") boolValue];
    s.signalBars = DuoBarsForEntry(cell);
    s.secondarySignalBars = DuoBarsForEntry(secondaryCell);
    s.hasSecondaryCellular = [DuoValue(secondaryCell, @"enabled") boolValue] || [DuoValue(secondaryCell, @"type") integerValue] != 0;
    s.noService = ![DuoValue(cell, @"enabled") boolValue];
    s.secondaryNoService = ![DuoValue(secondaryCell, @"enabled") boolValue];
    s.minutesToFull = 0;
    if ([DuoConfig shared].showChargingTime) {
        CFTypeRef blob = IOPSCopyPowerSourcesInfo();
        if (blob) {
            CFArrayRef list = IOPSCopyPowerSourcesList(blob);
            if (list) {
                for (CFIndex i = 0; i < CFArrayGetCount(list); i++) {
                    CFDictionaryRef desc = IOPSGetPowerSourceDescription(blob, CFArrayGetValueAtIndex(list, i));
                    if (!desc) continue;
                    CFTypeRef time = CFDictionaryGetValue(desc, CFSTR("Time to Full Charge"));
                    if (time && CFGetTypeID(time) == CFNumberGetTypeID()) {
                        int minutes = 0;
                        CFNumberGetValue(time, kCFNumberIntType, &minutes);
                        if (minutes > 0) { s.minutesToFull = minutes; break; }
                    }
                }
                CFRelease(list);
            }
            CFRelease(blob);
        }
    }
    s.networkTypeText = @"";
    s.charging = NO;
    s.fullyCharged = NO;
    for (id display in displays) {
        id item = DuoValue(display, @"item");
        if (DuoIsBatteryItem(item)) {
            id bv = DuoValue(item, @"batteryView");
            NSNumber *percent = DuoValue(bv, @"chargePercent");
            if (percent && percent.doubleValue > 0) s.batteryLevel = MAX(0, MIN(1, percent.doubleValue));
            s.charging = [DuoValue(bv, @"chargingState") integerValue] != 0;
        } else if (DuoIsCellularItem(item)) {
            // Native dual view preserves SIM row order even if data SIM changes.
            id dual = DuoValue(item, @"dualSignalView");
            UIView *dualView = [dual isKindOfClass:UIView.class] ? dual : nil;
            NSNumber *top = DuoValue(DuoValue(dual, @"topSignalView"), @"numberOfActiveBars");
            NSNumber *bottom = DuoValue(DuoValue(dual, @"bottomSignalView"), @"numberOfActiveBars");
            if (dualView.superview && top && bottom) {
                s.hasSecondaryCellular = YES;
                s.signalBars = MAX(0, MIN(4, top.intValue));
                s.secondarySignalBars = MAX(0, MIN(4, bottom.intValue));
                s.noService = s.signalBars == 0;
                s.secondaryNoService = s.secondarySignalBars == 0;
            }
            NSString *text = DuoValue(DuoValue(item, @"networkTypeView"), @"text");
            if ([text isKindOfClass:NSString.class] && text.length) s.networkTypeText = text;
            if (!s.networkTypeText.length && [item respondsToSelector:NSSelectorFromString(@"_stringForCellularType:")]) {
                s.networkTypeText = ((id (*)(id, SEL, NSInteger))objc_msgSend)(item, NSSelectorFromString(@"_stringForCellularType:"), [DuoValue(cell, @"type") integerValue]) ?: @"";
            }
        } else if (DuoIsWifiItem(item)) {
            s.wifiBars = [DuoValue(DuoValue(item, @"signalView"), @"numberOfActiveBars") intValue];
        }
    }
}
- (void)update {
    if (self.updating || !DuoRuntimeReady) return;
    self.updating = YES;
    DuoConfig *cfg = [DuoConfig shared];
    UIView *bar = self.bar;
    if (!cfg.enabled || !bar.window) {
        self.hasCollapseState = NO;
        [self restore];
        [self.ring removeFromSuperview];
        self.updating = NO;
        return;
    }
    NSArray *displays = DuoDisplayItems(bar);
    id anchor = nil;
    for (id display in displays) {
        if (!DuoIsBatteryItem(DuoValue(display, @"item"))) continue;
        UIView *view = DuoValue(display, @"view");
        if ([DuoValue(display, @"enabled") boolValue] && view.superview && !view.hidden && view.bounds.size.width > 1) {
            anchor = display; break;
        }
    }
    id region = DuoValue(anchor, @"region");
    UIView *host = DuoValue(region, @"contentView");
    UIView *anchorView = DuoValue(anchor, @"view");
    if (![host isKindOfClass:UIView.class] || !host.window) host = anchorView.superview;
    if (![host isKindOfClass:UIView.class] || !host.window) {
        if (CACurrentMediaTime() - self.lastLog > 4) {
            self.lastLog = CACurrentMediaTime();
            NSMutableString *items = [NSMutableString string];
            for (id display in displays) {
                id item = DuoValue(display, @"item");
                id r = DuoValue(display, @"region");
                UIView *v = DuoValue(display, @"view");
                [items appendFormat:@"%@/%@:%d:%d ", NSStringFromClass([item class]), DuoValue(r, @"identifier"), [DuoValue(display, @"enabled") boolValue], [v isKindOfClass:UIView.class] && v.superview ? 1 : 0];
            }
            os_log(TweakLog(), "DuoWaiting bar=%{public}@ frame=(%.1f,%.1f,%.1f,%.1f) displays=%lu anchor=%d region=%{public}@ items={%{public}@}", NSStringFromClass(bar.class), bar.frame.origin.x, bar.frame.origin.y, bar.frame.size.width, bar.frame.size.height, (unsigned long)displays.count, anchor != nil, DuoValue(region, @"identifier"), items);
        }
        self.hasCollapseState = NO;
        [self restore];
        [self.ring removeFromSuperview];
        self.updating = NO;
        return;
    }
    // Control Center shows its own native icons on its own status bar and
    // stretches the desktop bar; withdraw there so the native status bar shows.
    if (DuoInControlCenter(host)) {
        if (CACurrentMediaTime() - self.lastLog > 4) {
            self.lastLog = CACurrentMediaTime();
            os_log(TweakLog(), "DuoWithdrawn bar=%{public}@ host=%{public}@ window=%{public}@ hostFrame=(%.1f,%.1f,%.1f,%.1f)", NSStringFromClass(bar.class), NSStringFromClass(host.class), NSStringFromClass(host.window.class), host.frame.origin.x, host.frame.origin.y, host.frame.size.width, host.frame.size.height);
        }
        DuoCCExitStamp = CACurrentMediaTime();
        self.hasCollapseState = NO;
        [self restore];
        [self.ring removeFromSuperview];
        self.updating = NO;
        return;
    }
    if (!self.ring) {
        self.ring = [[DuoRingView alloc] initWithFrame:CGRectZero];
        self.ring.isAccessibilityElement = YES;
        self.ring.accessibilityTraits = UIAccessibilityTraitButton;
        [self.ring addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)]];
    }
    if (self.ring.superview != host) [host addSubview:self.ring];
    [self readState:displays];
    CGFloat side = MIN(46, MAX(14, 24 * MAX(0.5, cfg.indicatorSize)));
    BOOL hasTopText = cfg.showBatteryPercent || (cfg.showChargingTime && self.state.charging && self.state.minutesToFull > 0);
    CGFloat topInset = hasTopText ? ceil(MAX(5.0, side * MAX(0.25, cfg.batteryPercentSize) * 0.42) * 0.7 + 1) : 0;
    self.ring.topInset = topInset;
    // The SIM rows now straddle the bottom rim and fit within the ring's side.
    CGFloat bottomInset = 0.0;
    self.ring.bottomInset = bottomInset;
    CGRect cluster = CGRectNull;
    for (id display in displays) {
        UIView *view = DuoValue(display, @"view");
        if (DuoValue(display, @"region") != region || ![DuoValue(display, @"enabled") boolValue] ||
            ![view isKindOfClass:UIView.class] || !view.superview || view.hidden || view.bounds.size.width < 1) continue;
        CGRect r = [view convertRect:view.bounds toView:host];
        cluster = CGRectIsNull(cluster) ? r : CGRectUnion(cluster, r);
    }
    if (!CGRectIsNull(cluster)) {
        self.ring.bounds = CGRectMake(0, 0, side, side + topInset + bottomInset);
        self.ring.center = CGPointMake(CGRectGetMidX(cluster) + cfg.offsetX,
                                       CGRectGetMidY(cluster) + cfg.offsetY + (bottomInset - topInset) * 0.5);
    }
    id attrs = DuoValue(anchor, @"overriddenStyleAttributes") ?: DuoValue(region, @"overriddenStyleAttributes");
    SEL styleSelector = NSSelectorFromString(@"styleAttributesForStyle:");
    if (!attrs && [bar respondsToSelector:styleSelector]) {
        attrs = ((id (*)(id, SEL, NSInteger))objc_msgSend)(bar, styleSelector, [DuoValue(region, @"effectiveStyle") integerValue]);
    }
    if (!attrs) attrs = DuoValue(bar, @"styleAttributes");
    UIColor *color = DuoValue(attrs, @"textColor") ?: DuoValue(bar, @"foregroundColor");
    if (![color isKindOfClass:UIColor.class]) color = [UIColor.labelColor resolvedColorWithTraitCollection:bar.traitCollection];
    UIColor *resolved = [color resolvedColorWithTraitCollection:bar.traitCollection];
    CGFloat red = 0, green = 0, blue = 0, alpha = 1, white = 1;
    if ([resolved getRed:&red green:&green blue:&blue alpha:&alpha]) white = red * 0.2126 + green * 0.7152 + blue * 0.0722;
    else [resolved getWhite:&white alpha:&alpha];
    // Never inherit UIKit's default blue tint; match the native foreground's
    // light/dark polarity, not interface appearance or accent colour.
    self.state.systemTint = white >= 0.5 ? UIColor.whiteColor : UIColor.blackColor;
    self.ring.state = self.state;
    self.ring.config = cfg;
    BOOL collapsed = [self collapsed];
    BOOL hadState = self.hasCollapseState;
    BOOL changed = hadState ? (collapsed != self.lastCollapsed) : collapsed;
    if (collapsed && (self.ring.alpha < 0.01 || DuoCCExitStamp > self.lastCCStamp)) changed = YES;
    if (DuoCCExitStamp > self.lastCCStamp) self.lastCCStamp = DuoCCExitStamp;
    self.hasCollapseState = YES;
    self.lastCollapsed = collapsed;
    BOOL animate = changed && cfg.enableTransitionAnimation;
    if (animate) {
        [self animateRingEntrance:collapsed];
    } else {
        self.ring.alpha = collapsed ? 1 : 0;
        if (collapsed) self.ring.transform = CGAffineTransformIdentity;
    }
    self.ring.accessibilityLabel = [NSString stringWithFormat:@"Duo 电量 %d%%，%@，轻点展开系统状态栏", (int)lround(self.state.batteryLevel * 100), self.state.wifiConnected ? @"Wi-Fi" : self.state.networkTypeText];
    for (id display in displays) [self applyDisplay:display captureAlpha:NO collapsed:collapsed ? 1 : 0 animated:animate];
    [self.ring setNeedsDisplay];
    if (CACurrentMediaTime() - self.lastLog > 4) {
        self.lastLog = CACurrentMediaTime();
        NSUInteger hidden = 0;
        for (UIView *view in self.managedViews) if (view.window && view.alpha < 0.01) hidden++;
        os_log(TweakLog(), "DuoData current=%{public}@ battery=%{public}@ wifi=%{public}@", NSStringFromClass([DuoValue(bar, @"currentData") class]), DuoValue(DuoValue(bar, @"currentData"), @"mainBatteryEntry"), DuoValue(DuoValue(bar, @"currentData"), @"wifiEntry"));
        os_log(TweakLog(), "DuoSignals dual=%d top=%d bottom=%d monochrome=%d", self.state.hasSecondaryCellular, self.state.signalBars, self.state.secondarySignalBars, !cfg.enableCustomColors);
        os_log(TweakLog(), "DuoAttached host=%{public}@ window=%{public}@ region=%{public}@ hidden=%lu collapsed=%d tint=%{public}@ center=(%.1f,%.1f) hostFrame=(%.1f,%.1f,%.1f,%.1f) cluster=(%.1f,%.1f,%.1f,%.1f) battery=%.2f wifi=%d", NSStringFromClass(host.class), NSStringFromClass(host.window.class), DuoValue(region, @"identifier"), (unsigned long)hidden, collapsed, self.state.systemTint.description, self.ring.center.x, self.ring.center.y, host.frame.origin.x, host.frame.origin.y, host.frame.size.width, host.frame.size.height, cluster.origin.x, cluster.origin.y, cluster.size.width, cluster.size.height, self.state.batteryLevel, self.state.wifiConnected);
    }
    self.updating = NO;
}
@end

static void (*DuoOriginalLayout)(UIView *, SEL);
static void DuoLayout(UIView *bar, SEL cmd) {
    DuoOriginalLayout(bar, cmd);
    [DuoAttachmentForBar(bar, YES) update];
}
static void (*DuoOriginalStyle)(UIView *, SEL);
static void DuoStyle(UIView *bar, SEL cmd) {
    DuoOriginalStyle(bar, cmd);
    [DuoAttachmentForBar(bar, YES) update];
}
static void (*DuoOriginalDisplayAlpha)(id, SEL);
static void DuoDisplayAlpha(id display, SEL cmd) {
    DuoOriginalDisplayAlpha(display, cmd);
    if (!DuoRuntimeReady) return;
    id item = DuoValue(display, @"item");
    if (!DuoReplacesItem(item)) return;
    DuoAttachment *a = DuoAttachmentForBar(DuoValue(item, @"statusBar"), NO);
    [a applyDisplay:display captureAlpha:YES];
}
static void (*DuoOriginalSTLayout)(UIView *, SEL);
static void DuoSTLayout(UIView *bar, SEL cmd) {
    DuoOriginalSTLayout(bar, cmd);
    [DuoAttachmentForBar(bar, YES) update];
}
static void (*DuoOriginalSTStyle)(UIView *, SEL);
static void DuoSTStyle(UIView *bar, SEL cmd) {
    DuoOriginalSTStyle(bar, cmd);
    [DuoAttachmentForBar(bar, YES) update];
}
static void (*DuoOriginalSTDisplayAlpha)(id, SEL);
static void DuoSTDisplayAlpha(id display, SEL cmd) {
    DuoOriginalSTDisplayAlpha(display, cmd);
    if (!DuoRuntimeReady) return;
    id item = DuoValue(display, @"item");
    if (!DuoReplacesItem(item)) return;
    [DuoAttachmentForBar(DuoValue(item, @"statusBar"), NO) applyDisplay:display captureAlpha:YES];
}
static void DuoDiscoverBars(UIView *view, NSUInteger depth) {
    if (depth > 32 || [view isKindOfClass:DuoRingView.class]) return;
    if (DuoIsNamed(view, @[@"_UIStatusBar", @"STUIStatusBar"])) [DuoAttachmentForBar(view, YES) update];
    for (UIView *child in view.subviews) DuoDiscoverBars(child, depth + 1);
}
static void DuoRefreshAll(void) {
    for (UIView *bar in DuoBars.allObjects) [DuoAttachmentForBar(bar, NO) update];
}
static void (*DuoOriginalScrollToTop)(id, SEL, id, id, id);
static void DuoScrollToTop(id app, SEL cmd, id view, id touches, id event) {
    if (DuoRuntimeReady && [DuoConfig shared].enabled && [DuoConfig shared].blockStatusBarTapToTop) return;
    DuoOriginalScrollToTop(app, cmd, view, touches, event);
}
static void DuoPreferencesChanged(CFNotificationCenterRef c, void *o, CFStringRef n, const void *obj, CFDictionaryRef info) {
    (void)c; (void)o; (void)n; (void)obj; (void)info;
    dispatch_async(dispatch_get_main_queue(), ^{
        CFPreferencesAppSynchronize((__bridge CFStringRef)kDomain);
        [[DuoConfig shared] reload];
        DuoRefreshAll();
    });
}
__attribute__((constructor)) static void TweakInitialize(void) {
    os_log(TweakLog(), "ApelinLoaded %{public}s in %{public}s", APELIN_BUILD_ID, getprogname());
    dlopen("/System/Library/PrivateFrameworks/SystemStatusUI.framework/SystemStatusUI", RTLD_LAZY);
    Class bar = NSClassFromString(@"_UIStatusBar");
    Class display = NSClassFromString(@"_UIStatusBarDisplayItem");
    if (bar && display) {
        MSHookMessageEx(bar, @selector(layoutSubviews), (IMP)DuoLayout, (IMP *)&DuoOriginalLayout);
        if (class_getInstanceMethod(bar, NSSelectorFromString(@"_updateStyleAttributes")))
            MSHookMessageEx(bar, NSSelectorFromString(@"_updateStyleAttributes"), (IMP)DuoStyle, (IMP *)&DuoOriginalStyle);
        if (class_getInstanceMethod(display, NSSelectorFromString(@"_updateComputedAlpha")))
            MSHookMessageEx(display, NSSelectorFromString(@"_updateComputedAlpha"), (IMP)DuoDisplayAlpha, (IMP *)&DuoOriginalDisplayAlpha);
    }
    Class stbar = NSClassFromString(@"STUIStatusBar");
    Class stdisplay = NSClassFromString(@"STUIStatusBarDisplayItem");
    if (stbar && stdisplay) {
        MSHookMessageEx(stbar, @selector(layoutSubviews), (IMP)DuoSTLayout, (IMP *)&DuoOriginalSTLayout);
        MSHookMessageEx(stbar, NSSelectorFromString(@"_updateStyleAttributes"), (IMP)DuoSTStyle, (IMP *)&DuoOriginalSTStyle);
        MSHookMessageEx(stdisplay, NSSelectorFromString(@"_updateComputedAlpha"), (IMP)DuoSTDisplayAlpha, (IMP *)&DuoOriginalSTDisplayAlpha);
    }
    Class app = UIApplication.class;
    SEL scroll = NSSelectorFromString(@"_scrollsToTopInitiatorView:touchesEnded:withEvent:");
    if (class_getInstanceMethod(app, scroll)) MSHookMessageEx(app, scroll, (IMP)DuoScrollToTop, (IMP *)&DuoOriginalScrollToTop);
    dispatch_async(dispatch_get_main_queue(), ^{
        [DuoConfig shared];
        DuoBars = [NSHashTable weakObjectsHashTable];
        DuoRuntimeReady = YES;
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, DuoPreferencesChanged, (__bridge CFStringRef)kChangedNotification, NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
                if (![scene isKindOfClass:UIWindowScene.class]) continue;
                for (UIWindow *window in ((UIWindowScene *)scene).windows) DuoDiscoverBars(window, 0);
            }
            os_log(TweakLog(), "DuoReady bars=%lu", (unsigned long)DuoBars.count);
        });
        NSTimer *timer = [NSTimer timerWithTimeInterval:0.5 repeats:YES block:^(__unused NSTimer *t) { DuoRefreshAll(); }];
        [NSRunLoop.mainRunLoop addTimer:timer forMode:NSRunLoopCommonModes];
    });
}
