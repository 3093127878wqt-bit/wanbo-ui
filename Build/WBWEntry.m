#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "WBWPanelSchemeA.h"
#import "WBWLicenseGate.h"
#import "WBWLicenseManager.h"

// 悬浮窗：除了面板与悬浮球之外，所有触摸都要「穿透」到下面的抖音主窗口。
// 普通 UIWindow 的 rootViewController.view 铺满全屏（透明但仍然接收触摸），
// 会把抖音页面上所有点击都吃掉——表现就是「抖音点什么都没反应」。
// 这里重写 hitTest：命中的是窗口自身或空白的 root 视图时返回 nil，
// 事件就会继续下发给下面的抖音主窗口；命中面板/悬浮球时正常返回。
@interface WBWOverlayWindow : UIWindow
@end

@implementation WBWOverlayWindow

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    if (hit == nil || hit == self || hit == self.rootViewController.view) return nil;
    return hit;
}

@end

#pragma mark - 原插件引擎桥接（VCamFloatingPanel）

// 方案A外壳只负责「新界面 + 卡密」；真实的相册/直连/拉流/镜像/内录/旋转/恢复/文件
// 都在原来的 Cam_v3 插件里（VCamFloatingPanel / VCamStreamPipeline / VCamStreamConfig）。
// 把原插件 dylib 一起注入后，这里通过运行时找到它：
//   1) 压住它自己的悬浮球和面板（启动后 hide，并在它每次 layoutForState 后再 hide 一次）；
//     注意只压 bubble/panel，原插件的「预览/检测页」detectPage 挂在它自己窗口的根视图上，
//      仍然可见、可点（预览页的「开始/取消」就是原插件自己的按钮）。
//   2) 把方案A的 6 个按钮一一转发给原面板同名处理方法：
//      相册 albumTapped / 直连 transportTapped / 镜像 mirrorTapped /
//      内录 muteTapped / 旋转 rotateTapped / 恢复 restoreTapped。
//   3) 拉流：原版流程是「网络地址(IP+路径) → 预览 → 开始确认」。
//      原插件 networkTapped 弹出的输入框挂在它自己的窗口上，这里改成我们主动写偏好：
//      host/path/port/transport=rtsp/source=rtmp/enabled=YES → savePrefs: → detectTapped 预览。
//   4) 长按相册 → fileTapped（从「文件」App 选本地视频，原插件复制到沙盒后自动进预览）；
//      长按直连/拉流 → 修改拉流地址。
//   5) 卡密未授权/被停用/到期时，除了锁面板，还强制 restoreTapped 停掉已生效的引擎。
@interface WBWVCamPanelProxy : NSObject
+ (instancetype)shared;
- (void)layoutForState;
- (void)albumTapped;
- (void)fileTapped;
- (void)transportTapped;
- (void)mirrorTapped;
- (void)muteTapped;
- (void)rotateTapped;
- (void)restoreTapped;
- (void)detectTapped;
- (NSMutableDictionary *)loadPrefsMutable;
- (void)savePrefs:(NSDictionary *)prefs;
@property (nonatomic, strong) UIView *bubble;
@property (nonatomic, strong) UIView *panel;
@end

@interface WBWVCamConfigProxy : NSObject
+ (instancetype)loadFromPreferences;
+ (NSString *)preferencesPath;
- (BOOL)hasConfiguredSource;
- (BOOL)prefersUSB;
- (BOOL)muted;
- (BOOL)mirrored;
- (BOOL)isReplaceActive;
- (unsigned long)port;
- (NSString *)host;
- (NSString *)path;
- (NSString *)sourceTitle;
@end

static BOOL gWBWOriginalSwizzled = NO;

static WBWVCamPanelProxy *WBWOriginalPanel(void) {
    Class cls = NSClassFromString(@"VCamFloatingPanel");
    if (!cls) return nil;
    @try {
        return [(id)cls shared];
    } @catch (NSException *e) {
        return nil;
    }
}

static void WBWSuppressOriginalPanelUI(void) {
    Class cls = NSClassFromString(@"VCamFloatingPanel");
    if (!cls) return;

    if (!gWBWOriginalSwizzled) {
        SEL sel = NSSelectorFromString(@"layoutForState");
        Method m = class_getInstanceMethod(cls, sel);
        if (m) {
            IMP orig = method_getImplementation(m);
            IMP repl = imp_implementationWithBlock(^(id me) {
                ((void (*)(id, SEL))orig)(me, sel);
                @try {
                    WBWVCamPanelProxy *p = (WBWVCamPanelProxy *)me;
                    p.bubble.hidden = YES;
                    p.panel.hidden = YES;
                } @catch (NSException *e) {}
            });
            method_setImplementation(m, repl);
            gWBWOriginalSwizzled = YES;
        }
    }

    @try {
        WBWVCamPanelProxy *p = WBWOriginalPanel();
        if (p) {
            p.bubble.hidden = YES;
            p.panel.hidden = YES;
        }
    } @catch (NSException *e) {}
}

