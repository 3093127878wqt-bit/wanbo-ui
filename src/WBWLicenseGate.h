//
//  WBWLicenseGate.h
//  万播系统 · UI 闸门：未激活时弹出授权窗、阻止任何功能入口
//
//  用法：
//    1) 启动时：  if (![WBWLicenseGate ensureActivatedFrom:nil]) { /* 不要启动管线 */ }
//    2) 每个按钮 / 通知入口第一行： if (![WBWLicenseGate ensureActivatedFrom:hostVC]) return;
//    3) 面板上加锁： panel.locked = ![WBWLicenseGate isActivated];
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface WBWLicenseGate : NSObject

/// 当前是否已激活
+ (BOOL)isActivated;

/// 已激活返回 YES；未激活则弹出授权窗并返回 NO
+ (BOOL)ensureActivatedFrom:(nullable UIViewController *)host;

/// 主动弹出授权窗（避免重复弹窗）
+ (void)presentActivationFrom:(nullable UIViewController *)host
                  allowsLater:(BOOL)allowsLater
                   completion:(nullable void (^)(BOOL activated))completion;

/// 取当前最顶层可用的控制器
+ (nullable UIViewController *)topViewController;

@end

NS_ASSUME_NONNULL_END
