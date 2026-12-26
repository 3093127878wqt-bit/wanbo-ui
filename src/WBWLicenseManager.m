//
//  WBWLicenseManager.m
//

#import "WBWLicenseManager.h"
#import <Security/Security.h>
#import <UIKit/UIKit.h>
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
#import <CommonCrypto/CommonDigest.h>
#pragma clang diagnostic pop

NSString * const WBWLicenseStateDidChangeNotification = @"WBWLicenseStateDidChangeNotification";
NSString * const WBWLicenseErrorDomain = @"com.wanbo.system.license";

static NSString * const kKeychainService = @"com.wanbo.system.license";
static NSString * const kKeychainAccount = @"state";
static NSString * const kDeviceService   = @"com.wanbo.system.device";
static NSString * const kDeviceAccount   = @"device-uuid";
static NSString * const kRevocationService = @"com.wanbo.system.revocation";
static NSString * const kRevocationAccount = @"list";
static NSString * const kTombstoneAccount  = @"tombstones";

static NSString * const WBWRevocationListPrefix = @"WBWR1";
static const NSTimeInterval kRevocationRefreshInterval = 600.0;   // 同一会话内最多每 10 分钟拉一次
static const NSTimeInterval kRecheckInterval = 60.0;              // 已激活时前台每 60 秒复核一次（补"一直挂前台"的盲区）

// 停用名单远端地址：把开卡工具生成的 keys/revocation.txt 上传到任意 HTTPS 静态地址后填在这里；
// 留空则只使用 App 内置的 revocation.txt（随包发布）和上一次成功拉取的缓存。
static NSString *WBWRevocationURLString = @"";

static const NSTimeInterval kEpoch2020 = 1577836800.0;          // 2020-01-01T00:00:00Z
static const NSTimeInterval kClockRollbackTolerance = 7 * 86400.0;

// 由 `python keygen.py init` 生成；换密钥时替换这里并重新编译。
static NSString * const WBWPublicKeyBase64 =
    @"BLuuhFZ9+m1ZgvEOmyHTUXiSeQn0PT3kdbnL4kqTsym1HLT/byf+UXn1ZFIh9gTZrMAyg1j0xkr92Gvle85j/pU=";

#pragma mark - Keychain

static NSData *WBWKeychainGet(NSString *service, NSString *account) {
    NSDictionary *query = @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: service,
        (__bridge id)kSecAttrAccount: account,
        (__bridge id)kSecReturnData: @YES,
        (__bridge id)kSecMatchLimit: (__bridge id)kSecMatchLimitOne,
    };
    CFTypeRef out = NULL;
    OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, &out);
    if (status != errSecSuccess || out == NULL) return nil;
    return (__bridge_transfer NSData *)out;
}

static BOOL WBWKeychainSet(NSString *service, NSString *account, NSData *data) {
    NSDictionary *query = @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: service,
        (__bridge id)kSecAttrAccount: account,
    };
    NSDictionary *attrs = @{
        (__bridge id)kSecValueData: data,
        (__bridge id)kSecAttrAccessible: (__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
    };
    OSStatus status = SecItemUpdate((__bridge CFDictionaryRef)query, (__bridge CFDictionaryRef)attrs);
    if (status == errSecItemNotFound) {
        NSMutableDictionary *add = [query mutableCopy];
        [add addEntriesFromDictionary:attrs];
        status = SecItemAdd((__bridge CFDictionaryRef)add, NULL);
    }
    return status == errSecSuccess;
}

static BOOL WBWKeychainDelete(NSString *service, NSString *account) {
    NSDictionary *query = @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: service,
        (__bridge id)kSecAttrAccount: account,
    };
    OSStatus status = SecItemDelete((__bridge CFDictionaryRef)query);
    return status == errSecSuccess || status == errSecItemNotFound;
}

