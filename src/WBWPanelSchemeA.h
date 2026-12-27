//
//  WBWPanelSchemeA.h
//  万播系统 · 方案 A「深色玻璃」悬浮球 + 控制面板（3×2 网格）
//
//  用法：
//    WBWPanelView *panel = [[WBWPanelView alloc] initWithHostSize:window.bounds.size];
//    panel.onAction = ^(WBWPanelAction action, BOOL on) { ... 调原有管线 ... };
//    panel.onLockedTap = ^{ [WBWLicenseGate ensureActivatedFrom:nil]; };
//    panel.locked = ![WBWLicenseGate isActivated];
//    [overlayWindow addSubview:panel];
//    window 尺寸变化时调用 [panel repositionForHostSize:window.bounds.size];
//
//  说明：本视图是覆盖整个宿主窗口的透明层，hitTest 只会命中悬浮球和面板本身，
//        其余区域的触摸会穿透给下层（抖音画面 / 控制栏）。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, WBWPanelAction) {
    WBWPanelActionAlbum = 0,        // 相册
    WBWPanelActionSource,           // 直连 / 拉流（on = 是否切到拉流）
    WBWPanelActionMirror,           // 镜像（on = 开）
    WBWPanelActionInternalRecord,   // 内录（on = 内录开）
    WBWPanelActionRotate,           // 旋转
    WBWPanelActionRestore,          // 恢复原相机
};

@interface WBWPanelView : UIView

/// 按钮回调（on 仅对 Source / Mirror / InternalRecord 有意义）
@property (nonatomic, copy, nullable) void (^onAction)(WBWPanelAction action, BOOL on);
/// 长按「相册」：打开「文件」App 选择本地视频（原插件 fileTapped）
@property (nonatomic, copy, nullable) void (^onAlbumLongPress)(void);
/// 长按「直连/拉流」：修改拉流地址（IP + 路径）
@property (nonatomic, copy, nullable) void (^onSourceLongPress)(void);
/// 锁定状态下点到悬浮球或任意按钮时触发（通常用来弹授权窗）
@property (nonatomic, copy, nullable) void (^onLockedTap)(void);

@property (nonatomic, readonly) BOOL isExpanded;
/// 未授权锁定：悬浮球显示锁标，面板按钮变暗且不生效
@property (nonatomic, assign) BOOL locked;
/// 片源按钮显示「直连」还是「拉流」
@property (nonatomic, assign) BOOL sourceIsRTSP;
@property (nonatomic, assign) BOOL mirrorOn;
@property (nonatomic, assign) BOOL recordOn;

- (instancetype)initWithHostSize:(CGSize)hostSize;

- (void)setExpanded:(BOOL)expanded animated:(BOOL)animated;
- (void)collapse;

/// 状态行：status 形如「当前：直连」，detail 形如「USB 素材已接管」
- (void)setStatusText:(NSString *)status detail:(nullable NSString *)detail isError:(BOOL)isError;
/// 底部提示：footer 形如「就绪」「未授权」，footerDetail 形如「无片源 · 待选择」
- (void)setFooterText:(NSString *)footer detail:(nullable NSString *)footerDetail;

/// 宿主尺寸变化时调用（横竖屏切换、分辨率变化）
- (void)repositionForHostSize:(CGSize)hostSize;

@end

NS_ASSUME_NONNULL_END
