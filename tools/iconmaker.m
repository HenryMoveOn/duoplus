// 生成 Duo状态栏 设置图标：深色圆角背景 + 圆环(电量) + 环内 WiFi(网络) + 底部信号点。
// 编译: clang -arch arm64e -isysroot $SDKROOT -O2 -fobjc-arc \
//          -framework UIKit -framework Foundation -framework CoreGraphics -framework ImageIO \
//          -o tools/iconmaker tools/iconmaker.m
// 运行前自签: ldid -S tools/iconmaker
#import <UIKit/UIKit.h>
#import <ImageIO/ImageIO.h>

static void drawIcon(CGSize size)
{
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGFloat S = size.width;

    // 深蓝渐变圆角背景
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGFloat comps[] = {0.04, 0.09, 0.20, 1.0,  0.10, 0.24, 0.46, 1.0};
    CGFloat locs[] = {0.0, 1.0};
    CGGradientRef grad = CGGradientCreateWithColorComponents(cs, comps, locs, 2);
    CGFloat rad = S * 0.22;
    UIBezierPath *bg = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, S, S) cornerRadius:rad];
    [bg addClip];
    CGContextDrawLinearGradient(ctx, grad, CGPointMake(0, 0), CGPointMake(0, S), 0);
    CGGradientRelease(grad);
    CGColorSpaceRelease(cs);

    // 电量圆环（中心略偏上，给底部信号点留空间）
    CGFloat cx = S * 0.5, cy = S * 0.46;
    CGFloat R = S * 0.29;
    CGFloat lw = MAX(1.2, S * 0.085);

    // 底环
    [[UIColor colorWithWhite:1.0 alpha:0.22] setStroke];
    UIBezierPath *track = [UIBezierPath bezierPathWithArcCenter:CGPointMake(cx, cy)
                                                        radius:R startAngle:0 endAngle:2 * M_PI clockwise:YES];
    track.lineWidth = lw;
    [track stroke];

    // 75% 进度弧
    [[UIColor colorWithRed:0.36 green:0.86 blue:1.0 alpha:1.0] setStroke];
    UIBezierPath *prog = [UIBezierPath bezierPathWithArcCenter:CGPointMake(cx, cy)
                                                        radius:R
                                                    startAngle:-M_PI_2
                                                      endAngle:-M_PI_2 + 2 * M_PI * 0.75
                                                     clockwise:YES];
    prog.lineWidth = lw;
    prog.lineCapStyle = kCGLineCapRound;
    [prog stroke];

    // 环内 WiFi 扇形（网络）
    CGFloat wcy = cy + S * 0.02;      // 扇形圆心在环心略下方
    CGFloat base = S * 0.15;
    CGFloat startA = M_PI * 1.25, endA = M_PI * 1.75;
    CGFloat wlw = MAX(1.0, S * 0.055);
    [[UIColor whiteColor] setStroke];
    for (int arc = 0; arc < 3; arc++) {
        CGFloat a = base * (1.0 - arc * 0.34);
        UIBezierPath *p = [UIBezierPath bezierPathWithArcCenter:CGPointMake(cx, wcy)
                                                         radius:a
                                                     startAngle:startA
                                                       endAngle:endA
                                                      clockwise:YES];
        p.lineWidth = wlw;
        p.lineCapStyle = kCGLineCapRound;
        [p stroke];
    }
    // WiFi 底部实心点
    CGFloat wdot = MAX(0.9, S * 0.05);
    UIBezierPath *wdp = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(cx - wdot / 2.0, wcy - wdot / 2.0, wdot, wdot)];
    [[UIColor whiteColor] setFill];
    [wdp fill];

    // 底部 3 个信号圆点
    CGFloat dotR = MAX(0.9, S * 0.042);
    CGFloat baseY = S * 0.87;
    for (int i = 0; i < 3; i++) {
        CGFloat dx = S * (0.38 + 0.12 * i);
        UIBezierPath *dot = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(dx - dotR, baseY - dotR, dotR * 2, dotR * 2)];
        if (i < 2) [[UIColor whiteColor] setFill];
        else [[UIColor colorWithWhite:1.0 alpha:0.32] setFill];
        [dot fill];
    }
}

int main(int argc, char **argv)
{
    (void)argc; (void)argv;
    @autoreleasepool {
        int sizes[] = {29, 58, 87};
        NSString *names[] = {@"icon.png", @"icon@2x.png", @"icon@3x.png"};
        NSString *dir = @"Resources";
        for (int i = 0; i < 3; i++) {
            CGFloat s = sizes[i];
            UIGraphicsBeginImageContextWithOptions(CGSizeMake(s, s), NO, 1.0);
            drawIcon(CGSizeMake(s, s));
            UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
            UIGraphicsEndImageContext();
            NSData *data = UIImagePNGRepresentation(img);
            NSString *path = [dir stringByAppendingPathComponent:names[i]];
            [data writeToFile:path atomically:YES];
            printf("wrote %s (%d bytes, %dx%d)\n", path.UTF8String, (int)data.length, (int)s, (int)s);
        }
    }
    return 0;
}
