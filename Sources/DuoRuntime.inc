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
static BOOL DuoIsAirplaneItem(id item) {
    for (Class cls = [item class]; cls && cls != NSObject.class; cls = class_getSuperclass(cls)) {
        if ([NSStringFromClass(cls) rangeOfString:@"Airplane" options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    }
    return NO;
}
static BOOL DuoReplacesItem(id item) {
    return DuoIsBatteryItem(item) || DuoIsCellularItem(item) || DuoIsWifiItem(item) || DuoIsAirplaneItem(item);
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
@property (nonatomic) BOOL lastInCC;
@property (nonatomic) CGFloat revealProgress;
@property (nonatomic) BOOL animatingReveal;
@property (nonatomic) NSTimeInterval revealStart;
@property (nonatomic) NSTimeInterval revealDuration;
@property (nonatomic) CGFloat revealFrom;
@property (nonatomic) CGFloat revealTo;
@property (nonatomic, strong) CADisplayLink *displayLink;
- (void)update;
- (void)applyDisplay:(id)display captureAlpha:(BOOL)capture;
- (void)applyDisplay:(id)display captureAlpha:(BOOL)capture collapsed:(int)flag animated:(BOOL)animated;
- (void)captureNativeRects:(NSArray *)displays;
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
- (CGFloat)nativeAlphaForProgress:(CGFloat)p {
    p = DuoClamp01(p);
    // Fade the native icons out early so the tweak's own simple forms take over
    // right as the entrance morph starts, with no double-image overlap.
    return DuoSmooth(0.78, 1.0, p);
}
- (void)applyManagedAlphas {
    CGFloat factor = [self nativeAlphaForProgress:self.revealProgress];
    for (UIView *view in self.managedViews) {
        NSNumber *original = objc_getAssociatedObject(view, &DuoNativeAlphaKey);
        if (original) {
            CGFloat alpha = original.doubleValue * factor;
            if (fabs(view.alpha - alpha) > 0.001) view.alpha = alpha;
        }
        [view.layer removeAnimationForKey:@"duoIcon"];
        if (!CGAffineTransformIsIdentity(view.transform)) view.transform = CGAffineTransformIdentity;
    }
}
- (void)applyRevealProgress {
    CGFloat p = DuoClamp01(self.revealProgress);
    // Let the value overshoot a little so the spring settles, but drawing and
    // native alpha always see a clamped progress.
    self.ring.revealProgress = p;
    self.ring.alpha = p < 0.999 ? 1.0 : 0.0;
    self.ring.userInteractionEnabled = p < 0.5;
    [self.ring setNeedsDisplay];
    [self applyManagedAlphas];
}
- (void)stepReveal:(CADisplayLink *)link {
    if (!self.animatingReveal) {
        [link invalidate];
        self.displayLink = nil;
        return;
    }
    NSTimeInterval t = (CACurrentMediaTime() - self.revealStart) / MAX(0.05, self.revealDuration);
    CGFloat linear = DuoClamp01(t);
    // Spread the morph across the whole duration. An ease-out "spring" here
    // front-loads almost all of the shape change into the first fraction of a
    // second and then only drifts, so the three beats read as one instant jump
    // plus a twitch. Smoothstep (slow-in, fast-middle, slow-out) gives every
    // beat the same share of the timeline, so they are actually seen in order.
    CGFloat eased = DuoSmooth(0.0, 1.0, linear);
    CGFloat p = self.revealFrom + (self.revealTo - self.revealFrom) * eased;
    self.revealProgress = p;
    [self applyRevealProgress];
    if (t >= 1.0) {
        self.animatingReveal = NO;
        self.revealProgress = self.revealTo;
        [self applyRevealProgress];
        [self.displayLink invalidate];
        self.displayLink = nil;
    }
}
- (void)startRevealTo:(CGFloat)target duration:(NSTimeInterval)duration {
    target = DuoClamp01(target);
    self.revealFrom = self.revealProgress;
    self.revealTo = target;
    self.revealStart = CACurrentMediaTime();
    self.revealDuration = MAX(0.05, duration);
    self.animatingReveal = YES;
    self.ring.alpha = 1.0;
    if (!self.displayLink) {
        self.displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(stepReveal:)];
        self.displayLink.preferredFramesPerSecond = 60;
        [self.displayLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    }
    [self stepReveal:self.displayLink];
}
- (void)applyDisplay:(id)display captureAlpha:(BOOL)capture collapsed:(int)flag animated:(BOOL)animated {
    (void)flag;
    (void)animated;
    UIView *view = DuoValue(display, @"view");
    if (![view isKindOfClass:UIView.class] || !DuoReplacesItem(DuoValue(display, @"item"))) return;
    NSNumber *original = objc_getAssociatedObject(view, &DuoNativeAlphaKey);
    if (!original || capture) {
        original = @(view.alpha);
        objc_setAssociatedObject(view, &DuoNativeAlphaKey, original, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [self.managedViews addObject:view];
    CGFloat factor = [self nativeAlphaForProgress:self.revealProgress];
    CGFloat alpha = original.doubleValue * factor;
    [view.layer removeAnimationForKey:@"duoIcon"];
    if (fabs(view.alpha - alpha) > 0.001) view.alpha = alpha;
    if (!CGAffineTransformIsIdentity(view.transform)) view.transform = CGAffineTransformIdentity;
}
- (void)captureNativeRects:(NSArray *)displays {
    DuoState *s = self.state;
    s.nativeBatteryRect = CGRectNull;
    s.nativeSignalRect = CGRectNull;
    s.nativeSignalTopRect = CGRectNull;
    s.nativeSignalBottomRect = CGRectNull;
    s.nativeWifiRect = CGRectNull;
    s.nativeNetworkRect = CGRectNull;
    UIView *ring = self.ring;
    if (!ring) return;
    for (id display in displays) {
        if (![DuoValue(display, @"enabled") boolValue]) continue;
        UIView *view = DuoValue(display, @"view");
        if (![view isKindOfClass:UIView.class] || !view.superview || view.hidden || view.bounds.size.width < 1.0) continue;
        id item = DuoValue(display, @"item");
        CGRect r = [view convertRect:view.bounds toView:ring];
        if (DuoIsBatteryItem(item)) {
            s.nativeBatteryRect = r;
        } else if (DuoIsCellularItem(item)) {
            UIView *dual = DuoValue(item, @"dualSignalView");
            if ([dual isKindOfClass:UIView.class] && dual.superview) {
                UIView *top = DuoValue(dual, @"topSignalView");
                UIView *bottom = DuoValue(dual, @"bottomSignalView");
                if ([top isKindOfClass:UIView.class] && top.superview) s.nativeSignalTopRect = [top convertRect:top.bounds toView:ring];
                if ([bottom isKindOfClass:UIView.class] && bottom.superview) s.nativeSignalBottomRect = [bottom convertRect:bottom.bounds toView:ring];
                s.nativeSignalRect = [dual convertRect:dual.bounds toView:ring];
            } else {
                UIView *sig = DuoValue(item, @"signalView");
                s.nativeSignalRect = [sig isKindOfClass:UIView.class] ? [sig convertRect:sig.bounds toView:ring] : r;
                s.nativeSignalTopRect = s.nativeSignalRect;
            }
            UIView *net = DuoValue(item, @"networkTypeView");
            if ([net isKindOfClass:UIView.class] && net.superview && !net.hidden && net.bounds.size.width > 0.5)
                s.nativeNetworkRect = [net convertRect:net.bounds toView:ring];
        } else if (DuoIsWifiItem(item)) {
            UIView *sig = DuoValue(item, @"signalView");
            s.nativeWifiRect = [sig isKindOfClass:UIView.class] && sig.superview ? [sig convertRect:sig.bounds toView:ring] : r;
        }
    }
}
- (void)restore {
    self.animatingReveal = NO;
    [self.displayLink invalidate];
    self.displayLink = nil;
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
            os_log(TweakLog(), "DuoWithdrawn bar=%{public}@ host=%{public}@ window=%{public}@ hostFrame=(%.1f,%.1f,%.1f,%.1f) ccp=%d ccw=%d", NSStringFromClass(bar.class), NSStringFromClass(host.class), NSStringFromClass(host.window.class), host.frame.origin.x, host.frame.origin.y, host.frame.size.width, host.frame.size.height, DuoCCControllerPresenting(), DuoCCWindowVisible());
        }
        DuoCCExitStamp = CACurrentMediaTime();
        self.hasCollapseState = NO;
        self.lastInCC = YES;
        [self restore];
        // Native icons are on screen in Control Center: hold the morph at its
        // revealed end so the first update after dismissal starts from there.
        self.revealProgress = 1.0;
        if (self.ring) {
            self.ring.revealProgress = 1.0;
            self.ring.alpha = 0;
            self.ring.userInteractionEnabled = NO;
        }
        [self applyManagedAlphas];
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
    [self captureNativeRects:displays];
    BOOL collapsed = [self collapsed];
    BOOL hadState = self.hasCollapseState;
    BOOL changed = hadState ? (collapsed != self.lastCollapsed) : collapsed;
    BOOL fromCC = self.lastInCC;
    self.lastInCC = NO;
    if (collapsed && (!self.animatingReveal) && (self.ring.alpha < 0.01 || DuoCCExitStamp > self.lastCCStamp || fromCC)) changed = YES;
    if (DuoCCExitStamp > self.lastCCStamp) self.lastCCStamp = DuoCCExitStamp;
    self.hasCollapseState = YES;
    self.lastCollapsed = collapsed;
    BOOL animate = changed && cfg.enableTransitionAnimation;
    CGFloat targetProgress = collapsed ? 0.0 : 1.0;
    if (self.animatingReveal) {
        // A reveal is already playing: leave it running. Only retarget when the
        // requested end really differs, so the constant stream of layout/style
        // updates cannot restart it every frame and cut the entrance short.
        if (fabs(self.revealTo - targetProgress) > 0.001) {
            [self startRevealTo:targetProgress duration:MAX(0.1, cfg.transitionDuration)];
        }
    } else if (animate) {
        if (fromCC || (!hadState && collapsed)) self.revealProgress = 1.0;
        [self startRevealTo:targetProgress duration:MAX(0.1, cfg.transitionDuration)];
    } else {
        self.revealProgress = targetProgress;
        [self applyRevealProgress];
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