// 停用名单在 Keychain 之外再镜像一份到 Application Support：
// 只删其中一份（或只删内置 revocation.txt）不会让名单倒退，读取时取 issuedAt 较大的那份。
static NSString * _Nullable WBWRevocationMirrorPath(void) {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSURL *support = [fm URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
    if (!support) return nil;
    NSURL *dir = [support URLByAppendingPathComponent:@"WBWLicense" isDirectory:YES];
    if (![fm fileExistsAtPath:dir.path]) {
        [fm createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:NULL];
    }
    return [dir URLByAppendingPathComponent:@"revocation.txt"].path;
}

static void WBWPersistRevocationText(NSString *trimmed) {
    if (trimmed.length == 0) return;
    NSData *data = [trimmed dataUsingEncoding:NSUTF8StringEncoding];
    WBWKeychainSet(kRevocationService, kRevocationAccount, data);
    NSString *path = WBWRevocationMirrorPath();
    if (path.length > 0) {
        [data writeToFile:path atomically:YES];
    }
}

#pragma mark - 编解码 / 验签

// Crockford Base32：0-9 A-Z（去掉 I L O U），解码时 O→0、I/L→1
static NSData * _Nullable WBWBase32Decode(NSString *text) {
    static int map[128];
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        for (int i = 0; i < 128; i++) map[i] = -1;
        const char *alphabet = "0123456789ABCDEFGHJKMNPQRSTVWXYZ";
        for (int i = 0; i < 32; i++) map[(unsigned char)alphabet[i]] = i;
        map[(unsigned char)'O'] = 0;
        map[(unsigned char)'I'] = 1;
        map[(unsigned char)'L'] = 1;
    });
    uint32_t acc = 0;
    int bits = 0;
    NSMutableData *out = [NSMutableData data];
    for (NSUInteger i = 0; i < text.length; i++) {
        unichar ch = [text characterAtIndex:i];
        if (ch >= 128) return nil;
        int v = map[(unsigned char)ch];
        if (v < 0) return nil;
        acc = (acc << 5) | (uint32_t)v;
        bits += 5;
        if (bits >= 8) {
            bits -= 8;
            uint8_t byte = (uint8_t)((acc >> bits) & 0xFF);
            [out appendBytes:&byte length:1];
        }
    }
    return out;
}

// 64 字节 r||s → DER SEQUENCE { INTEGER r, INTEGER s }（供 SecKeyVerifySignature 使用）
static NSData * _Nullable WBWDERFromRawSignature(NSData *raw) {
    if (raw.length != 64) return nil;
    const uint8_t *bytes = raw.bytes;
    NSMutableData *body = [NSMutableData data];
    for (int part = 0; part < 2; part++) {
        const uint8_t *p = bytes + part * 32;
        NSUInteger len = 32;
        while (len > 0 && p[0] == 0) { p++; len--; }
        if (len == 0) {
            const uint8_t zeroInt[3] = {0x02, 0x01, 0x00};
            [body appendBytes:zeroInt length:3];
            continue;
        }
        BOOL needPad = (p[0] & 0x80) != 0;
        uint8_t integerTag = 0x02;
        uint8_t contentLen = (uint8_t)(len + (needPad ? 1 : 0));
        [body appendBytes:&integerTag length:1];
        [body appendBytes:&contentLen length:1];
        if (needPad) {
            uint8_t zero = 0;
            [body appendBytes:&zero length:1];
        }
        [body appendBytes:p length:len];
    }
    uint8_t header[2] = {0x30, (uint8_t)body.length};
    NSMutableData *der = [NSMutableData dataWithBytes:header length:2];
    [der appendData:body];
    return der;
}

static BOOL WBWVerifyP256Signature(NSData *payload, NSData *derSignature) {
    NSData *pubData = [[NSData alloc] initWithBase64EncodedString:WBWPublicKeyBase64 options:0];
    if (pubData.length != 65) return NO;   // X9.63 未压缩点：0x04 || X || Y

    NSDictionary *attrs = @{
        (__bridge id)kSecAttrKeyType: (__bridge id)kSecAttrKeyTypeECSECPrimeRandom,
        (__bridge id)kSecAttrKeyClass: (__bridge id)kSecAttrKeyClassPublic,
        (__bridge id)kSecAttrKeySizeInBits: @256,
    };
    CFErrorRef createErr = NULL;
    SecKeyRef pubKey = SecKeyCreateWithData((__bridge CFDataRef)pubData,
                                            (__bridge CFDictionaryRef)attrs,
                                            &createErr);
    if (createErr) CFRelease(createErr);
    if (!pubKey) return NO;

    CFErrorRef verifyErr = NULL;
    BOOL ok = SecKeyVerifySignature(pubKey,
                                    kSecKeyAlgorithmECDSASignatureMessageX962SHA256,
                                    (__bridge CFDataRef)payload,
                                    (__bridge CFDataRef)derSignature,
                                    &verifyErr);
    if (verifyErr) CFRelease(verifyErr);
    CFRelease(pubKey);
    return ok;
}