static NSString *WBWOriginalSourceTitle(void) {
    Class cfgCls = NSClassFromString(@"VCamStreamConfig");
    if (!cfgCls) return nil;
    @try {
        WBWVCamConfigProxy *cfg = [(id)cfgCls loadFromPreferences];
        if (cfg && ([cfg respondsToSelector:NSSelectorFromString(@"hasConfiguredSource")] ? [cfg hasConfiguredSource] : NO)) {
            return [cfg sourceTitle];
        }
    } @catch (NSException *e) {}
    return nil;
}

static WBWVCamConfigProxy *WBWOriginalConfig(void) {
    Class cfgCls = NSClassFromString(@"VCamStreamConfig");
    if (!cfgCls) return nil;
    @try {
        return [(id)cfgCls loadFromPreferences];
    } @catch (NSException *e) {
        return nil;
    }
}

// 直接读原插件的偏好文件（用于给地址输入框预填 IP/路径/端口）
static NSDictionary *WBWOriginalPrefsDictionary(void) {
    Class cfgCls = NSClassFromString(@"VCamStreamConfig");
    if (!cfgCls) return nil;
    @try {
        NSString *path = [(id)cfgCls preferencesPath];
        if (![path isKindOfClass:NSString.class] || path.length == 0) return nil;
        NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:path];
        return [d isKindOfClass:NSDictionary.class] ? d : nil;
    } @catch (NSException *e) {
        return nil;
    }
}

static unsigned long WBWPrefsPortValue(NSDictionary *prefs) {
    id obj = prefs[@"port"];
    unsigned long long v = 0;
    if ([obj isKindOfClass:NSNumber.class]) {
        v = [(NSNumber *)obj unsignedLongLongValue];
    } else if ([obj isKindOfClass:NSString.class]) {
        v = (unsigned long long)[(NSString *)obj longLongValue];
    }
    return v > 0 ? (unsigned long)v : 8554UL;
}

// 原插件的真实开关都保存在它的偏好配置里（VCamStreamConfig）：
//   prefersUSB -> 直连（USB）模式；muted -> 内录开；mirrored -> 镜像开。
// 每次调用完原插件的处理方法后重新读一遍，把方案A面板的开关状态对齐到引擎真实状态。
static void WBWSyncPanelFromOriginal(WBWPanelView *panel) {
    if (!panel) return;
    WBWVCamConfigProxy *cfg = WBWOriginalConfig();
    if (!cfg) return;
    @try {
        if ([cfg respondsToSelector:NSSelectorFromString(@"prefersUSB")]) {
            panel.sourceIsRTSP = !cfg.prefersUSB;
        }
        if ([cfg respondsToSelector:NSSelectorFromString(@"muted")]) {
            panel.recordOn = cfg.muted;
        }
        if ([cfg respondsToSelector:NSSelectorFromString(@"mirrored")]) {
            panel.mirrorOn = cfg.mirrored;
        }
    } @catch (NSException *e) {}
}

// 写入拉流地址并保存（与原件 networkTapped 点「预览」完全相同的偏好键）：
//   host / path / port（缺省 8554）/ transport=rtsp / source=rtmp / enabled=YES
static BOOL WBWApplyStreamAddress(WBWVCamPanelProxy *orig, NSString *host, NSString *streamPath) {
    if (!orig || host.length == 0) return NO;
    @try {
        NSMutableDictionary *prefs = [orig loadPrefsMutable];
        if (!prefs) return NO;
        prefs[@"host"] = host;
        prefs[@"path"] = streamPath.length ? streamPath : @"live/obs";
        NSDictionary *disk = WBWOriginalPrefsDictionary();
        unsigned long portVal = WBWPrefsPortValue(disk);
        prefs[@"port"] = @(portVal);
        prefs[@"transport"] = @"rtsp";
        prefs[@"source"] = @"rtmp";
        prefs[@"enabled"] = @YES;
        // 原来切过「直连」会留下 mediaTransport=usb，清掉它，否则仍按 USB 走
        if ([prefs[@"mediaTransport"] isKindOfClass:NSString.class]) {
            prefs[@"mediaTransport"] = @"rtsp";
        }
        [orig savePrefs:prefs];
        return YES;
    } @catch (NSException *e) {
        return NO;
    }
}

