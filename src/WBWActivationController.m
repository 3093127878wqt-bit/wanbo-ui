//
//  WBWActivationController.m
//

#import "WBWActivationController.h"
#import "WBWLicenseManager.h"
#import "WBWStyle.h"
#import "WBWShieldView.h"

@interface WBWActivationController () <UITextFieldDelegate>
@property (nonatomic, strong) UIView *dimView;
@property (nonatomic, strong) UITapGestureRecognizer *dimTap;
@property (nonatomic, strong) UIView *cardView;
@property (nonatomic, strong) UIView *fieldContainer;
@property (nonatomic, strong) UITextField *keyField;
@property (nonatomic, strong) UIButton *pasteButton;
@property (nonatomic, strong) UILabel *deviceLabel;
@property (nonatomic, strong, getter=deviceCodeCopyButton) UIButton *copyButton;
@property (nonatomic, strong) UILabel *errorLabel;
@property (nonatomic, strong) UIStackView *actionsStack;
@property (nonatomic, strong) UIButton *laterButton;
@property (nonatomic, strong) UIButton *activateButton;
@property (nonatomic, strong) NSLayoutConstraint *cardCenterY;
@property (nonatomic, strong) NSLayoutConstraint *cardWidthConstraint;
@property (nonatomic, assign) BOOL activating;
@end

@implementation WBWActivationController

+ (instancetype)presentationController {
    WBWActivationController *controller = [[self alloc] initWithNibName:nil bundle:nil];
    controller.modalPresentationStyle = UIModalPresentationOverFullScreen;
    controller.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    return controller;
}

- (instancetype)initWithNibName:(NSString *)nibNameOrNil bundle:(NSBundle *)nibBundleOrNil {
    self = [super initWithNibName:nibNameOrNil bundle:nibBundleOrNil];
    if (self) {
        _allowsLater = YES;
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.clearColor;
    [self buildUI];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(keyboardWillChangeFrame:)
                                                 name:UIKeyboardWillChangeFrameNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(keyboardWillHide:)
                                                 name:UIKeyboardWillHideNotification
                                               object:nil];
}

#pragma mark - UI