static BOOL WBWFail(NSError * _Nullable * _Nullable error, WBWLicenseErrorCode code, NSString *message) {
    if (error) {
        *error = [NSError errorWithDomain:WBWLicenseErrorDomain
                                     code:code
                                 userInfo:@{NSLocalizedDescriptionKey: message}];
    }
    return NO;
}

static uint32_t WBWDeviceTagFromUUID(NSString *uuidString) {
    NSData *in = [[uuidString stringByAppendingString:@"wanbo-device-v1"] dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    CC_SHA256(in.bytes, (CC_LONG)in.length, digest);
#pragma clang diagnostic pop
    return ((uint32_t)digest[0] << 24) | ((uint32_t)digest[1] << 16) | ((uint32_t)digest[2] << 8) | (uint32_t)digest[3];
}

// 规范化卡密文本（紧凑大写 Base32）的 SHA-256 十六进制串；停用名单按它匹配
static NSString *WBWKeyHash(NSString *normalizedKey) {
    NSData *in = [normalizedKey dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    CC_SHA256(in.bytes, (CC_LONG)in.length, digest);
#pragma clang diagnostic pop
    NSMutableString *hex = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) {
        [hex appendFormat:@"%02x", digest[i]];
    }
    return hex;
}

// 停用名单文本格式（单行）：WBWR1.<base64(payload JSON)>.<base64(64 字节 r||s 签名)>
// payload JSON：{"issuedAt":秒,"revoked":["sha256 hex",...],"v":1}；签名算法同卡密（ECDSA P-256/SHA-256）
static BOOL WBWParseRevocationText(NSString * _Nullable text,
                                   NSMutableSet<NSString *> * _Nullable * _Nullable outSet,
                                   NSTimeInterval * _Nullable outIssuedAt) {
    if (![text isKindOfClass:NSString.class]) return NO;
    NSString *trim = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSArray<NSString *> *parts = [trim componentsSeparatedByString:@"."];
    if (parts.count != 3 || ![parts[0] isEqualToString:WBWRevocationListPrefix]) return NO;
    NSData *payloadData = [[NSData alloc] initWithBase64EncodedString:parts[1] options:0];
    NSData *sigRaw = [[NSData alloc] initWithBase64EncodedString:parts[2] options:0];
    if (payloadData.length == 0 || sigRaw.length != 64) return NO;
    NSData *der = WBWDERFromRawSignature(sigRaw);
    if (!der || !WBWVerifyP256Signature(payloadData, der)) return NO;   // 名单必须由同一把私钥签发

    id obj = [NSJSONSerialization JSONObjectWithData:payloadData options:0 error:NULL];
    if (![obj isKindOfClass:NSDictionary.class]) return NO;
    NSDictionary *dict = obj;
    if ([dict[@"v"] integerValue] != 1) return NO;
    id revoked = dict[@"revoked"];
    if (revoked && ![revoked isKindOfClass:NSArray.class]) return NO;

    NSMutableSet<NSString *> *set = [NSMutableSet set];
    for (id item in (NSArray *)revoked) {
        if ([item isKindOfClass:NSString.class]) {
            [set addObject:((NSString *)item).lowercaseString];
        }
    }
    if (outSet) *outSet = set;
    if (outIssuedAt) *outIssuedAt = [dict[@"issuedAt"] doubleValue];
    return YES;
}

#pragma mark -

@interface WBWLicenseManager ()
@property (nonatomic, assign, readwrite, getter=isActivated) BOOL activated;
@property (nonatomic, strong, nullable, readwrite) NSDate *expiryDate;
@property (nonatomic, copy, nullable, readwrite) NSString *licenseKey;
@property (nonatomic, copy, nullable, readwrite) NSString *lastFailureMessage;
@property (nonatomic, assign, readwrite) BOOL lastFailureWasRevoked;
@property (nonatomic, copy) NSString *deviceCode;
@property (nonatomic, assign) uint32_t deviceTag;
// 停用名单
@property (nonatomic, strong) NSMutableSet<NSString *> *revokedHashes;
@property (nonatomic, assign) NSTimeInterval revocationIssuedAt;
@property (nonatomic, assign) BOOL revocationLoaded;
@property (nonatomic, assign) NSTimeInterval lastRevocationAttempt;
// 本机停用墓碑：hash -> 记录时的名单 issuedAt；名单文件/缓存被删也不会让已停用的卡复活
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSNumber *> *tombstones;
@property (nonatomic, assign) BOOL tombstonesLoaded;
// 前台定时复核
@property (nonatomic, strong, nullable) dispatch_source_t recheckTimer;
- (BOOL)verifyKey:(NSString *)key
            error:(NSError * _Nullable * _Nullable)error
          payload:(NSDictionary * _Nullable * _Nullable)outPayload;
@end

@implementation WBWLicenseManager

+ (instancetype)sharedManager {
    static WBWLicenseManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[self alloc] initPrivate];
    });
    return instance;
}