// 把拉流地址的输入框弹在我们自己的窗口上（原插件 networkTapped 的输入框挂在其被隐藏的窗口，
// 且外观不统一，这里复刻它的两栏：IP地址 + 路径，点「预览」后进入原插件预览页）
static void WBWPresentStreamAddressDialog(WBWPanelView *panel, WBWVCamPanelProxy *orig) {
    UIViewController *top = [WBWLicenseGate topViewController];
    if (!top || !orig) return;

    NSDictionary *prefs = WBWOriginalPrefsDictionary();
    NSString *oldHost = [prefs[@"host"] isKindOfClass:NSString.class] ? prefs[@"host"] : @"";
    NSString *oldPath = [prefs[@"path"] isKindOfClass:NSString.class] ? prefs[@"path"] : @"live/obs";

    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"拉流地址（RTSP）"
                         message:@"输入局域网内推流设备的 IP 地址与路径，点「预览」后等待画面"
                  preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"IP地址（如 192.168.1.10）";
        tf.keyboardType = UIKeyboardTypeNumbersAndPunctuation;
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
        tf.text = oldHost;
    }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"live/obs";
        tf.keyboardType = UIKeyboardTypeURL;
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
        tf.text = oldPath;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak WBWPanelView *weakPanel = panel;
    [alert addAction:[UIAlertAction actionWithTitle:@"预览" style:UIAlertActionStyleDefault
                                             handler:^(UIAlertAction *action) {
        NSCharacterSet *ws = NSCharacterSet.whitespaceAndNewlineCharacterSet;
        NSString *host = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:ws];
        NSString *path = [alert.textFields.lastObject.text stringByTrimmingCharactersInSet:ws];
        if (host.length == 0) {
            [weakPanel setStatusText:@"拉流：IP 地址不能为空" detail:@"请填写推流设备的 IP" isError:YES];
            return;
        }
        while ([path hasPrefix:@"/"]) path = [path substringFromIndex:1];
        if (path.length == 0) path = @"live/obs";

        BOOL ok = WBWApplyStreamAddress(orig, host, path);
        if (!ok) {
            [weakPanel setStatusText:@"拉流：保存地址失败" detail:nil isError:YES];
            return;
        }
        NSDictionary *disk = WBWOriginalPrefsDictionary();
        unsigned long portVal = WBWPrefsPortValue(disk);
        WBWSyncPanelFromOriginal(weakPanel);
        [weakPanel setStatusText:@"拉流：正在打开预览…"
                          detail:[NSString stringWithFormat:@"rtsp://%@:%lu/%@", host, portVal, path]
                         isError:NO];
        // 原件保存后也是异步调 detectTapped 打开预览页
        dispatch_async(dispatch_get_main_queue(), ^{
            @try {
                [orig detectTapped];
            } @catch (NSException *e) {}
        });
    }]];
    [top presentViewController:alert animated:YES completion:nil];
}

// 卡密无效（未激活/被停用/到期）时：除锁面板外，强制停掉原引擎已生效的画面替换/内录
static void WBWEnforceLockOnOriginalEngine(void) {
    if ([WBWLicenseGate isActivated]) return;
    WBWVCamPanelProxy *orig = WBWOriginalPanel();
    if (!orig) return;
    WBWVCamConfigProxy *cfg = WBWOriginalConfig();
    BOOL active = NO;
    if (cfg && [cfg respondsToSelector:NSSelectorFromString(@"isReplaceActive")]) {
        active = [cfg isReplaceActive];
    }
    if (!active) return;
    @try {
        [orig restoreTapped];
    } @catch (NSException *e) {}
}

// 独立外壳的入口：把方案A悬浮球面板挂到宿主 App 的最顶层窗口上。
// 说明：
//   - 本外壳 = 方案A界面 + 卡密锁；
//   - 真实功能（相册/文件/直连/拉流/镜像/内录/旋转/恢复相机）由同时注入的原 Cam_v3 dylib 提供；
//   - 原插件的悬浮球/面板会被自动隐藏，只保留它的引擎与「预览/选片」等能力。

static UIWindow *gWBWOverlayWindow = nil;
static WBWPanelView *gWBWPanel = nil;
static id gWBWObserver = nil;

static UIWindow *WBWKeyWindow(void) {
    UIWindow *fallback = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        UIWindowScene *ws = (UIWindowScene *)scene;
        for (UIWindow *w in ws.windows) {
            if (w.isKeyWindow) return w;
            if (!fallback && !w.hidden) fallback = w;
        }
    }
    return fallback;
}