- (void)buildUI {
    UIVisualEffectView *dimBlur = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleDark]];
    dimBlur.translatesAutoresizingMaskIntoConstraints = NO;
    dimBlur.userInteractionEnabled = NO;
    [self.view addSubview:dimBlur];

    _dimView = [[UIView alloc] initWithFrame:CGRectZero];
    _dimView.translatesAutoresizingMaskIntoConstraints = NO;
    _dimView.backgroundColor = WBWColor(4, 8, 15, 0.55);
    [self.view addSubview:_dimView];
    _dimTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dimTapped)];
    [_dimView addGestureRecognizer:_dimTap];

    _cardView = [[UIView alloc] initWithFrame:CGRectZero];
    _cardView.translatesAutoresizingMaskIntoConstraints = NO;
    _cardView.backgroundColor = UIColor.clearColor;
    WBWInstallShadow(_cardView, 30, 0.6, 18);
    [self.view addSubview:_cardView];
    WBWInstallGlass(_cardView, 26, WBWColor(19, 22, 30, 0.72));

    // 宽度在 viewWillLayoutSubviews 里按屏幕宽度取 min(326, 屏宽 - 44)
    _cardWidthConstraint = [_cardView.widthAnchor constraintEqualToConstant:326];
    _cardCenterY = [_cardView.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor constant:-20];

    [NSLayoutConstraint activateConstraints:@[
        [dimBlur.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [dimBlur.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [dimBlur.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [dimBlur.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [_dimView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_dimView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_dimView.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [_dimView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [_cardView.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [_cardView.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.view.leadingAnchor constant:22],
        [_cardView.trailingAnchor constraintLessThanOrEqualToAnchor:self.view.trailingAnchor constant:-22],
        _cardWidthConstraint,
        _cardCenterY,
    ]];

    UIStackView *stack = [[UIStackView alloc] initWithFrame:CGRectZero];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentFill;
    stack.spacing = 0.0;
    [_cardView addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:_cardView.leadingAnchor constant:18],
        [stack.trailingAnchor constraintEqualToAnchor:_cardView.trailingAnchor constant:-18],
        [stack.topAnchor constraintEqualToAnchor:_cardView.topAnchor constant:20],
        [stack.bottomAnchor constraintEqualToAnchor:_cardView.bottomAnchor constant:-16],
    ]];

    // 徽标
    UIView *shieldWrap = [[UIView alloc] initWithFrame:CGRectZero];
    shieldWrap.translatesAutoresizingMaskIntoConstraints = NO;
    [shieldWrap.heightAnchor constraintEqualToConstant:36].active = YES;
    WBWShieldView *shield = [[WBWShieldView alloc] initWithFrame:CGRectZero];
    shield.translatesAutoresizingMaskIntoConstraints = NO;
    [shieldWrap addSubview:shield];
    [NSLayoutConstraint activateConstraints:@[
        [shield.centerXAnchor constraintEqualToAnchor:shieldWrap.centerXAnchor],
        [shield.centerYAnchor constraintEqualToAnchor:shieldWrap.centerYAnchor],
        [shield.widthAnchor constraintEqualToConstant:36],
        [shield.heightAnchor constraintEqualToConstant:36],
    ]];

    // 标题 / 副标题
    UILabel *titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    titleLabel.text = @"万播系统授权";
    titleLabel.font = [UIFont systemFontOfSize:16.5 weight:UIFontWeightBold];
    titleLabel.textColor = WBW_TEXT_MAIN;
    titleLabel.textAlignment = NSTextAlignmentCenter;

    UILabel *subLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    subLabel.text = @"请输入卡密激活当前设备";
    subLabel.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightRegular];
    subLabel.textColor = WBW_TEXT_SECOND;
    subLabel.textAlignment = NSTextAlignmentCenter;

    // 卡密输入
    _fieldContainer = [[UIView alloc] initWithFrame:CGRectZero];
    _fieldContainer.backgroundColor = WBWColor(255, 255, 255, 0.06);
    _fieldContainer.layer.cornerRadius = 13;
    _fieldContainer.layer.cornerCurve = kCACornerCurveContinuous;
    _fieldContainer.layer.borderWidth = 1.0 / UIScreen.mainScreen.scale;
    _fieldContainer.layer.borderColor = WBWColor(255, 255, 255, 0.12).CGColor;
    [_fieldContainer.heightAnchor constraintEqualToConstant:42].active = YES;

    _keyField = [[UITextField alloc] initWithFrame:CGRectZero];
    _keyField.translatesAutoresizingMaskIntoConstraints = NO;
    _keyField.font = [UIFont monospacedSystemFontOfSize:10.5 weight:UIFontWeightMedium];
    _keyField.textColor = WBWColor(226, 232, 240, 1.0);
    _keyField.tintColor = WBW_ACCENT;
    _keyField.attributedPlaceholder = [[NSAttributedString alloc]
        initWithString:@"WBXT-XXXXX-XXXXX-XXXXX…"
            attributes:@{
                NSForegroundColorAttributeName: WBW_TEXT_MUTED,
                NSFontAttributeName: [UIFont monospacedSystemFontOfSize:10.5 weight:UIFontWeightMedium],
            }];
    _keyField.autocapitalizationType = UITextAutocapitalizationTypeAllCharacters;
    _keyField.autocorrectionType = UITextAutocorrectionTypeNo;
    _keyField.spellCheckingType = UITextSpellCheckingTypeNo;
    _keyField.smartQuotesType = UITextSmartQuotesTypeNo;
    _keyField.smartDashesType = UITextSmartDashesTypeNo;
    _keyField.returnKeyType = UIReturnKeyDone;
    _keyField.clearButtonMode = UITextFieldViewModeWhileEditing;
    _keyField.delegate = self;
    [_fieldContainer addSubview:_keyField];

    _pasteButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _pasteButton.translatesAutoresizingMaskIntoConstraints = NO;
    [_pasteButton setTitle:@"粘贴" forState:UIControlStateNormal];
    _pasteButton.titleLabel.font = [UIFont systemFontOfSize:10.5 weight:UIFontWeightBold];
    [_pasteButton setTitleColor:WBW_ACCENT_LIGHT forState:UIControlStateNormal];
    [_pasteButton addTarget:self action:@selector(pasteTapped) forControlEvents:UIControlEventTouchUpInside];
    [_fieldContainer addSubview:_pasteButton];

    [NSLayoutConstraint activateConstraints:@[
        [_keyField.leadingAnchor constraintEqualToAnchor:_fieldContainer.leadingAnchor constant:12],
        [_keyField.centerYAnchor constraintEqualToAnchor:_fieldContainer.centerYAnchor],
        [_keyField.trailingAnchor constraintEqualToAnchor:_pasteButton.leadingAnchor constant:-8],
        [_pasteButton.trailingAnchor constraintEqualToAnchor:_fieldContainer.trailingAnchor constant:-10],
        [_pasteButton.centerYAnchor constraintEqualToAnchor:_fieldContainer.centerYAnchor],
        [_pasteButton.heightAnchor constraintEqualToConstant:32],
    ]];

    // 设备码
    UIView *deviceRow = [[UIView alloc] initWithFrame:CGRectZero];
    deviceRow.translatesAutoresizingMaskIntoConstraints = NO;
    [deviceRow.heightAnchor constraintEqualToConstant:26].active = YES;

    _deviceLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _deviceLabel.translatesAutoresizingMaskIntoConstraints = NO;
    _deviceLabel.font = [UIFont monospacedSystemFontOfSize:10.5 weight:UIFontWeightMedium];
    _deviceLabel.textColor = WBW_TEXT_MUTED;
    _deviceLabel.text = [NSString stringWithFormat:@"设备码 %@", WBWLicenseManager.sharedManager.deviceCode];
    _deviceLabel.adjustsFontSizeToFitWidth = YES;
    _deviceLabel.minimumScaleFactor = 0.8;
    [deviceRow addSubview:_deviceLabel];

    _copyButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _copyButton.translatesAutoresizingMaskIntoConstraints = NO;
    [_copyButton setTitle:@"复制设备码" forState:UIControlStateNormal];
    _copyButton.titleLabel.font = [UIFont systemFontOfSize:10.5 weight:UIFontWeightBold];
    [_copyButton setTitleColor:WBW_ACCENT_LIGHT forState:UIControlStateNormal];
    [_copyButton addTarget:self action:@selector(copyDeviceCode) forControlEvents:UIControlEventTouchUpInside];
    [_copyButton setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [deviceRow addSubview:_copyButton];

    [NSLayoutConstraint activateConstraints:@[
        [_deviceLabel.leadingAnchor constraintEqualToAnchor:deviceRow.leadingAnchor constant:2],
        [_deviceLabel.centerYAnchor constraintEqualToAnchor:deviceRow.centerYAnchor],
        [_deviceLabel.trailingAnchor constraintLessThanOrEqualToAnchor:_copyButton.leadingAnchor constant:-8],
        [_copyButton.trailingAnchor constraintEqualToAnchor:deviceRow.trailingAnchor constant:-2],
        [_copyButton.centerYAnchor constraintEqualToAnchor:deviceRow.centerYAnchor],
        [_copyButton.heightAnchor constraintEqualToConstant:26],
    ]];

    // 错误提示
    _errorLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _errorLabel.font = [UIFont systemFontOfSize:11 weight:UIFontWeightMedium];
    _errorLabel.textColor = WBW_DANGER;
    _errorLabel.textAlignment = NSTextAlignmentCenter;
    _errorLabel.numberOfLines = 0;
    _errorLabel.hidden = YES;

    // 按钮
    _laterButton = WBWMakeAuthButton(@"稍后", NO, self, @selector(laterTapped));
    _activateButton = WBWMakeAuthButton(@"激活", YES, self, @selector(activateTapped));
    _actionsStack = [[UIStackView alloc] initWithArrangedSubviews:@[_laterButton, _activateButton]];
    _actionsStack.axis = UILayoutConstraintAxisHorizontal;
    _actionsStack.spacing = 8.0;
    _actionsStack.distribution = UIStackViewDistributionFillEqually;
    _actionsStack.alignment = UIStackViewAlignmentFill;

    [stack addArrangedSubview:shieldWrap];
    [stack setCustomSpacing:10 afterView:shieldWrap];
    [stack addArrangedSubview:titleLabel];
    [stack setCustomSpacing:4 afterView:titleLabel];
    [stack addArrangedSubview:subLabel];
    [stack setCustomSpacing:14 afterView:subLabel];
    [stack addArrangedSubview:_fieldContainer];
    [stack setCustomSpacing:8 afterView:_fieldContainer];
    [stack addArrangedSubview:deviceRow];
    [stack setCustomSpacing:8 afterView:deviceRow];
    [stack addArrangedSubview:_errorLabel];
    [stack setCustomSpacing:12 afterView:_errorLabel];
    [stack addArrangedSubview:_actionsStack];

    // 若上次复核因「卡密已被停用 / 已过期 / 绑定不符」等原因失效，打开授权窗就把原因直接显示为红字
    NSString *failureHint = WBWLicenseManager.sharedManager.lastFailureMessage;
    if (failureHint.length > 0) {
        self.errorLabel.text = failureHint;
        self.errorLabel.hidden = NO;
    }

    [self applyAllowsLater];
}

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    CGFloat available = CGRectGetWidth(self.view.bounds) - 44.0;
    CGFloat width = MAX(220.0, MIN(326.0, available));
    if (fabs(self.cardWidthConstraint.constant - width) > 0.5) {
        self.cardWidthConstraint.constant = width;
    }
}

- (void)applyAllowsLater {
    _laterButton.hidden = !_allowsLater;
    _dimTap.enabled = _allowsLater;
}

- (void)setAllowsLater:(BOOL)allowsLater {
    _allowsLater = allowsLater;
    if (self.isViewLoaded) {
        [self applyAllowsLater];
    }
}

#pragma mark - 交互

- (void)showError:(NSString *)message {
    self.errorLabel.text = message;
    self.errorLabel.hidden = (message.length == 0);
    if (message.length > 0) {
        [self shakeCard];
        UINotificationFeedbackGenerator *generator = [[UINotificationFeedbackGenerator alloc] init];
        [generator notificationOccurred:UINotificationFeedbackTypeError];
    }
}

- (void)shakeCard {
    CAKeyframeAnimation *animation = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.x"];
    animation.values = @[@0, @-9, @8, @-6, @5, @-3, @0];
    animation.duration = 0.38;
    animation.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    [self.cardView.layer addAnimation:animation forKey:@"wbw.shake"];
}

- (void)pasteTapped {
    NSString *text = UIPasteboard.generalPasteboard.string;
    if (text.length == 0) {
        [self showError:@"剪贴板里没有内容"];
        return;
    }
    self.keyField.text = text;
    self.errorLabel.hidden = YES;
}

- (void)copyDeviceCode {
    NSString *code = WBWLicenseManager.sharedManager.deviceCode;
    UIPasteboard.generalPasteboard.string = code;
    [self.copyButton setTitle:@"已复制" forState:UIControlStateNormal];
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf.copyButton setTitle:@"复制设备码" forState:UIControlStateNormal];
    });
}