- (instancetype)initPrivate {
    self = [super init];
    if (self) {
        NSString *uuid = [self loadOrCreateDeviceUUID];
        _deviceTag = WBWDeviceTagFromUUID(uuid);
        _deviceCode = [NSString stringWithFormat:@"WBW-%04X-%04X",
                       (_deviceTag >> 16) & 0xFFFF, _deviceTag & 0xFFFF];
        [self revalidateIfNeeded];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(applicationDidBecomeActive:)
                                                     name:UIApplicationDidBecomeActiveNotification
                                                   object:nil];
        [self refreshRevocationListWithCompletion:nil];
    }
    return self;
}

- (void)dealloc {
    if (_recheckTimer) {
        dispatch_source_cancel(_recheckTimer);
        _recheckTimer = nil;
    }
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)applicationDidBecomeActive:(NSNotification *)note {
    [self refreshRevocationListWithCompletion:nil];
    [self revalidateIfNeeded];
    [self updateRecheckTimer];
}

// 已激活时开一个主队列定时器每 60 秒复核一次（revalidateIfNeeded 会查停用名单/墓碑/到期/时间回拨）；
// 拉取远端名单仍受 kRevocationRefreshInterval 节流。未激活或进入后台（主队列暂停）时自动停。
- (void)updateRecheckTimer {
    BOOL shouldRun = self.activated;
    if (shouldRun) {
        if (self.recheckTimer) return;
        dispatch_source_t timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
        uint64_t interval = (uint64_t)(kRecheckInterval * NSEC_PER_SEC);
        dispatch_source_set_timer(timer,
                                  dispatch_time(DISPATCH_TIME_NOW, (int64_t)interval),
                                  interval,
                                  (uint64_t)(5.0 * NSEC_PER_SEC));
        __weak typeof(self) weakSelf = self;
        dispatch_source_set_event_handler(timer, ^{
            WBWLicenseManager *strongSelf = weakSelf;
            if (!strongSelf) return;
            [strongSelf refreshRevocationListWithCompletion:nil];
            [strongSelf revalidateIfNeeded];
        });
        self.recheckTimer = timer;
        dispatch_resume(timer);
    } else if (self.recheckTimer) {
        dispatch_source_cancel(self.recheckTimer);
        self.recheckTimer = nil;
    }
}

#pragma mark - 设备码

- (NSString *)loadOrCreateDeviceUUID {
    NSData *saved = WBWKeychainGet(kDeviceService, kDeviceAccount);
    if (saved.length > 0) {
        NSString *string = [[NSString alloc] initWithData:saved encoding:NSUTF8StringEncoding];
        if (string.length > 0) return string;
    }
    NSString *uuid = NSUUID.UUID.UUIDString;
    if (!WBWKeychainSet(kDeviceService, kDeviceAccount, [uuid dataUsingEncoding:NSUTF8StringEncoding])) {
        // Keychain 写入失败时退回 IDFV，同一开发商下仍能保持相对稳定
        NSString *idfv = UIDevice.currentDevice.identifierForVendor.UUIDString;
        if (idfv.length > 0) uuid = idfv;
    }
    return uuid;
}

#pragma mark - 卡密解析

+ (NSString *)normalizedKey:(NSString *)rawKey {
    if (![rawKey isKindOfClass:NSString.class]) return @"";
    NSCharacterSet *whitespace = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    NSString *text = [[rawKey componentsSeparatedByCharactersInSet:whitespace] componentsJoinedByString:@""];
    text = text.uppercaseString;
    if ([text hasPrefix:@"WBXT-"]) text = [text substringFromIndex:5];
    return [text stringByReplacingOccurrencesOfString:@"-" withString:@""];
}

