//
//  WBWStyle.h
//  万播系统 · 方案 A「深色玻璃」设计变量与公共工厂
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

#define WBWColor(r, g, b, a) [UIColor colorWithRed:(r) / 255.0 green:(g) / 255.0 blue:(b) / 255.0 alpha:(a)]

// 主色 / 强调色
#define WBW_ACCENT        WBWColor(45, 212, 191, 1.0)    // #2dd4bf
#define WBW_ACCENT_LIGHT  WBWColor(94, 234, 212, 1.0)    // #5eead4
#define WBW_ACCENT_BLUE   WBWColor(56, 189, 248, 1.0)    // #38bdf8
#define WBW_DANGER        WBWColor(248, 113, 113, 1.0)   // #f87171
// 文字
#define WBW_TEXT_MAIN     WBWColor(248, 250, 252, 1.0)   // #f8fafc
#define WBW_TEXT_BODY     WBWColor(219, 226, 234, 1.0)   // #dbe2ea
#define WBW_TEXT_SECOND   WBWColor(148, 163, 184, 1.0)   // #94a3b8
#define WBW_TEXT_MUTED    WBWColor(124, 138, 156, 1.0)   // #7c8a9c

/// 深色毛玻璃底：给 host 铺一层铺满、自动随 host 尺寸变化的模糊层（剪圆角 + 1px 淡描边 + tint 色罩）。
/// 返回值为模糊层；层不拦截触摸。
FOUNDATION_EXPORT UIView *WBWInstallGlass(UIView *host, CGFloat cornerRadius, UIColor *tint);

/// 给视图加外阴影（不裁剪子视图，配合 WBWInstallGlass 使用）。
FOUNDATION_EXPORT void WBWInstallShadow(UIView *view, CGFloat radius, CGFloat opacity, CGFloat offsetY);

/// 授权弹窗里的胶囊按钮（高 42，圆角 13）。
FOUNDATION_EXPORT UIButton *WBWMakeAuthButton(NSString *title, BOOL primary, id _Nullable target, SEL _Nullable action);

NS_ASSUME_NONNULL_END
