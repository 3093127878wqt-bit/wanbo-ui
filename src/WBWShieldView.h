//
//  WBWShieldView.h
//  万播系统徽标：渐变盾牌 + 白色对勾（对应方案 A 原型里的 #i-shield）
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface WBWShieldView : UIView

/// 渐变起止色，默认 #5eead4 → #38bdf8
@property (nonatomic, strong, null_resettable) UIColor *tintTop;
@property (nonatomic, strong, null_resettable) UIColor *tintBottom;

@end

NS_ASSUME_NONNULL_END
