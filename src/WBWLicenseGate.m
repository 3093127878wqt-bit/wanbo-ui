//
//  WBWLicenseGate.m
//

#import "WBWLicenseGate.h"
#import "WBWLicenseManager.h"
#import "WBWActivationController.h"

@implementation WBWLicenseGate

+ (BOOL)isActivated {
    return WBWLicenseManager.sharedManager.isActivated;
}

+ (BOOL)ensureActivatedFrom:(UIViewController *)host {
    if (self.isActivated) return YES;
    [self presentActivationFrom:host allowsLater:YES completion:nil];
    return NO;
}

+ (UIViewController *)topViewController {
    UIWindow *window = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (scene.activationState != UISceneActivationStateForegroundActive) continue;
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        UIWindowScene *windowScene = (UIWindowScene *)scene;
        for (UIWindow *candidate in windowScene.windows) {
            if (candidate.isKeyWindow) { window = candidate; break; }
        }
        if (window) break;
        if (windowScene.windows.firstObject) window = windowScene.windows.firstObject;
    }
    UIViewController *controller = window.rootViewController;
    while (controller.presentedViewController && !controller.presentedViewController.isBeingDismissed) {
        controller = controller.presentedViewController;
    }
    return controller;
}

+ (void)presentActivationFrom:(UIViewController *)host
                  allowsLater:(BOOL)allowsLater
                   completion:(void (^ _Nullable)(BOOL))completion {
    dispatch_block_t block = ^{
        UIViewController *base = host;
        if (!base || base.presentedViewController) {
            base = [self topViewController];
        }
        while (base.presentedViewController && !base.presentedViewController.isBeingDismissed) {
            base = base.presentedViewController;
        }
        if (!base) {
            if (completion) completion(NO);
            return;
        }
        if ([base isKindOfClass:WBWActivationController.class]) {
            // 已经在授权页，不重复弹
            return;
        }
        WBWActivationController *auth = [WBWActivationController presentationController];
        auth.allowsLater = allowsLater;
        auth.onFinish = ^(BOOL activated) {
            if (completion) completion(activated);
        };
        [base presentViewController:auth animated:YES completion:nil];
    };
    if (NSThread.isMainThread) {
        block();
    } else {
        dispatch_async(dispatch_get_main_queue(), block);
    }
}

@end
