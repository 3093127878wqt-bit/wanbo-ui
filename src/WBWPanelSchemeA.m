//
//  WBWPanelSchemeA.m
//

#import "WBWPanelSchemeA.h"
#import "WBWStyle.h"
#import "WBWShieldView.h"

#pragma mark - 网格按钮

@interface WBWPanelButton : UIControl
@property (nonatomic, assign) WBWPanelAction action;
@property (nonatomic, strong) UIView *iconBg;
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) CAGradientLayer *onGradient;
@property (nonatomic, assign, getter=isOn) BOOL on;
- (instancetype)initWithTitle:(NSString *)title
                  systemImage:(NSString *)symbol
                       action:(WBWPanelAction)action
                       target:(id)target
                      handler:(SEL)handler;
- (void)setTitle:(NSString *)title systemImage:(NSString *)symbol;
- (void)setOn:(BOOL)on;
@end

@implementation WBWPanelButton

- (instancetype)initWithTitle:(NSString *)title
                  systemImage:(NSString *)symbol
                       action:(WBWPanelAction)action
                       target:(id)target
                      handler:(SEL)handler {
    self = [super initWithFrame:CGRectZero];
    if (self) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        _action = action;
        self.layer.cornerRadius = 16;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.masksToBounds = YES;
        self.layer.borderWidth = 1.0 / UIScreen.mainScreen.scale;

        _onGradient = [CAGradientLayer layer];
        _onGradient.colors = @[
            (__bridge id)WBWColor(45, 212, 191, 0.22).CGColor,
            (__bridge id)WBWColor(45, 212, 191, 0.10).CGColor,
        ];
        _onGradient.startPoint = CGPointMake(0.5, 0.0);
        _onGradient.endPoint = CGPointMake(0.5, 1.0);
        _onGradient.hidden = YES;
        [self.layer addSublayer:_onGradient];

        _iconBg = [[UIView alloc] initWithFrame:CGRectZero];
        _iconBg.translatesAutoresizingMaskIntoConstraints = NO;
        _iconBg.userInteractionEnabled = NO;
        _iconBg.layer.cornerRadius = 10;
        _iconBg.layer.cornerCurve = kCACornerCurveContinuous;
        [self addSubview:_iconBg];

        _iconView = [[UIImageView alloc] initWithFrame:CGRectZero];
        _iconView.translatesAutoresizingMaskIntoConstraints = NO;
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        _iconView.userInteractionEnabled = NO;
        [_iconBg addSubview:_iconView];

        _titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _titleLabel.font = [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold];
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel.adjustsFontSizeToFitWidth = YES;
        _titleLabel.minimumScaleFactor = 0.8;
        _titleLabel.userInteractionEnabled = NO;
        [self addSubview:_titleLabel];

        [NSLayoutConstraint activateConstraints:@[
            [self.heightAnchor constraintEqualToConstant:66],
            [_iconBg.topAnchor constraintEqualToAnchor:self.topAnchor constant:10],
            [_iconBg.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
            [_iconBg.widthAnchor constraintEqualToConstant:30],
            [_iconBg.heightAnchor constraintEqualToConstant:30],
            [_iconView.centerXAnchor constraintEqualToAnchor:_iconBg.centerXAnchor],
            [_iconView.centerYAnchor constraintEqualToAnchor:_iconBg.centerYAnchor],
            [_iconView.widthAnchor constraintEqualToConstant:17],
            [_iconView.heightAnchor constraintEqualToConstant:17],
            [_titleLabel.topAnchor constraintEqualToAnchor:_iconBg.bottomAnchor constant:5],
            [_titleLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:2],
            [_titleLabel.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-2],
            [_titleLabel.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-8],
        ]];

        [self setTitle:title systemImage:symbol];
        [self applyStyle];
        if (target && handler) {
            [self addTarget:target action:handler forControlEvents:UIControlEventTouchUpInside];
        }
    }
    return self;
}

- (void)setTitle:(NSString *)title systemImage:(NSString *)symbol {
    self.titleLabel.text = title;
    UIImageSymbolConfiguration *config =
        [UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightSemibold];
    self.iconView.image = [UIImage systemImageNamed:symbol withConfiguration:config];
    [self applyStyle];
}