- (void)laterTapped {
    [self finishWithActivated:NO];
}

- (void)dimTapped {
    if (self.allowsLater) {
        [self finishWithActivated:NO];
    }
}

- (void)activateTapped {
    if (self.activating) return;
    [self.view endEditing:YES];

    NSError *error = nil;
    BOOL ok = [WBWLicenseManager.sharedManager activateWithKey:self.keyField.text error:&error];
    if (!ok) {
        [self showError:error.localizedDescription ?: @"激活失败，请检查卡密"];
        return;
    }
    self.activating = YES;
    self.errorLabel.hidden = YES;
    UINotificationFeedbackGenerator *generator = [[UINotificationFeedbackGenerator alloc] init];
    [generator notificationOccurred:UINotificationFeedbackTypeSuccess];
    [self finishWithActivated:YES];
}

- (void)finishWithActivated:(BOOL)activated {
    void (^callback)(BOOL) = self.onFinish;
    self.onFinish = nil;
    UIViewController *presenter = self.presentingViewController;
    if (presenter) {
        [presenter dismissViewControllerAnimated:YES completion:^{
            if (callback) callback(activated);
        }];
    } else {
        if (callback) callback(activated);
    }
}

#pragma mark - UITextFieldDelegate

- (BOOL)textField:(UITextField *)textField
    shouldChangeCharactersInRange:(NSRange)range
                replacementString:(NSString *)string {
    self.errorLabel.hidden = YES;
    return YES;
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [self activateTapped];
    return YES;
}