+ (NSDictionary<NSString *, id> *)inspectKey:(NSString *)key {
    NSString *norm = [self normalizedKey:key];
    NSData *decoded = WBWBase32Decode(norm);
    if (decoded.length != 76) return nil;
    const uint8_t *p = decoded.bytes;
    uint16_t expiryDay = (uint16_t)((p[2] << 8) | p[3]);
    uint16_t serial = (uint16_t)((p[4] << 8) | p[5]);
    uint32_t tag = ((uint32_t)p[6] << 24) | ((uint32_t)p[7] << 16) | ((uint32_t)p[8] << 8) | (uint32_t)p[9];
    NSMutableDictionary *info = [@{
        @"version": @(p[0]),
        @"flags": @(p[1]),
        @"deviceBound": @((p[1] & 0x01) != 0),
        @"expiryDay": @(expiryDay),
        @"serial": @(serial),
        @"deviceTag": @(tag),
    } mutableCopy];
    if (expiryDay > 0) {
        info[@"expiryDate"] = [NSDate dateWithTimeIntervalSince1970:kEpoch2020 + ((NSTimeInterval)expiryDay + 1.0) * 86400.0];
    }
    return info;
}

- (BOOL)verifyKey:(NSString *)key error:(NSError * _Nullable * _Nullable)error {
    return [self verifyKey:key error:error payload:NULL];
}

- (BOOL)verifyKey:(NSString *)key
            error:(NSError * _Nullable * _Nullable)error
          payload:(NSDictionary * _Nullable * _Nullable)outPayload {
    NSData *decoded = WBWBase32Decode([self.class normalizedKey:key]);
    if (decoded.length != 76) {
        return WBWFail(error, WBWLicenseErrorFormat, @"卡密格式不正确，请检查后重新粘贴");
    }
    NSData *payload = [decoded subdataWithRange:NSMakeRange(0, 12)];
    NSData *signature = [decoded subdataWithRange:NSMakeRange(12, 64)];
    const uint8_t *p = payload.bytes;

    if (p[0] != 0x01) {
        return WBWFail(error, WBWLicenseErrorFormat, @"卡密版本不受支持");
    }
    NSData *der = WBWDERFromRawSignature(signature);
    if (!der || !WBWVerifyP256Signature(payload, der)) {
        return WBWFail(error, WBWLicenseErrorSignature, @"卡密无效或已被篡改");
    }

    // 命中停用名单（开卡工具里标记为“已停用”的卡密）：视为无效
    if ([self isKeyRevoked:key]) {
        return WBWFail(error, WBWLicenseErrorRevoked, @"该卡密已被停用，请联系发卡方");
    }

    uint8_t flags = p[1];
    uint16_t expiryDay = (uint16_t)((p[2] << 8) | p[3]);
    uint16_t serial = (uint16_t)((p[4] << 8) | p[5]);
    uint32_t tag = ((uint32_t)p[6] << 24) | ((uint32_t)p[7] << 16) | ((uint32_t)p[8] << 8) | (uint32_t)p[9];

    if ((flags & 0x01) && tag != 0 && tag != self.deviceTag) {
        return WBWFail(error, WBWLicenseErrorDeviceMismatch,
                       [NSString stringWithFormat:@"该卡密已绑定其他设备；本机设备码 %@", self.deviceCode]);
    }
    if (expiryDay != 0) {
        NSTimeInterval expiryEnd = kEpoch2020 + ((NSTimeInterval)expiryDay + 1.0) * 86400.0;
        if (NSDate.date.timeIntervalSince1970 >= expiryEnd) {
            NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
            formatter.dateFormat = @"yyyy-MM-dd";
            NSDate *expiry = [NSDate dateWithTimeIntervalSince1970:expiryEnd - 1.0];
            return WBWFail(error, WBWLicenseErrorExpired,
                           [NSString stringWithFormat:@"卡密已于 %@ 过期", [formatter stringFromDate:expiry]]);
        }
    }
    if (outPayload) {
        *outPayload = @{@"flags": @(flags), @"expiryDay": @(expiryDay), @"serial": @(serial), @"deviceTag": @(tag)};
    }
    return YES;
}

#pragma mark - 停用名单（吊销）

