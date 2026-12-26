//
//  WBWActivationController.h
//  万播系统 · 方案 A「深色玻璃」授权弹窗
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface WBWActivationController : UIViewController

/// 是否显示“稍后”按钮（默认 YES）。无论是否允许稍后，未激活时都无法使用软件功能。
@property (nonatomic, assign) BOOL allowsLater;

/// 授权窗关闭后的回调：YES = 激活成功，NO = 点了“稍后”
@property (nonatomic, copy, nullable) void (^onFinish)(BOOL activated);

/// 以全屏覆盖方式弹出的实例
+ (instancetype)presentationController;

@end

NS_ASSUME_NONNULL_END