#pragma mark - 键盘

- (void)keyboardWillChangeFrame:(NSNotification *)notification {
    if (!self.isViewLoaded || self.view.window == nil) return;
    CGRect keyboardScreen = [notification.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    CGRect keyboard = [self.view convertRect:keyboardScreen fromView:nil];
    CGFloat viewMidY = CGRectGetMidY(self.view.bounds) - 20.0;
    CGFloat cardHeight = self.cardView.bounds.size.height;
    CGFloat cardBottom = viewMidY + cardHeight / 2.0;
    CGFloat overlap = cardBottom + 14.0 - CGRectGetMinY(keyboard);
    CGFloat maxShift = MAX(0.0, (viewMidY - cardHeight / 2.0) - 12.0);
    CGFloat shift = MIN(MAX(0.0, overlap), maxShift);
    NSTimeInterval duration = [notification.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    [UIView animateWithDuration:duration
                          delay:0
                        options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
                         self.cardView.transform = CGAffineTransformMakeTranslation(0, -shift);
                     }
                     completion:nil];
}

- (void)keyboardWillHide:(NSNotification *)notification {
    NSTimeInterval duration = [notification.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    [UIView animateWithDuration:duration
                          delay:0
                        options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
                         self.cardView.transform = CGAffineTransformIdentity;
                     }
                     completion:nil];
}

@end
