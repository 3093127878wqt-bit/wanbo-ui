//
//  WBWShieldView.m
//

#import "WBWShieldView.h"
#import "WBWStyle.h"

static inline CGPoint WBWShieldPoint(CGFloat s, CGFloat x, CGFloat y) {
    return CGPointMake(x * s, y * s);
}

@interface WBWShieldView ()
@property (nonatomic, strong) CAGradientLayer *gradientLayer;
@property (nonatomic, strong) CAShapeLayer *maskLayer;
@property (nonatomic, strong) CAShapeLayer *checkLayer;
@end

@implementation WBWShieldView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = UIColor.clearColor;
        self.userInteractionEnabled = NO;
        self.tintTop = nil;
        self.tintBottom = nil;

        _gradientLayer = [CAGradientLayer layer];
        _gradientLayer.startPoint = CGPointMake(0.1, 0.0);
        _gradientLayer.endPoint = CGPointMake(0.9, 1.0);
        _maskLayer = [CAShapeLayer layer];
        _maskLayer.fillColor = UIColor.blackColor.CGColor;
        _gradientLayer.mask = _maskLayer;
        [self.layer addSublayer:_gradientLayer];

        _checkLayer = [CAShapeLayer layer];
        _checkLayer.fillColor = UIColor.clearColor.CGColor;
        _checkLayer.strokeColor = [UIColor colorWithWhite:1.0 alpha:0.95].CGColor;
        _checkLayer.lineCap = kCALineCapRound;
        _checkLayer.lineJoin = kCALineJoinRound;
        [self.layer addSublayer:_checkLayer];
    }
    return self;
}

- (void)setTintTop:(UIColor *)tintTop {
    _tintTop = tintTop;
    [self applyColors];
}

- (void)setTintBottom:(UIColor *)tintBottom {
    _tintBottom = tintBottom;
    [self applyColors];
}

- (void)applyColors {
    UIColor *top = self.tintTop ?: WBW_ACCENT_LIGHT;
    UIColor *bottom = self.tintBottom ?: WBW_ACCENT_BLUE;
    self.gradientLayer.colors = @[(__bridge id)top.CGColor, (__bridge id)bottom.CGColor];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGFloat side = MIN(bounds.size.width, bounds.size.height);
    if (side <= 0) return;
    CGFloat s = side / 24.0;

    self.gradientLayer.frame = bounds;
    self.maskLayer.frame = bounds;

    UIBezierPath *shield = [UIBezierPath bezierPath];
    [shield moveToPoint:WBWShieldPoint(s, 12.0, 2.2)];
    [shield addLineToPoint:WBWShieldPoint(s, 19.2, 5.0)];
    [shield addLineToPoint:WBWShieldPoint(s, 19.2, 11.1)];
    [shield addCurveToPoint:WBWShieldPoint(s, 12.0, 21.3)
              controlPoint1:WBWShieldPoint(s, 19.2, 15.7)
              controlPoint2:WBWShieldPoint(s, 16.2, 19.4)];
    [shield addCurveToPoint:WBWShieldPoint(s, 4.8, 11.1)
              controlPoint1:WBWShieldPoint(s, 7.8, 19.4)
              controlPoint2:WBWShieldPoint(s, 4.8, 15.7)];
    [shield addLineToPoint:WBWShieldPoint(s, 4.8, 5.0)];
    [shield closePath];
    self.maskLayer.path = shield.CGPath;

    UIBezierPath *check = [UIBezierPath bezierPath];
    [check moveToPoint:WBWShieldPoint(s, 8.8, 11.8)];
    [check addLineToPoint:WBWShieldPoint(s, 11.1, 14.1)];
    [check addLineToPoint:WBWShieldPoint(s, 15.3, 9.7)];
    self.checkLayer.frame = bounds;
    self.checkLayer.lineWidth = 1.8 * s;
    self.checkLayer.path = check.CGPath;

    [self applyColors];
}

@end