- (void)setOn:(BOOL)on {
    _on = on;
    self.onGradient.hidden = !on;
    [self applyStyle];
}

- (void)applyStyle {
    if (self.on) {
        self.backgroundColor = UIColor.clearColor;
        self.layer.borderColor = WBWColor(94, 234, 212, 0.45).CGColor;
        self.titleLabel.textColor = WBWColor(236, 254, 255, 1.0);
        self.iconBg.backgroundColor = WBW_ACCENT;
        self.iconView.tintColor = WBWColor(6, 42, 39, 1.0);
    } else {
        self.backgroundColor = WBWColor(255, 255, 255, 0.055);
        self.layer.borderColor = WBWColor(255, 255, 255, 0.07).CGColor;
        self.titleLabel.textColor = WBW_TEXT_BODY;
        self.iconBg.backgroundColor = WBWColor(255, 255, 255, 0.06);
        self.iconView.tintColor = WBWColor(153, 246, 228, 1.0);
    }
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.72 : 1.0;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.onGradient.frame = self.bounds;
}

@end

#pragma mark - 面板

@interface WBWPanelView ()
@property (nonatomic, assign, readwrite) BOOL isExpanded;

@property (nonatomic, strong) UIView *bubbleHolder;
@property (nonatomic, strong) UIControl *bubble;
@property (nonatomic, strong) WBWShieldView *bubbleShield;
@property (nonatomic, strong) UIView *lockBadge;

@property (nonatomic, strong) UIView *panelHolder;
@property (nonatomic, strong) UIStackView *gridStack;
@property (nonatomic, strong) WBWPanelButton *albumButton;
@property (nonatomic, strong) WBWPanelButton *sourceButton;
@property (nonatomic, strong) WBWPanelButton *mirrorButton;
@property (nonatomic, strong) WBWPanelButton *recordButton;
@property (nonatomic, strong) WBWPanelButton *rotateButton;
@property (nonatomic, strong) WBWPanelButton *restoreButton;

@property (nonatomic, strong) UIView *statusDot;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UILabel *detailLabel;
@property (nonatomic, strong) UILabel *footerOKLabel;
@property (nonatomic, strong) UILabel *footerDetailLabel;

@property (nonatomic, assign) CGFloat bubbleCenterY;
@property (nonatomic, assign) BOOL hasPositionedBubble;
@end

@implementation WBWPanelView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        [self commonInit];
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    self = [super initWithCoder:coder];
    if (self) {
        [self commonInit];
    }
    return self;
}

- (instancetype)initWithHostSize:(CGSize)hostSize {
    return [self initWithFrame:CGRectMake(0, 0, hostSize.width, hostSize.height)];
}

- (void)commonInit {
    self.backgroundColor = UIColor.clearColor;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _sourceIsRTSP = NO;
    _mirrorOn = NO;
    _recordOn = NO;

    [self buildBubble];
    [self buildPanel];
    [self applyLockAppearance];
}

#pragma mark - 悬浮球