// 从 Keychain 缓存与 Application Support 镜像里各读一份，取 issuedAt 更大的合法名单
- (void)ensureRevocationLoaded {
    if (self.revocationLoaded) return;
    self.revocationLoaded = YES;
    self.revokedHashes = [NSMutableSet set];
    self.revocationIssuedAt = 0;

    // 1) 上一次成功拉取并验签的名单（Keychain 缓存 + 文件镜像，断网时继续有效）
    NSMutableArray<NSString *> *texts = [NSMutableArray array];
    NSData *cached = WBWKeychainGet(kRevocationService, kRevocationAccount);
    if (cached.length > 0) {
        NSString *text = [[NSString alloc] initWithData:cached encoding:NSUTF8StringEncoding];
        if (text.length > 0) [texts addObject:text];
    }
    NSString *mirrorPath = WBWRevocationMirrorPath();
    if (mirrorPath.length > 0) {
        NSString *mirror = [NSString stringWithContentsOfFile:mirrorPath encoding:NSUTF8StringEncoding error:NULL];
        if (mirror.length > 0) [texts addObject:mirror];
    }
    for (NSString *text in texts) {
        NSMutableSet<NSString *> *cachedSet = nil;
        NSTimeInterval cachedAt = 0;
        if (WBWParseRevocationText(text, &cachedSet, &cachedAt) && cachedAt > self.revocationIssuedAt) {
            self.revokedHashes = cachedSet;
            self.revocationIssuedAt = cachedAt;
        }
    }

    // 2) App 内置名单：把 keys/revocation.txt 以 revocation.txt 加入 Copy Bundle Resources
    NSString *seedPath = [[NSBundle mainBundle] pathForResource:@"revocation" ofType:@"txt"];
    if (seedPath.length > 0) {
        NSError *readError = nil;
        NSString *seedText = [NSString stringWithContentsOfFile:seedPath encoding:NSUTF8StringEncoding error:&readError];
        NSMutableSet<NSString *> *seedSet = nil;
        NSTimeInterval seedAt = 0;
        if (seedText.length > 0 && WBWParseRevocationText(seedText, &seedSet, &seedAt)
            && seedAt > self.revocationIssuedAt) {
            self.revokedHashes = seedSet;
            self.revocationIssuedAt = seedAt;
        }
    }

    // 3) 更晚签名的名单里已不含某个墓碑哈希 → 说明发卡方把它重新启用了，解除墓碑
    [self pruneTombstonesSupersededBySet:self.revokedHashes issuedAt:self.revocationIssuedAt];
}

#pragma mark - 本机停用墓碑（吊销即焚）

- (void)ensureTombstonesLoaded {
    if (self.tombstonesLoaded) return;
    self.tombstonesLoaded = YES;
    self.tombstones = [NSMutableDictionary dictionary];
    NSData *data = WBWKeychainGet(kRevocationService, kTombstoneAccount);
    if (data.length > 0) {
        id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
        if ([obj isKindOfClass:NSDictionary.class]) {
            for (id k in (NSDictionary *)obj) {
                id v = ((NSDictionary *)obj)[k];
                if ([k isKindOfClass:NSString.class] && [v isKindOfClass:NSNumber.class]) {
                    self.tombstones[(NSString *)k] = v;
                }
            }
        }
    }
}

- (void)saveTombstones {
    NSData *data = [NSJSONSerialization dataWithJSONObject:self.tombstones options:0 error:NULL];
    if (data) WBWKeychainSet(kRevocationService, kTombstoneAccount, data);
}

// 记录墓碑：只要曾确认某张卡密被停用，就把它的哈希写进 Keychain。
// 之后即使停用名单缓存 / 镜像 / 内置文件全被删掉，或换回旧版客户端再升级，这张卡也解不开。
- (void)addTombstoneForNormalizedKey:(NSString *)normalized issuedAt:(NSTimeInterval)issuedAt {
    if (normalized.length == 0) return;
    NSString *hash = WBWKeyHash(normalized);
    @synchronized (self) {
        [self ensureTombstonesLoaded];
        NSNumber *existing = self.tombstones[hash];
        if (!existing || issuedAt > existing.doubleValue) {
            self.tombstones[hash] = @(issuedAt);
            [self saveTombstones];
        }
    }
}

// 仅当新名单的 issuedAt 严格晚于墓碑记录时间，且名单里已无该哈希，才解除墓碑（对应发卡工具「启用」）
- (void)pruneTombstonesSupersededBySet:(NSSet<NSString *> *)revokedSet issuedAt:(NSTimeInterval)issuedAt {
    if (issuedAt <= 0) return;
    @synchronized (self) {
        [self ensureTombstonesLoaded];
        NSMutableArray<NSString *> *toRemove = [NSMutableArray array];
        [self.tombstones enumerateKeysAndObjectsUsingBlock:^(NSString *hash, NSNumber *at, BOOL *stop) {
            if (issuedAt > at.doubleValue && ![revokedSet containsObject:hash]) {
                [toRemove addObject:hash];
            }
        }];
        if (toRemove.count > 0) {
            [self.tombstones removeObjectsForKeys:toRemove];
            [self saveTombstones];
        }
    }
}