static void WBWInstallOverlay(void) {
    if (gWBWOverlayWindow) return;

    UIWindow *keyWin = WBWKeyWindow();
    if (!keyWin || !keyWin.windowScene) return;

    gWBWOverlayWindow = [[WBWOverlayWindow alloc] initWithWindowScene:keyWin.windowScene];
    gWBWOverlayWindow.frame = keyWin.bounds;
    gWBWOverlayWindow.windowLevel = UIWindowLevelAlert + 1.0;
    gWBWOverlayWindow.backgroundColor = UIColor.clearColor;
    gWBWOverlayWindow.rootViewController = [[UIViewController alloc] init];
    gWBWOverlayWindow.rootViewController.view.backgroundColor = UIColor.clearColor;
    gWBWOverlayWindow.hidden = NO;

    gWBWPanel = [[WBWPanelView alloc] initWithHostSize:gWBWOverlayWindow.bounds.size];
    gWBWPanel.frame = gWBWOverlayWindow.bounds;
    gWBWPanel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [gWBWOverlayWindow addSubview:gWBWPanel];

    __weak WBWPanelView *weakPanel = gWBWPanel;

    // 功能按钮：转发给同进程里的原 Cam_v3 插件；没注入原插件时给出明确提示
    gWBWPanel.onAction = ^(WBWPanelAction action, BOOL on) {
        WBWVCamPanelProxy *orig = WBWOriginalPanel();
        NSLog(@"[WBW] action=%ld on=%d engine=%d", (long)action, on ? 1 : 0, orig != nil ? 1 : 0);
        switch (action) {
            case WBWPanelActionAlbum: {
                if (orig) {
                    [orig albumTapped];
                    [weakPanel setStatusText:@"相册：请选择视频" detail:nil isError:NO];
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)),
                                   dispatch_get_main_queue(), ^{
                        NSString *t = WBWOriginalSourceTitle();
                        if (t.length) {
                            [weakPanel setStatusText:[NSString stringWithFormat:@"相册：%@", t] detail:nil isError:NO];
                        }
                    });
                } else {
                    [weakPanel setStatusText:@"相册：原引擎未加载" detail:@"请同时注入原 Cam_v3 dylib" isError:YES];
                }
                break;
            }
            case WBWPanelActionSource: {
                if (!orig) {
                    [weakPanel setStatusText:@"直连/拉流：原引擎未加载" detail:@"请同时注入原 Cam_v3 dylib" isError:YES];
                    break;
                }
                WBWVCamConfigProxy *cfg = WBWOriginalConfig();
                BOOL usb = YES;
                if (cfg && [cfg respondsToSelector:NSSelectorFromString(@"prefersUSB")]) {
                    usb = [cfg prefersUSB];
                }
                if (usb) {
                    // 当前是直连(USB) → 切换到「拉流」：先填地址，再进原插件预览页
                    WBWPresentStreamAddressDialog(weakPanel, orig);
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)),
                                   dispatch_get_main_queue(), ^{
                        WBWSyncPanelFromOriginal(weakPanel);
                    });
                } else {
                    // 当前是拉流 → 切回「直连」：走原件 transportTapped（USB 直连预览）
                    [orig transportTapped];
                    [weakPanel setStatusText:@"直连：正在打开预览…" detail:@"USB 素材" isError:NO];
                    WBWSyncPanelFromOriginal(weakPanel);
                }
                break;
            }
            case WBWPanelActionMirror:
                if (orig) {
                    [orig mirrorTapped];
                    WBWSyncPanelFromOriginal(weakPanel);
                } else {
                    weakPanel.mirrorOn = on;
                    [weakPanel setStatusText:@"镜像：原引擎未加载" detail:@"请同时注入原 Cam_v3 dylib" isError:YES];
                }
                break;
            case WBWPanelActionInternalRecord:
                if (orig) {
                    // 内录开关就是原面板的 muteTapped（切换 muted：素材声替换麦克风 / 内录开）
                    [orig muteTapped];
                    WBWSyncPanelFromOriginal(weakPanel);
                    [weakPanel setStatusText:(weakPanel.recordOn ? @"内录：开" : @"内录：关") detail:nil isError:NO];
                } else {
                    weakPanel.recordOn = on;
                    [weakPanel setStatusText:@"内录：原引擎未加载" detail:@"请同时注入原 Cam_v3 dylib" isError:YES];
                }
                break;
            case WBWPanelActionRotate:
                if (orig) {
                    [orig rotateTapped];
                    WBWSyncPanelFromOriginal(weakPanel);
                } else {
                    [weakPanel setStatusText:@"旋转：原引擎未加载" detail:nil isError:YES];
                }
                break;
            case WBWPanelActionRestore:
                if (orig) {
                    [orig restoreTapped];
                    WBWSyncPanelFromOriginal(weakPanel);
                    [weakPanel setStatusText:@"已恢复原相机" detail:nil isError:NO];
                } else {
                    [weakPanel setStatusText:@"恢复原相机：原引擎未加载" detail:nil isError:YES];
                }
                break;
        }
    };

    // 长按相册 → 从「文件」App / iCloud Drive 选本地视频（原件 fileTapped）
    gWBWPanel.onAlbumLongPress = ^{
        WBWVCamPanelProxy *orig = WBWOriginalPanel();
        if (orig) {
            [orig fileTapped];
            [weakPanel setStatusText:@"文件：请选择本地视频" detail:nil isError:NO];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                NSString *t = WBWOriginalSourceTitle();
                if (t.length) {
                    [weakPanel setStatusText:[NSString stringWithFormat:@"文件：%@", t] detail:nil isError:NO];
                }
            });
        } else {
            [weakPanel setStatusText:@"文件：原引擎未加载" detail:@"请同时注入原 Cam_v3 dylib" isError:YES];
        }
    };

    // 长按直连/拉流 → 随时修改拉流地址（预填当前 IP/路径）
    gWBWPanel.onSourceLongPress = ^{
        WBWVCamPanelProxy *orig = WBWOriginalPanel();
        if (orig) {
            WBWPresentStreamAddressDialog(weakPanel, orig);
        } else {
            [weakPanel setStatusText:@"拉流地址：原引擎未加载" detail:nil isError:YES];
        }
    };

    gWBWPanel.onLockedTap = ^{
        UIViewController *host = [WBWLicenseGate topViewController];
        [WBWLicenseGate presentActivationFrom:host allowsLater:YES completion:^(BOOL activated) {
            weakPanel.locked = !activated;
            if (activated) {
                [weakPanel setFooterText:@"已激活" detail:nil];
            } else {
                WBWEnforceLockOnOriginalEngine();
            }
        }];
    };

    gWBWPanel.locked = ![WBWLicenseGate isActivated];
    [gWBWPanel setFooterText:(gWBWPanel.locked ? @"未授权" : @"就绪")
                      detail:(gWBWPanel.locked ? @"请输入卡密激活" : nil)];
    // 启动时先把面板上的 直连/内录/镜像 开关对齐到原引擎当前的真实配置
    WBWSyncPanelFromOriginal(gWBWPanel);

    // 授权状态变化（激活 / 被停用 / 过期）时同步上锁，并强制停掉原引擎
    gWBWObserver = [[NSNotificationCenter defaultCenter]
        addObserverForName:WBWLicenseStateDidChangeNotification
                    object:nil
                     queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *note) {
        BOOL active = [WBWLicenseGate isActivated];
        weakPanel.locked = !active;
        if (active) {
            [weakPanel setFooterText:@"就绪" detail:nil];
        } else {
            NSString *reason = [WBWLicenseManager sharedManager].lastFailureMessage;
            [weakPanel setFooterText:@"未授权" detail:(reason.length ? reason : @"请输入卡密激活")];
            WBWEnforceLockOnOriginalEngine();
        }
    }];
}

__attribute__((constructor)) static void WBWEntryInit(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[WBWLicenseManager sharedManager] refreshRevocationListWithCompletion:nil];
        [[WBWLicenseManager sharedManager] revalidateIfNeeded];
        WBWEnforceLockOnOriginalEngine();

        WBWSuppressOriginalPanelUI();
        // 原插件是异步安装悬浮窗的，晚一点再压一次，确保它自己的球不会露出来
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            WBWSuppressOriginalPanelUI();
            WBWEnforceLockOnOriginalEngine();
        });

        [[NSNotificationCenter defaultCenter]
            addObserverForName:UIApplicationDidBecomeActiveNotification
                        object:nil
                         queue:NSOperationQueue.mainQueue
                    usingBlock:^(NSNotification *note) {
            WBWInstallOverlay();
            WBWSuppressOriginalPanelUI();
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                WBWSuppressOriginalPanelUI();
                WBWEnforceLockOnOriginalEngine();
            });
            if (gWBWPanel) {
                gWBWPanel.locked = ![WBWLicenseGate isActivated];
                WBWSyncPanelFromOriginal(gWBWPanel);
            }
        }];
        WBWInstallOverlay();
    });
}
