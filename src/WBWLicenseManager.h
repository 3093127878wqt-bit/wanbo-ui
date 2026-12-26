//
//  WBWLicenseManager.h
//  万播系统 · 离线卡密授权（P-256 签名卡密 + Keychain 持久化）
//
//  卡密格式：WBXT-XXXXX-XXXXX-...（Crockford Base32，忽略空格/换行/分组横线）
//  签名算法：ECDSA P-256 + SHA-256，公钥内嵌在客户端，私钥只留作签发用。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString * const WBWLicenseStateDidChangeNotification;
FOUNDATION_EXPORT NSString * const WBWLicenseErrorDomain;

typedef NS_ENUM(NSInteger, WBWLicenseErrorCode) {
    WBWLicenseErrorFormat = 1,         // 卡密格式不对
    WBWLicenseErrorSignature,          // 验签失败（伪造 / 被改）
    WBWLicenseErrorDeviceMismatch,     // 已绑定其他设备
    WBWLicenseErrorExpired,            // 已过期
    WBWLicenseErrorClockRollback,      // 系统时间异常
    WBWLicenseErrorStorage,            // 本地保存失败
    WBWLicenseErrorRevoked,            // 卡密已被停用（命中停用名单）
};

@interface WBWLicenseManager : NSObject

+ (instancetype)sharedManager;

/// 当前是否已激活（内存缓存，激活 / 定期 revalidate 后更新）
@property (nonatomic, readonly, getter=isActivated) BOOL activated;
/// 到期时间；永久卡或未激活时为 nil
@property (nonatomic, readonly, nullable) NSDate *expiryDate;
/// 本机设备码，形如 WBW-A1B2-C3D4（Keychain 持久化，卸载重装不变，抹机/刷机后会变）
@property (nonatomic, readonly, copy) NSString *deviceCode;
/// 已保存的卡密原文
@property (nonatomic, readonly, copy, nullable) NSString *licenseKey;
/// 最近一次复核失败的原因（被停用 / 过期 / 绑定不符等），可直接展示；正常时为 nil
@property (nonatomic, readonly, copy, nullable) NSString *lastFailureMessage;
/// 最近一次失败是否因为停用（命中停用名单或本机墓碑）；授权窗可据此直接给出红字提示
@property (nonatomic, readonly) BOOL lastFailureWasRevoked;

/// 输入卡密并激活；失败时 error 里有可直接展示的中文原因
- (BOOL)activateWithKey:(NSString *)key error:(NSError * _Nullable * _Nullable)error;

/// 清除本地授权（用于“重新输入卡密”）
- (void)deactivate;

/// 重新校验已保存的卡密（启动、回到前台、面板展开时调用）
- (BOOL)revalidateIfNeeded;

/// 规范化卡密文本（去空白、统一大写、去掉分组横线）
+ (NSString *)normalizedKey:(NSString *)rawKey;

/// 仅解析 payload 用于调试，不验签；格式不对返回 nil
+ (nullable NSDictionary<NSString *, id> *)inspectKey:(NSString *)key;

/// 校验任意卡密文本（不写存储、不改状态）
- (BOOL)verifyKey:(NSString *)key error:(NSError * _Nullable * _Nullable)error;

/// 卡密是否在停用（吊销）名单里（含本机墓碑，避免名单/缓存被删后复活）
- (BOOL)isKeyRevoked:(NSString *)key;

/// 清空本机停用墓碑（仅发卡方调试/换钥匙时用；正常流程靠更新后的签名名单自动解除）
+ (void)clearRevokedTombstones;

/// 停用名单的远端地址（HTTPS 静态文件，内容由开卡工具导出的 keys/revocation.txt 上传得到）
+ (void)setRevocationListURLString:(nullable NSString *)urlString;

/// 立即尝试拉取停用名单（失败或网络不通时保留缓存/内置名单，不阻塞主流程）
/// 名单验签通过且更新后才生效，随后会自动重新校验已保存的卡密
- (void)refreshRevocationListWithCompletion:(nullable void (^)(BOOL updated))completion;

@end

NS_ASSUME_NONNULL_END