+ (void)clearRevokedTombstones {
    WBWKeychainDelete(kRevocationService, kTombstoneAccount);
    WBWLicenseManager *mgr = self.sharedManager;
    @synchronized (mgr) {
        if (!mgr.tombstones) mgr.tombstones = [NSMutableDictionary dictionary];
        [mgr.tombstones removeAllObjects];
        mgr.tombstonesLoaded = YES;
    }
}

- (BOOL)isKeyRevoked:(NSString *)key {
    NSString *norm = [self.class normalizedKey:key];
    if (norm.length == 0) return NO;
    NSString *hash = WBWKeyHash(norm);
    @synchronized (self) {
        [self ensureRevocationLoaded];
        [self ensureTombstonesLoaded];
        return [self.revokedHashes containsObject:hash] || (self.tombstones[hash] != nil);
    }
}

+ (void)setRevocationListURLString:(NSString *)urlString {
    @synchronized (self) {
        WBWRevocationURLString = [urlString copy] ?: @"";
    }
}

- (void)refreshRevocationListWithCompletion:(void (^)(BOOL))completion {
    NSString *urlString;
    @synchronized (self.class) {
        urlString = [WBWRevocationURLString copy] ?: @"";
    }
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    // 只允许 HTTPS；未配置地址或处于节流窗口内直接跳过
    if (urlString.length == 0 || ![urlString.lowercaseString hasPrefix:@"https://"]
        || (self.lastRevocationAttempt > 0 && now - self.lastRevocationAttempt < kRevocationRefreshInterval)) {
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(NO); });
        }
        return;
    }
    self.lastRevocationAttempt = now;

    NSString *bust = [NSString stringWithFormat:@"%@%@t=%.0f", urlString,
                      [urlString containsString:@"?"] ? @"&" : @"?", now];
    NSURL *url = [NSURL URLWithString:bust];
    if (!url) {
        if (completion) dispatch_async(dispatch_get_main_queue(), ^{ completion(NO); });
        return;
    }
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.timeoutInterval = 10.0;
    request.cachePolicy = NSURLRequestReloadIgnoringLocalCacheData;

    __weak typeof(self) weakSelf = self;
    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:request
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSMutableSet<NSString *> *newSet = nil;
        NSTimeInterval newIssuedAt = 0;
        NSString *text = nil;
        BOOL valid = NO;
        if (!error && data.length > 0 && data.length < 2 * 1024 * 1024) {
            text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
            if (text.length > 0 && WBWParseRevocationText(text, &newSet, &newIssuedAt)) {
                valid = YES;
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            WBWLicenseManager *strongSelf = weakSelf;
            if (!strongSelf) return;
            BOOL updated = NO;
            if (valid) {
                @synchronized (strongSelf) {
                    [strongSelf ensureRevocationLoaded];
                    // 只接受不早于当前名单的版本，避免旧文件把新停用记录冲掉
                    if (newIssuedAt >= strongSelf.revocationIssuedAt) {
                        BOOL changed = (newIssuedAt != strongSelf.revocationIssuedAt)
                                       || ![strongSelf.revokedHashes isEqualToSet:newSet];
                        NSString *trimmed = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
                        if (changed) {
                            strongSelf.revokedHashes = newSet;
                            strongSelf.revocationIssuedAt = newIssuedAt;
                            WBWPersistRevocationText(trimmed);
                            [strongSelf pruneTombstonesSupersededBySet:newSet issuedAt:newIssuedAt];
                        }
                        updated = changed;
                    }
                }
                if (updated) {
                    // 名单变化后立刻重新校验：当前卡密若刚被停用，activated 会变 NO 并发状态通知
                    [strongSelf revalidateIfNeeded];
                }
            }
            if (completion) completion(updated);
        });
    }];
    [task resume];
}

#pragma mark - 本地状态

- (NSDictionary * _Nullable)loadState {
    NSData *data = WBWKeychainGet(kKeychainService, kKeychainAccount);
    if (data.length == 0) return nil;
    id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    return [obj isKindOfClass:NSDictionary.class] ? obj : nil;
}

- (BOOL)saveState:(NSDictionary *)state {
    NSData *data = [NSJSONSerialization dataWithJSONObject:state options:0 error:NULL];
    if (!data) return NO;
    return WBWKeychainSet(kKeychainService, kKeychainAccount, data);
}