- (void)buildBubble {
    _bubbleHolder = [[UIView alloc] initWithFrame:CGRectZero];
    _bubbleHolder.backgroundColor = UIColor.clearColor;
    WBWInstallShadow(_bubbleHolder, 15, 0.4, 14);
    [self addSubview:_bubbleHolder];

    _bubble = [[UIControl alloc] initWithFrame:CGRectZero];
    _bubble.backgroundColor = UIColor.clearColor;
    _bubble.layer.cornerRadius = 20;
    _bubble.layer.cornerCurve = kCACornerCurveContinuous;
    _bubble.layer.masksToBounds = YES;
    _bubble.layer.borderWidth = 1.0 / UIScreen.mainScreen.scale;
    _bubble.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.16].CGColor;
    _bubble.accessibilityLabel = @"万播系统";
    _bubble.accessibilityHint = @"展开控制面板";
    [_bubble addTarget:self action:@selector(bubbleTapped) forControlEvents:UIControlEventTouchUpInside];
    [_bubble addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(bubblePanned:)]];
    [_bubbleHolder addSubview:_bubble];
    WBWInstallGlass(_bubble, 20, WBWColor(18, 20, 26, 0.62));

    _bubbleShield = [[WBWShieldView alloc] initWithFrame:CGRectZero];
    [_bubble addSubview:_bubbleShield];

    _lockBadge = [[UIView alloc] initWithFrame:CGRectZero];
    _lockBadge.backgroundColor = WBW_DANGER;
    _lockBadge.layer.cornerRadius = 8;
    _lockBadge.layer.borderWidth = 1.5;
    _lockBadge.layer.borderColor = WBWColor(18, 20, 26, 1.0).CGColor;
    _lockBadge.hidden = YES;
    UIImageView *lockIcon = [[UIImageView alloc] initWithFrame:CGRectZero];
    UIImageSymbolConfiguration *lockConfig =
        [UIImageSymbolConfiguration configurationWithPointSize:8 weight:UIImageSymbolWeightBold];
    lockIcon.image = [UIImage systemImageNamed:@"lock.fill" withConfiguration:lockConfig];
    lockIcon.tintColor = UIColor.whiteColor;
    lockIcon.tag = 99;
    [_lockBadge addSubview:lockIcon];
    [_bubbleHolder addSubview:_lockBadge];
}

#pragma mark - 面板

