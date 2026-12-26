//
//  WBWStyle.m
//

#import "WBWStyle.h"

UIView *WBWInstallGlass(UIView *host, CGFloat cornerRadius, UIColor *tint) {
    UIVisualEffectView *blur = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleDark]];
    blur.frame = host.bounds;
    blur.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    blur.layer.cornerRadius = cornerRadius;
    blur.layer.cornerCurve = kCACornerCurveContinuous;
    blur.layer.masksToBounds = YES;
    blur.layer.borderWidth = 1.0 / UIScreen.mainScreen.scale;
    blur.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.13].CGColor;
    blur.userInteractionEnabled = NO;
    [host insertSubview:blur atIndex:0];

    UIView *overlay = [[UIView alloc] initWithFrame:blur.contentView.bounds];
    overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    overlay.backgroundColor = tint;
    overlay.userInteractionEnabled = NO;
    [blur.contentView addSubview:overlay];
    return blur;
}

void WBWInstallShadow(UIView *view, CGFloat radius, CGFloat opacity, CGFloat offsetY) {
    view.layer.masksToBounds = NO;
    view.layer.shadowColor = [UIColor blackColor].CGColor;
    view.layer.shadowOpacity = (float)opacity;
    view.layer.shadowRadius = radius;
    view.layer.shadowOffset = CGSizeMake(0, offsetY);
}

UIButton *WBWMakeAuthButton(NSString *title, BOOL primary, id target, SEL action) {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.translatesAutoresizingMaskIntoConstraints = NO;
    [b setTitle:title forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightBold];
    b.layer.cornerRadius = 13;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    b.backgroundColor = primary ? WBW_ACCENT : [UIColor colorWithWhite:1.0 alpha:0.08];
    UIColor *titleColor = primary ? WBWColor(4, 47, 43, 1.0) : WBWColor(203, 213, 225, 1.0);
    [b setTitleColor:titleColor forState:UIControlStateNormal];
    [b setTitleColor:[titleColor colorWithAlphaComponent:0.55] forState:UIControlStateHighlighted];
    [b.heightAnchor constraintEqualToConstant:42].active = YES;
    if (target && action) {
        [b addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    }
    return b;
}