- (BOOL)revalidateIfNeeded {
    NSDictionary *state = [self loadState];
    NSString *storedKey = [state[@"key"] isKindOfClass:NSString.class] ? state[@"key"] : nil;
    BOOL nowActive = NO;
    NSDate *newExpiry = nil;
    NSString *failureMessage = nil;
    BOOL failureRevoked = NO;

    if (storedKey.length > 0) {
        NSError *error = nil;
        NSDictionary *payload = nil;
        if ([self verifyKey:storedKey error:&error payload:&payload]) {
            NSTimeInterval now = NSDate.date.timeIntervalSince1970;
            NSTimeInterval lastSeen = [state[@"lastSeen"] doubleValue];
            if (lastSeen > now + kClockRollbackTolerance) {
                // 检测到系统时间被大幅回拨：视为未激活，等时间恢复后再自动解锁
                nowActive = NO;
                failureMessage = @"检测到系统时间异常，请校正系统时间后重试";
            } else {
                nowActive = YES;
                NSInteger expiryDay = [payload[@"expiryDay"] integerValue];
                if (expiryDay > 0) {
                    newExpiry = [NSDate dateWithTimeIntervalSince1970:kEpoch2020 + ((NSTimeInterval)expiryDay + 1.0) * 86400.0];
                }
                if (now > lastSeen + 60.0) {
                    NSMutableDictionary *next = [state mutableCopy] ?: [NSMutableDictionary dictionary];
                    next[@"key"] = storedKey;
                    next[@"lastSeen"] = @(now);
                    [self saveState:next];
                }
            }
        } else {
            failureMessage = error.localizedDescription ?: @"授权校验失败";
            if (error.code == WBWLicenseErrorRevoked || [self isKeyRevoked:storedKey]) {
                // 吊销即焚：写墓碑（只增不减）并删掉 Keychain 里的卡密记录。
                // 之后即使停用名单缓存/镜像/内置文件被删，或装回旧版客户端，这张卡也无法复活。
                failureRevoked = YES;
                NSTimeInterval stamp = self.revocationIssuedAt;
                [self addTombstoneForNormalizedKey:[self.class normalizedKey:storedKey] issuedAt:stamp];
                WBWKeychainDelete(kKeychainService, kKeychainAccount);
                storedKey = nil;
            }
        }
    }

    BOOL changed = (nowActive != self.activated);
    self.activated = nowActive;
    self.expiryDate = nowActive ? newExpiry : nil;
    self.licenseKey = storedKey;
    self.lastFailureMessage = failureMessage;
    self.lastFailureWasRevoked = failureRevoked;
    [self updateRecheckTimer];

    if (changed) {
        [[NSNotificationCenter defaultCenter] postNotificationName:WBWLicenseStateDidChangeNotification object:self];
    }
    return nowActive;
}

- (BOOL)activateWithKey:(NSString *)key error:(NSError * _Nullable * _Nullable)error {
    NSString *trimmed = [[key ?: @"" stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] copy];
    NSError *verifyError = nil;
    if (![self verifyKey:trimmed error:&verifyError payload:NULL]) {
        if (verifyError.code == WBWLicenseErrorRevoked) {
            // 提交了被停用的卡密：同样落墓碑，防止之后删名单后重试成功
            [self addTombstoneForNormalizedKey:[self.class normalizedKey:trimmed] issuedAt:self.revocationIssuedAt];
            self.lastFailureMessage = verifyError.localizedDescription;
            self.lastFailureWasRevoked = YES;
        }
        if (error) *error = verifyError;
        return NO;
    }

    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    NSDictionary *state = @{@"key": trimmed, @"lastSeen": @(now)};
    if (![self saveState:state]) {
        return WBWFail(error, WBWLicenseErrorStorage, @"无法保存授权信息，请重试");
    }

    self.licenseKey = trimmed;
    BOOL active = [self revalidateIfNeeded];
    if (!active) {
        return WBWFail(error, WBWLicenseErrorStorage, @"激活状态异常，请重试");
    }
    // 即使激活前后状态都是 YES（换卡密），也通知界面刷新
    [[NSNotificationCenter defaultCenter] postNotificationName:WBWLicenseStateDidChangeNotification object:self];
    return YES;
}

- (void)deactivate {
    WBWKeychainDelete(kKeychainService, kKeychainAccount);
    BOOL wasActive = self.activated;
    self.activated = NO;
    self.expiryDate = nil;
    self.licenseKey = nil;
    self.lastFailureMessage = nil;
    self.lastFailureWasRevoked = NO;
    [self updateRecheckTimer];
    if (wasActive) {
        [[NSNotificationCenter defaultCenter] postNotificationName:WBWLicenseStateDidChangeNotification object:self];
    }
}

@end