- (void)buildPanel {
    _panelHolder = [[UIView alloc] initWithFrame:CGRectZero];
    _panelHolder.backgroundColor = UIColor.clearColor;
    _panelHolder.hidden = YES;
    _panelHolder.alpha = 0.0;
    WBWInstallShadow(_panelHolder, 26, 0.55, 22);
    [self addSubview:_panelHolder];
    WBWInstallGlass(_panelHolder, 26, WBWColor(17, 19, 25, 0.74));

    UIStackView *stack = [[UIStackView alloc] initWithFrame:CGRectZero];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentFill;
    stack.spacing = 0.0;
    [_panelHolder addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:_panelHolder.leadingAnchor constant:14],
        [stack.trailingAnchor constraintEqualToAnchor:_panelHolder.trailingAnchor constant:-14],
        [stack.topAnchor constraintEqualToAnchor:_panelHolder.topAnchor constant:14],
        [stack.bottomAnchor constraintEqualToAnchor:_panelHolder.bottomAnchor constant:-12],
    ]];

    // ---------- 头部 ----------
    UIStackView *header = [[UIStackView alloc] initWithFrame:CGRectZero];
    header.axis = UILayoutConstraintAxisHorizontal;
    header.alignment = UIStackViewAlignmentCenter;
    header.spacing = 9.0;

    WBWShieldView *headerShield = [[WBWShieldView alloc] initWithFrame:CGRectZero];
    headerShield.translatesAutoresizingMaskIntoConstraints = NO;
    [headerShield.widthAnchor constraintEqualToConstant:22].active = YES;
    [headerShield.heightAnchor constraintEqualToConstant:22].active = YES;

    UIStackView *nameStack = [[UIStackView alloc] initWithFrame:CGRectZero];
    nameStack.axis = UILayoutConstraintAxisVertical;
    nameStack.alignment = UIStackViewAlignmentLeading;
    nameStack.spacing = 2.0;
    [nameStack setContentHuggingPriority:UILayoutPriorityDefaultLow - 1 forAxis:UILayoutConstraintAxisHorizontal];

    UILabel *nameLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    nameLabel.text = @"万播系统";
    nameLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightBold];
    nameLabel.textColor = WBW_TEXT_MAIN;

    UILabel *subLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    subLabel.attributedText = [[NSAttributedString alloc]
        initWithString:@"WANBO LIVE"
            attributes:@{
                NSFontAttributeName: [UIFont systemFontOfSize:8.5 weight:UIFontWeightHeavy],
                NSForegroundColorAttributeName: WBWColor(94, 234, 212, 0.85),
                NSKernAttributeName: @1.7,
            }];
    [nameStack addArrangedSubview:nameLabel];
    [nameStack addArrangedSubview:subLabel];

    UIButton *closeButton = [UIButton buttonWithType:UIButtonTypeSystem];
    closeButton.translatesAutoresizingMaskIntoConstraints = NO;
    [closeButton setTitle:@"×" forState:UIControlStateNormal];
    closeButton.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightMedium];
    [closeButton setTitleColor:WBWColor(203, 213, 225, 1.0) forState:UIControlStateNormal];
    closeButton.backgroundColor = WBWColor(255, 255, 255, 0.08);
    closeButton.layer.cornerRadius = 14;
    closeButton.accessibilityLabel = @"收起";
    [closeButton.widthAnchor constraintEqualToConstant:28].active = YES;
    [closeButton.heightAnchor constraintEqualToConstant:28].active = YES;
    [closeButton addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];

    [header addArrangedSubview:headerShield];
    [header addArrangedSubview:nameStack];
    [header addArrangedSubview:closeButton];
    [stack addArrangedSubview:header];
    [stack setCustomSpacing:11 afterView:header];

    // ---------- 状态行 ----------
    UIView *statusBox = [[UIView alloc] initWithFrame:CGRectZero];
    statusBox.backgroundColor = WBWColor(255, 255, 255, 0.06);
    statusBox.layer.cornerRadius = 13;
    statusBox.layer.cornerCurve = kCACornerCurveContinuous;
    statusBox.layer.borderWidth = 1.0 / UIScreen.mainScreen.scale;
    statusBox.layer.borderColor = WBWColor(255, 255, 255, 0.08).CGColor;

    UIStackView *statusRow = [[UIStackView alloc] initWithFrame:CGRectZero];
    statusRow.translatesAutoresizingMaskIntoConstraints = NO;
    statusRow.axis = UILayoutConstraintAxisHorizontal;
    statusRow.alignment = UIStackViewAlignmentCenter;
    statusRow.spacing = 7.0;
    [statusBox addSubview:statusRow];
    [NSLayoutConstraint activateConstraints:@[
        [statusRow.leadingAnchor constraintEqualToAnchor:statusBox.leadingAnchor constant:10],
        [statusRow.trailingAnchor constraintEqualToAnchor:statusBox.trailingAnchor constant:-10],
        [statusRow.topAnchor constraintEqualToAnchor:statusBox.topAnchor constant:8],
        [statusRow.bottomAnchor constraintEqualToAnchor:statusBox.bottomAnchor constant:-8],
    ]];

    _statusDot = [[UIView alloc] initWithFrame:CGRectZero];
    _statusDot.translatesAutoresizingMaskIntoConstraints = NO;
    _statusDot.backgroundColor = WBW_ACCENT;
    _statusDot.layer.cornerRadius = 3.5;
    _statusDot.layer.shadowColor = WBW_ACCENT.CGColor;
    _statusDot.layer.shadowOpacity = 0.55;
    _statusDot.layer.shadowRadius = 3.0;
    _statusDot.layer.shadowOffset = CGSizeZero;
    [_statusDot.widthAnchor constraintEqualToConstant:7].active = YES;
    [_statusDot.heightAnchor constraintEqualToConstant:7].active = YES;

    _statusLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _statusLabel.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightSemibold];
    _statusLabel.textColor = WBW_TEXT_MAIN;
    _statusLabel.text = @"当前：待机";
    [_statusLabel setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [_statusLabel setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    UILabel *separator = [[UILabel alloc] initWithFrame:CGRectZero];
    separator.text = @"·";
    separator.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightMedium];
    separator.textColor = WBWColor(203, 213, 225, 0.35);
    [separator setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [separator setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    _detailLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _detailLabel.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightMedium];
    _detailLabel.textColor = WBWColor(203, 213, 225, 1.0);
    _detailLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [_detailLabel setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [_detailLabel setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];

    // 四格信号条
    UIView *meter = [[UIView alloc] initWithFrame:CGRectZero];
    meter.translatesAutoresizingMaskIntoConstraints = NO;
    [meter.widthAnchor constraintEqualToConstant:18].active = YES;
    [meter.heightAnchor constraintEqualToConstant:11].active = YES;
    [meter setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [meter setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    NSArray<NSNumber *> *barHeights = @[@4, @6, @9, @11];
    for (NSUInteger i = 0; i < barHeights.count; i++) {
        UIView *bar = [[UIView alloc] initWithFrame:CGRectZero];
        bar.translatesAutoresizingMaskIntoConstraints = NO;
        bar.backgroundColor = WBW_ACCENT_LIGHT;
        bar.alpha = 0.85;
        bar.layer.cornerRadius = 1.5;
        bar.userInteractionEnabled = NO;
        [meter addSubview:bar];
        [NSLayoutConstraint activateConstraints:@[
            [bar.leadingAnchor constraintEqualToAnchor:meter.leadingAnchor constant:(CGFloat)i * 5.0],
            [bar.bottomAnchor constraintEqualToAnchor:meter.bottomAnchor],
            [bar.widthAnchor constraintEqualToConstant:3],
            [bar.heightAnchor constraintEqualToConstant:barHeights[i].doubleValue],
        ]];
    }

    [statusRow addArrangedSubview:_statusDot];
    [statusRow addArrangedSubview:_statusLabel];
    [statusRow addArrangedSubview:separator];
    [statusRow addArrangedSubview:_detailLabel];
    [statusRow addArrangedSubview:meter];
    [stack addArrangedSubview:statusBox];
    [stack setCustomSpacing:11 afterView:statusBox];

    // ---------- 3×2 按钮 ----------
    _albumButton = [[WBWPanelButton alloc] initWithTitle:@"相册"
                                              systemImage:@"photo.on.rectangle"
                                                   action:WBWPanelActionAlbum
                                                   target:self
                                                  handler:@selector(buttonTapped:)];
    _sourceButton = [[WBWPanelButton alloc] initWithTitle:@"直连"
                                              systemImage:@"link"
                                                   action:WBWPanelActionSource
                                                   target:self
                                                  handler:@selector(buttonTapped:)];
    _mirrorButton = [[WBWPanelButton alloc] initWithTitle:@"镜像"
                                               systemImage:@"arrow.left.and.right"
                                                    action:WBWPanelActionMirror
                                                    target:self
                                                   handler:@selector(buttonTapped:)];
    _recordButton = [[WBWPanelButton alloc] initWithTitle:@"内录"
                                               systemImage:@"mic"
                                                    action:WBWPanelActionInternalRecord
                                                    target:self
                                                   handler:@selector(buttonTapped:)];
    _rotateButton = [[WBWPanelButton alloc] initWithTitle:@"旋转"
                                               systemImage:@"rotate.right"
                                                    action:WBWPanelActionRotate
                                                    target:self
                                                   handler:@selector(buttonTapped:)];
    _restoreButton = [[WBWPanelButton alloc] initWithTitle:@"恢复"
                                                systemImage:@"arrow.counterclockwise"
                                                     action:WBWPanelActionRestore
                                                     target:self
                                                    handler:@selector(buttonTapped:)];

    // 长按：相册 → 文件 App 选视频；直连/拉流 → 修改拉流地址
    UILongPressGestureRecognizer *albumLongPress =
        [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(buttonLongPressed:)];
    albumLongPress.minimumPressDuration = 0.45;
    [_albumButton addGestureRecognizer:albumLongPress];

    UILongPressGestureRecognizer *sourceLongPress =
        [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(buttonLongPressed:)];
    sourceLongPress.minimumPressDuration = 0.45;
    [_sourceButton addGestureRecognizer:sourceLongPress];

    _gridStack = [[UIStackView alloc] initWithFrame:CGRectZero];
    _gridStack.axis = UILayoutConstraintAxisVertical;
    _gridStack.alignment = UIStackViewAlignmentFill;
    _gridStack.distribution = UIStackViewDistributionFillEqually;
    _gridStack.spacing = 8.0;

    NSArray<NSArray<WBWPanelButton *> *> *rows = @[
        @[_albumButton, _sourceButton, _mirrorButton],
        @[_recordButton, _rotateButton, _restoreButton],
    ];
    for (NSArray<WBWPanelButton *> *buttons in rows) {
        UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:buttons];
        row.axis = UILayoutConstraintAxisHorizontal;
        row.alignment = UIStackViewAlignmentFill;
        row.distribution = UIStackViewDistributionFillEqually;
        row.spacing = 8.0;
        [row.heightAnchor constraintEqualToConstant:66].active = YES;
        [_gridStack addArrangedSubview:row];
    }
    [stack addArrangedSubview:_gridStack];
    [stack setCustomSpacing:11 afterView:_gridStack];

    // ---------- 底部提示 ----------
    UIView *footerLine = [[UIView alloc] initWithFrame:CGRectZero];
    footerLine.translatesAutoresizingMaskIntoConstraints = NO;
    footerLine.backgroundColor = WBWColor(255, 255, 255, 0.07);
    [footerLine.heightAnchor constraintEqualToConstant:1.0 / UIScreen.mainScreen.scale].active = YES;
    [stack addArrangedSubview:footerLine];
    [stack setCustomSpacing:9 afterView:footerLine];

    UIStackView *footerRow = [[UIStackView alloc] initWithFrame:CGRectZero];
    footerRow.axis = UILayoutConstraintAxisHorizontal;
    footerRow.alignment = UIStackViewAlignmentCenter;
    footerRow.spacing = 8.0;

    _footerOKLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _footerOKLabel.font = [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold];
    _footerOKLabel.textColor = WBW_ACCENT_LIGHT;
    _footerOKLabel.text = @"就绪";
    [_footerOKLabel setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [_footerOKLabel setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    _footerDetailLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _footerDetailLabel.font = [UIFont systemFontOfSize:11 weight:UIFontWeightMedium];
    _footerDetailLabel.textColor = WBW_TEXT_SECOND;
    _footerDetailLabel.text = @"无片源 · 待选择";
    _footerDetailLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [_footerDetailLabel setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];

    [footerRow addArrangedSubview:_footerOKLabel];
    [footerRow addArrangedSubview:_footerDetailLabel];
    [stack addArrangedSubview:footerRow];
}

#pragma mark - 公开方法

- (void)setStatusText:(NSString *)status detail:(NSString *)detail isError:(BOOL)isError {
    self.statusLabel.text = status ?: @"";
    self.detailLabel.text = detail ?: @"";
    UIColor *color = isError ? WBW_DANGER : WBW_ACCENT;
    self.statusDot.backgroundColor = color;
    self.statusDot.layer.shadowColor = color.CGColor;
    [self setNeedsLayout];
}

- (void)setFooterText:(NSString *)footer detail:(NSString *)footerDetail {
    self.footerOKLabel.text = footer ?: @"";
    self.footerDetailLabel.text = footerDetail ?: @"";
    [self setNeedsLayout];
}

- (void)setSourceIsRTSP:(BOOL)sourceIsRTSP {
    _sourceIsRTSP = sourceIsRTSP;
    if (sourceIsRTSP) {
        [self.sourceButton setTitle:@"拉流" systemImage:@"dot.radiowaves.left.and.right"];
    } else {
        [self.sourceButton setTitle:@"直连" systemImage:@"link"];
    }
    self.sourceButton.on = sourceIsRTSP;
}

- (void)setMirrorOn:(BOOL)mirrorOn {
    _mirrorOn = mirrorOn;
    self.mirrorButton.on = mirrorOn;
}

- (void)setRecordOn:(BOOL)recordOn {
    _recordOn = recordOn;
    [self.recordButton setTitle:(recordOn ? @"内录开" : @"内录") systemImage:@"mic"];
    self.recordButton.on = recordOn;
}

- (void)setLocked:(BOOL)locked {
    if (_locked == locked) return;
    _locked = locked;
    [self applyLockAppearance];
    if (locked) {
        [self setExpanded:NO animated:YES];
    }
}

- (void)applyLockAppearance {
    self.lockBadge.hidden = !self.locked;
    self.gridStack.alpha = self.locked ? 0.4 : 1.0;
    self.bubble.alpha = self.locked ? 0.86 : 1.0;
    self.bubble.accessibilityHint = self.locked ? @"输入卡密后可用" : @"展开控制面板";
}

- (void)setExpanded:(BOOL)expanded animated:(BOOL)animated {
    if (_isExpanded == expanded) return;
    _isExpanded = expanded;
    if (expanded) {
        self.panelHolder.hidden = NO;
        self.panelHolder.alpha = animated ? 0.0 : 1.0;
        [self setNeedsLayout];
        [self layoutIfNeeded];
        if (animated) {
            [UIView animateWithDuration:0.2
                                  delay:0
                                options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState
                             animations:^{
                                 self.panelHolder.alpha = 1.0;
                             }
                             completion:nil];
        }
    } else {
        if (animated) {
            __weak typeof(self) weakSelf = self;
            [UIView animateWithDuration:0.15
                                  delay:0
                                options:UIViewAnimationOptionCurveEaseIn | UIViewAnimationOptionBeginFromCurrentState
                             animations:^{
                                 weakSelf.panelHolder.alpha = 0.0;
                             }
                             completion:^(BOOL finished) {
                                 if (!weakSelf.isExpanded) {
                                     weakSelf.panelHolder.hidden = YES;
                                 }
                             }];
        } else {
            self.panelHolder.alpha = 0.0;
            self.panelHolder.hidden = YES;
        }
    }
}

- (void)collapse {
    [self setExpanded:NO animated:YES];
}

- (void)repositionForHostSize:(CGSize)hostSize {
    CGRect frame = self.frame;
    frame.size = hostSize;
    self.frame = frame;
    [self setNeedsLayout];
}

#pragma mark - 事件

- (void)bubbleTapped {
    if (self.locked) {
        if (self.onLockedTap) self.onLockedTap();
        return;
    }
    [self setExpanded:!self.isExpanded animated:YES];
}

- (void)closeTapped {
    [self setExpanded:NO animated:YES];
}

- (void)bubblePanned:(UIPanGestureRecognizer *)pan {
    if (pan.state == UIGestureRecognizerStateBegan) {
        self.hasPositionedBubble = YES;
        self.bubbleCenterY = CGRectGetMidY(self.bubbleHolder.frame);
    }
    CGPoint translation = [pan translationInView:self];
    [pan setTranslation:CGPointZero inView:self];
    self.bubbleCenterY += translation.y;
    [self layoutBubble];
}

- (void)buttonLongPressed:(UILongPressGestureRecognizer *)recognizer {
    if (recognizer.state != UIGestureRecognizerStateBegan) return;
    if (self.locked) {
        if (self.onLockedTap) self.onLockedTap();
        return;
    }
    WBWPanelButton *btn = [recognizer.view isKindOfClass:WBWPanelButton.class]
                              ? (WBWPanelButton *)recognizer.view
                              : nil;
    if (!btn) return;
    UIImpactFeedbackGenerator *feedback =
        [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    [feedback impactOccurred];
    if (btn.action == WBWPanelActionAlbum) {
        if (self.onAlbumLongPress) self.onAlbumLongPress();
    } else if (btn.action == WBWPanelActionSource) {
        if (self.onSourceLongPress) self.onSourceLongPress();
    }
}

- (void)buttonTapped:(WBWPanelButton *)sender {
    if (self.locked) {
        if (self.onLockedTap) self.onLockedTap();
        return;
    }
    UIImpactFeedbackGenerator *feedback = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [feedback impactOccurred];

    BOOL notify = YES;
    BOOL state = NO;
    switch (sender.action) {
        case WBWPanelActionAlbum:
            notify = YES;
            break;
        case WBWPanelActionSource:
            self.sourceIsRTSP = !self.sourceIsRTSP;
            state = self.sourceIsRTSP;
            break;
        case WBWPanelActionMirror:
            self.mirrorOn = !self.mirrorOn;
            state = self.mirrorOn;
            break;
        case WBWPanelActionInternalRecord:
            self.recordOn = !self.recordOn;
            state = self.recordOn;
            break;
        case WBWPanelActionRotate: {
            [UIView animateWithDuration:0.28
                                  delay:0
                                options:UIViewAnimationOptionCurveEaseInOut
                             animations:^{
                                 sender.iconView.transform = CGAffineTransformRotate(sender.iconView.transform, (CGFloat)M_PI_2);
                             }
                             completion:nil];
            break;
        }
        case WBWPanelActionRestore:
            break;
    }
    if (notify && self.onAction) {
        self.onAction(sender.action, state);
    }
}

#pragma mark - 布局

- (CGFloat)safeTop {
    CGFloat top = self.safeAreaInsets.top;
    return top > 1.0 ? top : 44.0;
}

- (CGFloat)safeBottom {
    CGFloat bottom = self.safeAreaInsets.bottom;
    return bottom > 1.0 ? bottom : 34.0;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.bounds.size.width < 1.0 || self.bounds.size.height < 1.0) return;
    [self layoutBubble];
    [self layoutPanel];
}

- (void)layoutBubble {
    CGFloat width = self.bounds.size.width;
    CGFloat height = self.bounds.size.height;
    CGFloat side = 58.0;
    CGFloat half = side / 2.0;

    if (!self.hasPositionedBubble) {
        self.hasPositionedBubble = YES;
        self.bubbleCenterY = [self safeTop] + 250.0;
    }
    CGFloat minY = [self safeTop] + 10.0 + half;
    CGFloat maxY = MAX(minY, height - [self safeBottom] - 10.0 - half);
    self.bubbleCenterY = MIN(MAX(self.bubbleCenterY, minY), maxY);

    CGRect holderFrame = CGRectMake(width - 12.0 - side, self.bubbleCenterY - half, side, side);
    if (!CGRectEqualToRect(self.bubbleHolder.frame, holderFrame)) {
        self.bubbleHolder.frame = holderFrame;
    }
    self.bubble.frame = self.bubbleHolder.bounds;
    CGFloat shieldSide = 26.0;
    self.bubbleShield.frame = CGRectMake((side - shieldSide) / 2.0, (side - shieldSide) / 2.0, shieldSide, shieldSide);
    self.lockBadge.frame = CGRectMake(side - 16.0 + 3.0, side - 16.0 + 3.0, 16.0, 16.0);
    UIView *lockIcon = [self.lockBadge viewWithTag:99];
    lockIcon.frame = CGRectMake((16.0 - 9.0) / 2.0, (16.0 - 9.0) / 2.0, 9.0, 9.0);
    [self.bubbleHolder bringSubviewToFront:self.lockBadge];
}

- (void)layoutPanel {
    if (self.panelHolder.hidden) return;
    CGFloat width = self.bounds.size.width;
    CGFloat height = self.bounds.size.height;
    CGFloat panelWidth = MIN(286.0, width - 24.0);
    CGSize fit = [self.panelHolder systemLayoutSizeFittingSize:CGSizeMake(panelWidth, UILayoutFittingCompressedSize.height)
                               withHorizontalFittingPriority:UILayoutPriorityRequired
                                     verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    CGFloat panelHeight = ceil(fit.height);
    CGFloat px = width - 12.0 - panelWidth;
    CGFloat py = [self safeTop] + 24.0;
    CGFloat maxBottom = height - [self safeBottom] - 12.0;
    if (py + panelHeight > maxBottom) {
        py = MAX([self safeTop] + 10.0, maxBottom - panelHeight);
    }
    CGRect frame = CGRectMake(px, py, panelWidth, panelHeight);
    if (!CGRectEqualToRect(self.panelHolder.frame, frame)) {
        self.panelHolder.frame = frame;
    }
}

#pragma mark - 触摸穿透

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (self.hidden || self.alpha <= 0.01 || !self.userInteractionEnabled) return nil;
    for (UIView *subview in [self.subviews reverseObjectEnumerator]) {
        if (subview.hidden || subview.alpha <= 0.01) continue;
        CGPoint converted = [self convertPoint:point toView:subview];
        UIView *hit = [subview hitTest:converted withEvent:event];
        if (hit) return hit;
    }
    return nil;
}

@end
