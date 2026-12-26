#import <UIKit/UIKit.h>
#import "WBWPanelSchemeA.h"
#import "WBWLicenseGate.h"
#import "WBWLicenseManager.h"

// 独立外壳的入口：把方案A悬浮球面板挂到宿主 App 的最顶层窗口上。
// 说明：
//   - 只靠本文件+src/ 编译出来的是「方案A界面 + 卡密锁」独立外壳；
//   - 6 个按钮目前只打日志，尚未接入原 Cam_v3 插件的 VCam 功能；
//   - 同时注入原 Cam_v3 dylib 会出现两个悬浮球，测试本外壳时请单独注入。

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

    gWBWOverlayWindow = [[UIWindow alloc] initWithWindowScene:keyWin.windowScene];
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

    // 功能按钮：这里目前只是占位，接入原插件功能时替换成真实调用
    gWBWPanel.onAction = ^(WBWPanelAction action, BOOL on) {
        NSLog(@"[WBW] action=%ld on=%d (尚未接入原插件功能)", (long)action, on ? 1 : 0);
        if (action == WBWPanelActionAlbum) {
            [weakPanel setStatusText:@"相册（待接入）" detail:nil isError:NO];
        } else if (action == WBWPanelActionSource) {
            weakPanel.sourceIsRTSP = on;
            [weakPanel setStatusText:(on ? @"当前：拉流" : @"当前：直连") detail:nil isError:NO];
        } else if (action == WBWPanelActionMirror) {
            weakPanel.mirrorOn = on;
        } else if (action == WBWPanelActionInternalRecord) {
            weakPanel.recordOn = on;
        } else if (action == WBWPanelActionRestore) {
            [weakPanel setStatusText:@"恢复原相机（待接入）" detail:nil isError:NO];
        }
    };

    gWBWPanel.onLockedTap = ^{
        UIViewController *host = [WBWLicenseGate topViewController];
        [WBWLicenseGate presentActivationFrom:host allowsLater:YES completion:^(BOOL activated) {
            weakPanel.locked = !activated;
            if (activated) {
                [weakPanel setFooterText:@"已激活" detail:nil];
            }
        }];
    };

    gWBWPanel.locked = ![WBWLicenseGate isActivated];
    [gWBWPanel setFooterText:(gWBWPanel.locked ? @"未授权" : @"就绪")
                      detail:(gWBWPanel.locked ? @"请输入卡密激活" : nil)];

    // 授权状态变化（激活 / 被停用 / 过期）时同步上锁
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
        }
    }];
}

__attribute__((constructor)) static void WBWEntryInit(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[WBWLicenseManager sharedManager] refreshRevocationListWithCompletion:nil];
        [[WBWLicenseManager sharedManager] revalidateIfNeeded];

        [[NSNotificationCenter defaultCenter]
            addObserverForName:UIApplicationDidBecomeActiveNotification
                        object:nil
                         queue:NSOperationQueue.mainQueue
                    usingBlock:^(NSNotification *note) {
            WBWInstallOverlay();
            if (gWBWPanel) {
                gWBWPanel.locked = ![WBWLicenseGate isActivated];
            }
        }];
        WBWInstallOverlay();
    });
}
