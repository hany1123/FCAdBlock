//
//  FCNet.m —— 进程内网络取证 / 重写 / 拦截（v76）
//  设计说明见 FCNet.h 顶部注释。
//
//  几条硬约束（都是真机上踩过的）：
//   1. 绝不在 canInitWithRequest: 里做重活——UIKit 会为每个请求调用它，且可能在任意线程。
//   2. 接管后自己发请求，必须给 request 打标记，否则 NSURLSession 会再次进 canInitWithRequest
//      → 无限递归（真机上表现为请求全部卡死、CPU 100%）。
//   3. 记录必须裁剪：body 单条限 256KB、总条数限 100，否则大文件下载会把内存吃爆。
//   4. 所有改写只在「命中用户规则」时发生，没命中就完全透传——这是「不影响正常网络」的底线。
//
#import "FCNet.h"
#import <TargetConditionals.h>
#import <objc/runtime.h>
#import <sys/socket.h>
#import <sys/time.h>
#import <netinet/in.h>
#import <arpa/inet.h>
#import <unistd.h>
#import <ifaddrs.h>
#import <net/if.h>
#import <errno.h>
#import <sys/select.h>
#import <string.h>

#pragma mark - 全局状态

static BOOL gNetOn = NO;
static NSMutableArray<FCNetRecord *> *gRecords = nil;
static NSUInteger gNetRid = 0;
static NSMutableArray<NSDictionary *> *gRuleCache = nil;      // 与 NSUserDefaults 同步的镜像
static NSMutableDictionary<NSString *, NSRegularExpression *> *gRegexCache = nil;

// v52：并发保护。canInitWithRequest: / dataTask 回调可能在任意线程，
// 而 gRecords / gRuleCache / gRegexCache 都是非线程安全的可变容器——
// 不加锁在真机上就是「用一会儿莫名闪退」。统一走这一把锁。
static NSObject *FCNetLock(void) {
    static NSObject *lock = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ lock = [NSObject new]; });
    return lock;
}

static NSString * const kFCNetEnabledKey = @"FCNetEnabled_v1";
static NSString * const kFCNetRulesKey   = @"FCNetRules_v1";
static NSString * const kFCNetHandled    = @"FCNetHandled";      // request 标记，防递归
static NSString * const kFCNetListenKey  = @"FCNetListenOnly_v1";// v53：安全模式（只旁听）

// v53：两个计数——面板上直接显示，用来区分「没开」「开了没抓到」「抓到了」
static NSUInteger gNetHandledCount = 0;      // 累计接管采集
static NSUInteger gNetStaticSkip   = 0;      // 累计跳过（静态资源）
static BOOL gNetListenOnly = NO;

#ifdef FC_DEEP_HOOKS
static void FCNetInstallHooks(void);   // 定义在下方，这里先声明（SetEnabled 里要用）
#endif

static const NSUInteger kMaxRecords   = 100;
static const NSUInteger kMaxBodyBytes = 256 * 1024;

#pragma mark - 记录对象

@implementation FCNetRecord
- (NSString *)description {
    return [NSString stringWithFormat:@"%@ %@ -> %ld (%.0fms, %@)",
            self.method, self.path, (long)self.status, self.cost * 1000, self.source];
}
@end

#pragma mark - 工具

static NSData *FCNetClip(NSData *d) {
    if (!d.length) return nil;
    if (d.length <= kMaxBodyBytes) return d;
    return [d subdataWithRange:NSMakeRange(0, kMaxBodyBytes)];
}

// header 字典的值可能是 NSNumber/NSArray（CFNetwork 会这样给），统一转字符串
static NSDictionary<NSString *, NSString *> *FCNetHeaders(NSDictionary *raw) {
    if (![raw isKindOfClass:[NSDictionary class]] || !raw.count) return nil;
    NSMutableDictionary *out = [NSMutableDictionary dictionaryWithCapacity:raw.count];
    for (id k in raw) {
        id v = raw[k];
        NSString *ks = [k isKindOfClass:[NSString class]] ? k : [k description];
        NSString *vs = [v isKindOfClass:[NSString class]] ? v : [v description];
        if (ks.length) out[ks] = vs.length ? vs : @"";
    }
    return out;
}

// v57：敏感字段判定。只做字段名匹配，不尝试猜测值。
static BOOL FCNetIsSensitiveKey(NSString *key) {
    if (!key.length) return NO;
    NSString *k = key.lowercaseString;
    static NSArray<NSString *> *words = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ words = @[
        @"authorization", @"proxy-authorization", @"cookie", @"set-cookie",
        @"token", @"access_token", @"refresh_token", @"id_token",
        @"session", @"sessionid", @"jsessionid", @"phpsessid",
        @"password", @"passwd", @"pwd", @"secret", @"apikey", @"api_key",
        @"ticket", @"signature",
    ]; });
    for (NSString *w in words) if ([k rangeOfString:w].location != NSNotFound) return YES;
    return NO;
}

static NSString *FCNetMaskValue(NSString *value) {
    return value.length ? @"***" : @"";
}

NSDictionary<NSString *, NSString *> *FCNetMaskHeaders(NSDictionary<NSString *, NSString *> *headers) {
    if (![headers isKindOfClass:[NSDictionary class]] || !headers.count) return headers ?: @{};
    NSMutableDictionary<NSString *, NSString *> *out = [NSMutableDictionary dictionaryWithCapacity:headers.count];
    for (NSString *k in headers) {
        NSString *v = headers[k];
        out[k] = FCNetIsSensitiveKey(k) ? FCNetMaskValue(v) : (v ?: @"");
    }
    return out;
}

// 先按 JSON 递归脱敏（保留结构），再对纯文本做 query / form 正则脱敏。
static id FCNetMaskJSONObject(id obj) {
    if ([obj isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *out = [NSMutableDictionary dictionary];
        for (id k in (NSDictionary *)obj) {
            NSString *ks = [k isKindOfClass:[NSString class]] ? k : [k description];
            id v = ((NSDictionary *)obj)[k];
            if (FCNetIsSensitiveKey(ks)) out[ks] = @"***";
            else out[ks] = FCNetMaskJSONObject(v);
        }
        return out;
    }
    if ([obj isKindOfClass:[NSArray class]]) {
        NSMutableArray *out = [NSMutableArray array];
        for (id v in (NSArray *)obj) [out addObject:FCNetMaskJSONObject(v)];
        return out;
    }
    return obj;
}

NSString *FCNetMaskSensitiveText(NSString *text) {
    if (!text.length) return text ?: @"";
    // JSON：尽量保持结构，只把敏感字段的值替换成 "***"
    NSString *trim = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trim.length > 1 && ([trim hasPrefix:@"{"] || [trim hasPrefix:@"["])) {
        NSData *d = [text dataUsingEncoding:NSUTF8StringEncoding];
        id obj = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        if (obj) {
            id masked = FCNetMaskJSONObject(obj);
            NSData *md = [NSJSONSerialization dataWithJSONObject:masked
                                                         options:NSJSONWritingPrettyPrinted
                                                           error:nil];
            if (md) {
                NSString *ms = [[NSString alloc] initWithData:md encoding:NSUTF8StringEncoding];
                if (ms.length) return ms;
            }
        }
    }
    NSString *out = text;
    // JSON 片段（即使整段不是合法 JSON，也尽量把敏感键的值遮掉）
    NSArray<NSString *> *patterns = @[
        @"(?i)(\"[^\"]*(?:token|session|password|passwd|pwd|secret|authorization|cookie|ticket|signature)[^\"]*\"\\s*:\\s*\")([^\"]*)(\")",
        @"(?i)(\"[^\"]*(?:token|session|password|passwd|pwd|secret|authorization|cookie|ticket|signature)[^\"]*\"\\s*:\\s*)([^,}\\]\\s]+)",
        @"(?i)((?:^|[?&])(?:[^=&]*(?:token|session|password|passwd|pwd|secret|authorization|cookie|ticket|signature)[^=&]*)=)([^&#\\s]*)",
    ];
    NSArray<NSString *> *templates = @[@"$1***$3", @"$1\"***\"", @"$1***"];
    for (NSUInteger i = 0; i < patterns.count; i++) {
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:patterns[i]
                                                                            options:0 error:nil];
        if (!re) continue;
        out = [re stringByReplacingMatchesInString:out options:0
                                             range:NSMakeRange(0, out.length)
                                      withTemplate:templates[i]];
    }
    return out;
}

// v53：静态资源判定——图片/脚本/字体/音视频不接管。
// 接管意味着「我们自己重发一次」，对几百 KB 的图片纯属浪费，还会拖慢首屏。
// 老大真正要看的是 API 接口的 body，静态资源跳过不影响使用。
static BOOL FCNetIsStaticResource(NSString *url) {
    if (!url.length) return NO;
    NSString *p = url.lowercaseString;
    NSRange q = [p rangeOfString:@"?"];
    if (q.location != NSNotFound) p = [p substringToIndex:q.location];
    static NSArray<NSString *> *exts = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ exts = @[
        @".png", @".jpg", @".jpeg", @".gif", @".webp", @".svg", @".ico", @".heic", @".avif",
        @".css", @".js", @".map",
        @".woff", @".woff2", @".ttf", @".otf",
        @".mp4", @".mp3", @".m4a", @".aac", @".wav",
        @".zip", @".7z", @".apk", @".ipa",
    ]; });
    for (NSString *e in exts) if ([p hasSuffix:e]) return YES;
    return NO;
}

// v57：只读取 HTTPBody，绝不消费 HTTPBodyStream。
// stream 只能顺序读一次；一旦我们把它读掉，App 重发时就拿不到 body，请求会被截断/损坏。
// 对 stream 请求只采集请求头与 URL，body 标记为未采集，原 stream 原样转发。
static NSData *FCNetCapturedRequestBody(NSURLRequest *req) {
    if (!req) return nil;
    return req.HTTPBody;
}

// v57：净化响应头。NSURLSession 会自动解压 gzip 并剥离分块，因此回给 App 的 data
// 已经是「解压后」的字节；原响应里的编码/长度/分块/校验头必须全部去掉，否则 App
// 会按旧头再次解压或按旧长度截断 → 解析失败。返回一份可继续修改的字典。
static NSMutableDictionary *FCNetSanitizedHeaderDict(NSHTTPURLResponse *hr) {
    if (!hr) return [NSMutableDictionary dictionary];
    NSDictionary *raw = [hr allHeaderFields] ?: @{};
    static NSSet<NSString *> *drop = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ drop = [NSSet setWithArray:@[
        @"content-encoding", @"content-length", @"transfer-encoding",
        @"connection", @"keep-alive", @"proxy-connection", @"trailer", @"te", @"upgrade",
        @"content-range", @"content-md5", @"digest", @"content-digest", @"repr-digest",
    ]]; });
    NSMutableDictionary *h = [NSMutableDictionary dictionaryWithCapacity:raw.count];
    for (id k in raw) {
        NSString *ks = [k isKindOfClass:[NSString class]] ? k : [k description];
        if (!ks.length) continue;
        if ([drop containsObject:ks.lowercaseString]) continue;
        h[ks] = raw[k];
    }
    return h;
}

static NSHTTPURLResponse *FCNetResponseWithHeaders(NSHTTPURLResponse *hr,
                                                   NSDictionary *headers,
                                                   NSUInteger bodyLen) {
    if (!hr) return nil;
    NSMutableDictionary *h = [NSMutableDictionary dictionaryWithDictionary:headers ?: @{}];
    h[@"Content-Length"] = [NSString stringWithFormat:@"%lu", (unsigned long)bodyLen];
    NSHTTPURLResponse *out = [[NSHTTPURLResponse alloc] initWithURL:hr.URL
                                                        statusCode:hr.statusCode
                                                       HTTPVersion:@"HTTP/1.1"
                                                      headerFields:h];
    return out ?: hr;
}

static NSURLCacheStoragePolicy FCNetCachePolicyForRequest(NSURLRequest *req, BOOL modified) {
    if (modified) return NSURLCacheStorageNotAllowed;
    switch (req.cachePolicy) {
        case NSURLRequestReloadIgnoringLocalCacheData:
        case NSURLRequestReloadIgnoringLocalAndRemoteCacheData:
            return NSURLCacheStorageNotAllowed;
        default:
            return NSURLCacheStorageAllowed;
    }
}

// v53：去重——同一个请求会被两条路各记一次（NSURLProtocol 的「协议」+ Deep 档
// URLSession hook 的「会话」），不去重的话老大看到的是每条请求两行、以为抓重了。
// 判据：method+url 相同、时间差 2 秒内、且**来源不同** → 视为同一次请求。
// 来源相同不去重（那是 App 真的重复请求，比如轮询，必须如实显示）。
static BOOL FCNetIsCrossSourceDup(FCNetRecord *rec) {
    if (!rec.url.length) return NO;
    NSTimeInterval now = rec.date.timeIntervalSince1970;
    for (NSInteger i = (NSInteger)gRecords.count - 1; i >= 0; i--) {
        FCNetRecord *e = gRecords[(NSUInteger)i];
        if (fabs(now - e.date.timeIntervalSince1970) >= 2.0) break;   // 从尾部往前，超出窗口就停
        if (![e.method isEqualToString:rec.method ?: @""]) continue;
        if (![e.url isEqualToString:rec.url]) continue;
        if ([e.source isEqualToString:rec.source ?: @""]) continue;
        return YES;
    }
    return NO;
}

static void FCNetPushRecord(FCNetRecord *rec) {
    if (!rec) return;
    @synchronized (FCNetLock()) {
        if (!gRecords) gRecords = [NSMutableArray array];
        if (FCNetIsCrossSourceDup(rec)) return;   // v53：跨来源重复，丢弃
        rec.rid = ++gNetRid;
        [gRecords addObject:rec];
        if (gRecords.count > kMaxRecords)
            [gRecords removeObjectsInRange:NSMakeRange(0, gRecords.count - kMaxRecords)];
    }
    // 面板开着就顺手刷一下（节流由面板自己做）。放锁外面——刷面板要读记录，锁里调会自锁。
    FCNetRefreshPanelIfVisible();
}

static NSRegularExpression *FCNetRegex(NSString *pattern) {
    if (!pattern.length) return nil;
    @synchronized (FCNetLock()) {
        if (!gRegexCache) gRegexCache = [NSMutableDictionary dictionary];
        NSRegularExpression *re = gRegexCache[pattern];
        if (re) return re;
        NSError *err = nil;
        re = [NSRegularExpression regularExpressionWithPattern:pattern
                                                      options:NSRegularExpressionCaseInsensitive
                                                        error:&err];
        if (!re) return nil;
        gRegexCache[pattern] = re;
        return re;
    }
}

#pragma mark - 规则引擎

// 规则结构（全部可选，缺省即「不匹配 / 不动作」）：
//   url      正则，匹配完整 URL
//   method   GET / POST / *（缺省 *）
//   enabled  @YES/@NO（缺省 YES）
//   block    @YES → 直接阻断
//   mock     字典 {status, headers, body} → 造一个假响应
//   reqHeadersSet    字典 → 覆盖请求头
//   reqHeadersRemove 数组 → 删除请求头
//   reqBodyFind/reqBodyReplace   请求体字符串替换
//   respHeadersSet   字典 → 覆盖响应头
//   respBodyFind/respBodyReplace 响应体字符串替换
static NSArray<NSDictionary *> *FCNetLoadRules(void) {
    @synchronized (FCNetLock()) {
        if (gRuleCache) return gRuleCache;
        NSArray *raw = [[NSUserDefaults standardUserDefaults] arrayForKey:kFCNetRulesKey];
        NSMutableArray *a = [NSMutableArray array];
        for (id o in raw) if ([o isKindOfClass:[NSDictionary class]]) [a addObject:o];
        // v76：按 addedAt 升序（旧规则在前，同时间保持原顺序）。
        NSArray *sorted = [a sortedArrayWithOptions:NSSortStable usingComparator:
            ^NSComparisonResult(NSDictionary *x, NSDictionary *y) {
                double tx = [x[@"addedAt"] isKindOfClass:[NSNumber class]] ? [x[@"addedAt"] doubleValue] : 0;
                double ty = [y[@"addedAt"] isKindOfClass:[NSNumber class]] ? [y[@"addedAt"] doubleValue] : 0;
                if (tx < ty) return NSOrderedAscending;
                if (tx > ty) return NSOrderedDescending;
                return NSOrderedSame;
            }];
        // 一次性赋值：读端要么看到旧数组、要么看到新数组，永远不会看到「加了一半」的
        gRuleCache = [NSMutableArray arrayWithArray:sorted];
        return gRuleCache;
    }
}

NSArray<NSDictionary *> *FCNetRules(void) { return [FCNetLoadRules() copy]; }

void FCNetSetRules(NSArray<NSDictionary *> *rules) {
    NSMutableArray *a = [NSMutableArray array];
    for (id o in rules) {
        if (![o isKindOfClass:[NSDictionary class]]) continue;
        if (![a containsObject:o]) [a addObject:o];   // v57：相同规则只保留一条
    }
    [a sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSDictionary *x, NSDictionary *y) {
        double tx = [x[@"addedAt"] isKindOfClass:[NSNumber class]] ? [x[@"addedAt"] doubleValue] : 0;
        double ty = [y[@"addedAt"] isKindOfClass:[NSNumber class]] ? [y[@"addedAt"] doubleValue] : 0;
        if (tx < ty) return NSOrderedAscending;
        if (tx > ty) return NSOrderedDescending;
        return NSOrderedSame;
    }];
    @synchronized (FCNetLock()) { gRuleCache = a; }
    [[NSUserDefaults standardUserDefaults] setObject:a forKey:kFCNetRulesKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

void FCNetAddRule(NSDictionary *rule) {
    if (![rule isKindOfClass:[NSDictionary class]]) return;
    NSMutableArray *a = [NSMutableArray arrayWithArray:FCNetLoadRules()];
    NSMutableDictionary *r = [rule mutableCopy];
    [r removeObjectForKey:@"addedAt"];
    for (NSDictionary *e in a) {
        NSMutableDictionary *ee = [e mutableCopy];
        [ee removeObjectForKey:@"addedAt"];
        if ([ee isEqualToDictionary:r]) return;   // v57：忽略时间戳后判重
    }
    if (!r[@"addedAt"]) r[@"addedAt"] = @([[NSDate date] timeIntervalSince1970]);
    [a addObject:r];
    FCNetSetRules(a);
}

void FCNetRemoveRuleAtIndex(NSUInteger idx) {
    NSMutableArray *a = [NSMutableArray arrayWithArray:FCNetLoadRules()];
    if (idx >= a.count) return;
    [a removeObjectAtIndex:idx];
    FCNetSetRules(a);
}

NSString *FCNetRuleExplain(NSDictionary *rule) {
    if (![rule isKindOfClass:[NSDictionary class]]) return @"(无效规则)";
    NSMutableArray *parts = [NSMutableArray array];
    NSString *m = [rule[@"method"] isKindOfClass:[NSString class]] ? rule[@"method"] : nil;
    [parts addObject:(m.length ? m.uppercaseString : @"*")];
    NSString *u = [rule[@"url"] isKindOfClass:[NSString class]] ? rule[@"url"] : nil;
    [parts addObject:(u.length ? u : @"(任意 URL)")];
    NSMutableArray *acts = [NSMutableArray array];
    if ([rule[@"block"] boolValue]) [acts addObject:@"阻断"];
    if ([rule[@"mock"] isKindOfClass:[NSDictionary class]]) [acts addObject:@"伪造响应"];
    if ([rule[@"reqHeadersSet"] isKindOfClass:[NSDictionary class]]) [acts addObject:@"改请求头"];
    if ([rule[@"reqHeadersRemove"] isKindOfClass:[NSArray class]]) [acts addObject:@"删请求头"];
    if ([rule[@"reqBodyFind"] isKindOfClass:[NSString class]]) [acts addObject:@"改请求体"];
    if ([rule[@"respHeadersSet"] isKindOfClass:[NSDictionary class]]) [acts addObject:@"改响应头"];
    if ([rule[@"respHeadersRemove"] isKindOfClass:[NSArray class]]) [acts addObject:@"删响应头"];
    if ([rule[@"respJSONSet"] isKindOfClass:[NSDictionary class]]) [acts addObject:@"改JSON字段"];
    if ([rule[@"respBodyFind"] isKindOfClass:[NSString class]]) [acts addObject:@"改响应体"];
    NSString *name = [rule[@"name"] isKindOfClass:[NSString class]] ? rule[@"name"] : nil;
    NSString *tail = acts.count ? [acts componentsJoinedByString:@"/"] : @"(无动作)";
    double ts = [rule[@"addedAt"] isKindOfClass:[NSNumber class]] ? [rule[@"addedAt"] doubleValue] : 0;
    NSString *timePrefix = @"[历史] ";
    if (ts > 0) {
        static NSDateFormatter *fmt = nil;
        static dispatch_once_t once;
        dispatch_once(&once, ^{
            fmt = [[NSDateFormatter alloc] init];
            fmt.dateFormat = @"yyyy-MM-dd HH:mm";
        });
        timePrefix = [NSString stringWithFormat:@"[%@] ", [fmt stringFromDate:[NSDate dateWithTimeIntervalSince1970:ts]]];
    }
    return [NSString stringWithFormat:@"%@%@%@ → %@",
            timePrefix,
            name.length ? [name stringByAppendingString:@": "] : @"",
            [parts componentsJoinedByString:@" "], tail];
}

// v58：淘宝内置开屏拦截（参考两个第三方淘宝去广告 dylib 的 URL 特征）。
// 只在淘宝/天猫进程生效，且受「内置规则」总开关控制；不进用户规则表，避免被误删。
// 用 block 而不是 about:blank：请求直接失败 → 开屏加载器走「无广告」分支，
// 不依赖业务类名，淘宝改版也不容易失效。
static NSArray<NSDictionary *> *FCNetBuiltinRules(void) {
    static NSArray<NSDictionary *> *rules = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        rules = @[
            @{ @"name": @"淘宝开屏(tao_splash)", @"method": @"*", @"enabled": @YES,
               @"url": @"tao_splash", @"block": @YES },
            @{ @"name": @"淘宝开屏(云视频查询)", @"method": @"*", @"enabled": @YES,
               @"url": @"guide-acs\\.m\\.taobao\\.com/gw/mtop\\.taobao\\.cloudvideo\\.video\\.query",
               @"block": @YES },
            @{ @"name": @"淘宝开屏(首页开屏接口)", @"method": @"*", @"enabled": @YES,
               @"url": @"guide-acs\\.m\\.taobao\\.com/gw/mtop\\.taobao\\.wireless\\.home\\.splash\\.awesome\\.get",
               @"block": @YES },
        ];
    });
    return rules;
}

static BOOL FCNetBuiltinRulesActive(void) {
    static BOOL taobao = NO;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *bid = [[[NSBundle mainBundle] bundleIdentifier] lowercaseString] ?: @"";
        taobao = [bid containsString:@"taobao"] || [bid containsString:@"tmall"];
    });
    if (!taobao) return NO;
    return ![[NSUserDefaults standardUserDefaults] boolForKey:@"FCAdBlockBuiltinOff_v1"];
}

// v57：收集**所有**命中的启用规则（按用户规则顺序）。旧实现命中第一条就返回，
// 而自动分析会给同一接口生成多条规则（如多个广告开关），导致只有第一条生效。
// v58：淘宝进程额外并入内置开屏规则。
static NSArray<NSDictionary *> *FCNetRulesForRequest(NSURLRequest *req) {
    if (!req.URL) return @[];
    NSString *urlStr = req.URL.absoluteString;
    NSString *method = req.HTTPMethod.length ? req.HTTPMethod.uppercaseString : @"GET";
    NSMutableArray<NSDictionary *> *all = [NSMutableArray arrayWithArray:FCNetLoadRules()];
    if (FCNetBuiltinRulesActive()) [all addObjectsFromArray:FCNetBuiltinRules()];
    NSMutableArray<NSDictionary *> *out = [NSMutableArray array];
    for (NSDictionary *r in all) {
        if (![r isKindOfClass:[NSDictionary class]]) continue;
        if ([r[@"enabled"] isKindOfClass:[NSNumber class]] && ![r[@"enabled"] boolValue]) continue;
        NSString *rm = [r[@"method"] isKindOfClass:[NSString class]] ? r[@"method"] : nil;
        if (rm.length && ![rm isEqualToString:@"*"] &&
            ![rm.uppercaseString isEqualToString:method]) continue;
        NSString *pattern = [r[@"url"] isKindOfClass:[NSString class]] ? r[@"url"] : nil;
        if (!pattern.length) { [out addObject:r]; continue; }   // 没写 URL = 匹配全部
        NSRegularExpression *re = FCNetRegex(pattern);
        if (!re) continue;
        if ([re numberOfMatchesInString:urlStr options:0
                                  range:NSMakeRange(0, urlStr.length)] > 0) [out addObject:r];
    }
    return out;
}

static BOOL FCNetHasRuleForRequest(NSURLRequest *req) {
    return FCNetRulesForRequest(req).count > 0;
}

#pragma mark - 采集

void FCNetSetEnabled(BOOL on) {
    @synchronized (FCNetLock()) { gNetOn = on; }
    [[NSUserDefaults standardUserDefaults] setBool:on forKey:kFCNetEnabledKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
    if (on) {
        if (!gRecords) gRecords = [NSMutableArray array];
        // NSURLProtocol 注册是合法 API（不是 hook），Pure 档也能用。
        // v53：不再只在「开」的时候注册——注册本身无副作用（canInit 里看 gNetOn），
        // 总是注册可以避免「先开面板再点开关」的时序问题。
        static dispatch_once_t once;
        dispatch_once(&once, ^{
            Class proto = NSClassFromString(@"FCNetProtocol");
            if (proto) [NSURLProtocol registerClass:proto];
            NSLog(@"[FCAdBlock] 网络采集：NSURLProtocol 注册 %@", proto ? @"成功" : @"失败(类不存在)");
        });
#ifdef FC_DEEP_HOOKS
        // v53 关键修复：上一版只在 FCNetBootstrap 里装 hook，而 Bootstrap 在采集关闭时
        // 直接 return 了 —— 结果「先启动 App、再点开采集」时 hook 从来没装过，
        // Deep 档也只能靠 NSURLProtocol，走 delegate 的请求一条都看不到。
        static dispatch_once_t onceHook;
        dispatch_once(&onceHook, ^{ FCNetInstallHooks(); });
#endif
    } else {
        // 关掉采集不清记录——老大可能只是想停一下再看
    }
}

BOOL FCNetEnabled(void) {
    @synchronized (FCNetLock()) { return gNetOn; }
}

BOOL FCNetListenOnly(void) {
    @synchronized (FCNetLock()) { return gNetListenOnly; }
}
void FCNetSetListenOnly(BOOL on) {
    @synchronized (FCNetLock()) { gNetListenOnly = on; }
    [[NSUserDefaults standardUserDefaults] setBool:on forKey:kFCNetListenKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

NSUInteger FCNetHandledCount(void) {
    @synchronized (FCNetLock()) { return gNetHandledCount; }
}
NSUInteger FCNetStaticSkipCount(void) {
    @synchronized (FCNetLock()) { return gNetStaticSkip; }
}

NSArray<FCNetRecord *> *FCNetRecords(void) {
    @synchronized (FCNetLock()) { return gRecords ? [gRecords copy] : @[]; }
}
NSUInteger FCNetRecordCount(void) {
    @synchronized (FCNetLock()) { return gRecords.count; }
}

void FCNetClearRecords(void) {
    @synchronized (FCNetLock()) { [gRecords removeAllObjects]; }
    FCNetRefreshPanelIfVisible();
}

// v57：重发请求用的会话。显式接上共享 Cookie / 凭据 / 缓存，尽量贴近 App 原会话；
// 自定义 TLS、代理、URLProtocolClasses 无法从单个 NSURLRequest 还原，这是本模块的固有限制。
static NSURLSession *FCNetSharedSession(void) {
    static NSURLSession *session = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration defaultSessionConfiguration];
        cfg.HTTPCookieStorage = [NSHTTPCookieStorage sharedHTTPCookieStorage];
        cfg.URLCredentialStorage = [NSURLCredentialStorage sharedCredentialStorage];
        cfg.URLCache = [NSURLCache sharedURLCache];
        cfg.HTTPShouldSetCookies = YES;
        cfg.requestCachePolicy = NSURLRequestUseProtocolCachePolicy;
        cfg.timeoutIntervalForRequest = 60;
        session = [NSURLSession sessionWithConfiguration:cfg delegate:nil delegateQueue:nil];
    });
    return session;
}

// v57：把规则里的响应头改写应用到已净化的头字典上。
static void FCNetApplyResponseHeaderRules(NSArray<NSDictionary *> *rules, NSMutableDictionary *headers) {
    if (![rules isKindOfClass:[NSArray class]] || ![headers isKindOfClass:[NSMutableDictionary class]]) return;
    for (NSDictionary *rule in rules) {
        if (![rule isKindOfClass:[NSDictionary class]]) continue;
        NSDictionary *setH = rule[@"respHeadersSet"];
        if ([setH isKindOfClass:[NSDictionary class]]) {
            for (id k in setH) {
                if (![k isKindOfClass:[NSString class]]) continue;
                id v = setH[k];
                headers[k] = [v isKindOfClass:[NSString class]] ? v : [v description];
            }
        }
        NSArray *rmH = rule[@"respHeadersRemove"];
        if ([rmH isKindOfClass:[NSArray class]]) {
            for (id k in rmH) {
                if (![k isKindOfClass:[NSString class]]) continue;
                for (NSString *hk in [headers.allKeys copy]) {
                    if ([hk caseInsensitiveCompare:k] == NSOrderedSame) [headers removeObjectForKey:hk];
                }
            }
        }
    }
}

// v57：JSON 路径（a.b[0].c）定位与修改。使用 mutableContainers 解析后原地修改，
// 避免旧实现「按字段名找第一次出现」在嵌套/重复字段时改错位置。
static NSArray<NSString *> *FCNetJSONPathTokens(NSString *path) {
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    NSString *p = [path stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!p.length) return out;
    NSUInteger i = 0;
    while (i < p.length) {
        unichar c = [p characterAtIndex:i];
        if (c == '.') { i++; continue; }
        if (c == '[') {
            NSUInteger j = i + 1;
            while (j < p.length && [p characterAtIndex:j] != ']') j++;
            if (j >= p.length) break;
            [out addObject:[p substringWithRange:NSMakeRange(i, j - i + 1)]];
            i = j + 1;
            continue;
        }
        NSUInteger j = i;
        while (j < p.length && [p characterAtIndex:j] != '.' && [p characterAtIndex:j] != '[') j++;
        if (j > i) [out addObject:[p substringWithRange:NSMakeRange(i, j - i)]];
        i = j;
    }
    return out;
}

static BOOL FCNetJSONSetValueAtPath(id root, NSString *path, id value) {
    NSArray<NSString *> *tokens = FCNetJSONPathTokens(path);
    if (!tokens.count || !root) return NO;
    id cur = root;
    for (NSUInteger i = 0; i + 1 < tokens.count; i++) {
        NSString *t = tokens[i];
        if ([t hasPrefix:@"["] && [t hasSuffix:@"]"]) {
            if (![cur isKindOfClass:[NSMutableArray class]]) return NO;
            NSInteger idx = [[t substringWithRange:NSMakeRange(1, t.length - 2)] integerValue];
            NSMutableArray *arr = (NSMutableArray *)cur;
            if (idx < 0 || (NSUInteger)idx >= arr.count) return NO;
            cur = arr[(NSUInteger)idx];
        } else {
            if (![cur isKindOfClass:[NSMutableDictionary class]]) return NO;
            NSMutableDictionary *d = (NSMutableDictionary *)cur;
            cur = d[t];
            if (!cur) return NO;
        }
    }
    NSString *last = tokens.lastObject;
    id newVal = value ?: [NSNull null];
    if ([last hasPrefix:@"["] && [last hasSuffix:@"]"]) {
        if (![cur isKindOfClass:[NSMutableArray class]]) return NO;
        NSMutableArray *arr = (NSMutableArray *)cur;
        NSInteger idx = [[last substringWithRange:NSMakeRange(1, last.length - 2)] integerValue];
        if (idx < 0 || (NSUInteger)idx >= arr.count) return NO;
        arr[(NSUInteger)idx] = newVal;
        return YES;
    }
    if (![cur isKindOfClass:[NSMutableDictionary class]]) return NO;
    NSMutableDictionary *d = (NSMutableDictionary *)cur;
    if (!d[last]) return NO;   // 只修改已存在的字段，避免凭空造结构
    d[last] = newVal;
    return YES;
}

static NSData *FCNetApplyJSONRules(NSData *data, NSDictionary *jsonSet) {
    if (!data.length || ![jsonSet isKindOfClass:[NSDictionary class]] || !jsonSet.count) return nil;
    id root = [NSJSONSerialization JSONObjectWithData:data
                                              options:NSJSONReadingMutableContainers
                                                error:nil];
    if (!root) return nil;
    BOOL changed = NO;
    for (id k in jsonSet) {
        if (![k isKindOfClass:[NSString class]]) continue;
        if (FCNetJSONSetValueAtPath(root, k, jsonSet[k])) changed = YES;
    }
    if (!changed) return nil;
    return [NSJSONSerialization dataWithJSONObject:root options:0 error:nil];
}

#pragma mark - NSURLProtocol 接管层（改写 / 伪造 / 阻断）

// 只在「命中规则」时接管。没命中一律 return NO 完全透传——这是不影响正常网络的前提。
@interface FCNetProtocol : NSURLProtocol
@property (nonatomic, strong) NSURLSessionDataTask *fcTask;
@property (nonatomic, assign) BOOL fcStopped;   // v52：已 stopLoading，回调里不再打扰 client
// 这两个方法定义在下面，这里先声明——否则 startLoading 里调用时编译器按 id 处理，
// applyResponseRules 返回 NSData* 会被当成 id，虽然能编过但类型丢了，容易埋坑。
- (void)applyRequestRules:(NSArray<NSDictionary *> *)rules to:(NSMutableURLRequest *)m;
- (NSData *)applyResponseRules:(NSArray<NSDictionary *> *)rules data:(NSData *)data
                          resp:(NSURLResponse *)resp rec:(FCNetRecord *)rec;
@end

@implementation FCNetProtocol

+ (BOOL)canInitWithRequest:(NSURLRequest *)request {
    // v57：安全模式最先判断——不接管、不采集、不执行任何改写规则，App 网络零影响。
    if (FCNetListenOnly()) return NO;
    if (!request.URL) return NO;
    NSString *scheme = request.URL.scheme.lowercaseString;
    if (![scheme isEqualToString:@"http"] && ![scheme isEqualToString:@"https"]) return NO;
    // 防递归：我们自己发出去的请求带着这个标记
    if ([NSURLProtocol propertyForKey:kFCNetHandled inRequest:request]) return NO;
    NSString *url = request.URL.absoluteString;
    if (url.length > 4000) return NO;

    // ① 命中改写规则 → 必须接管，否则改不了。规则独立于采集开关：
    //    关掉采集只停止记录，不应让已经配置好的拦截/改写规则失效。
    if (FCNetHasRuleForRequest(request)) return YES;

    // ② 采集关闭 → 不接管
    if (!FCNetEnabled()) return NO;

    // ③ 静态资源跳过：图片/脚本/字体/音视频接管等于白重发一遍，拖慢首屏
    if (FCNetIsStaticResource(url)) {
        @synchronized (FCNetLock()) { gNetStaticSkip++; }
        return NO;
    }

    // ④ 其余一律接管 —— 这才是「采集」的本体。
    //    v52 这里写的是 `return FCNetRuleForRequest(request) != nil;`，
    //    等于「没建改写规则就一条都不记」→ 老大看到的面板永远是空的。
    //    采集和改写是两件事：采集无条件做，改写才看规则。
    return YES;
}

+ (NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)request { return request; }

+ (BOOL)requestIsCacheEquivalent:(NSURLRequest *)a toRequest:(NSURLRequest *)b {
    if (a == b) return YES;
    if (!a || !b) return NO;
    if (![a.URL isEqual:b.URL]) return NO;
    NSString *ma = a.HTTPMethod.length ? a.HTTPMethod.uppercaseString : @"GET";
    NSString *mb = b.HTTPMethod.length ? b.HTTPMethod.uppercaseString : @"GET";
    if (![ma isEqualToString:mb]) return NO;
    if (a.cachePolicy != b.cachePolicy) return NO;
    return YES;
}

- (void)stopLoading {
    self.fcStopped = YES;   // v52：先立标记，之后到达的回调一律丢弃
    if (self.fcTask) { [self.fcTask cancel]; self.fcTask = nil; }
}

- (void)startLoading {
    NSURLRequest *origin = self.request;
    NSArray<NSDictionary *> *rules = FCNetRulesForRequest(origin);
    BOOL collect = FCNetEnabled();   // v57：采集关闭时仍执行规则，只是不记录
    if (collect) {
        @synchronized (FCNetLock()) { gNetHandledCount++; }
    }

    FCNetRecord *rec = [FCNetRecord new];
    rec.date = [NSDate date];
    rec.method = origin.HTTPMethod.length ? origin.HTTPMethod.uppercaseString : @"GET";
    rec.url = origin.URL.absoluteString;
    rec.suspectScore = FCNetUrlSuspectScore(rec.url);   // v56：列表标红用
    rec.host = origin.URL.host;
    rec.path = origin.URL.path.length ? origin.URL.path : @"/";
    rec.reqHeaders = FCNetHeaders([origin allHTTPHeaderFields]);
    // v57：只采集 HTTPBody；HTTPBodyStream 不消费，原样转发（见函数注释）。
    NSData *reqBody = FCNetCapturedRequestBody(origin);
    rec.reqBody = FCNetClip(reqBody);
    rec.source = @"协议";
    if (!reqBody.length && origin.HTTPBodyStream) {
        rec.note = @"请求体为 HTTPBodyStream（未采集，原样转发）";
    }
    // v57：把所有命中的规则名拼进 note，便于看清这次执行了哪些动作。
    NSMutableArray<NSString *> *hitNames = [NSMutableArray array];
    for (NSDictionary *r in rules) {
        NSString *rn = [r[@"name"] isKindOfClass:[NSString class]] ? r[@"name"] : @"规则";
        if (rn.length) [hitNames addObject:rn];
    }
    if (hitNames.count) {
        NSString *joined = [hitNames componentsJoinedByString:@" / "];
        NSString *hitNote = [@"命中: " stringByAppendingString:joined];
        rec.note = rec.note.length ? [rec.note stringByAppendingFormat:@" / %@", hitNote] : hitNote;
    }

    // ① 阻断
    NSDictionary *blockRule = nil;
    for (NSDictionary *r in rules) {
        if ([r[@"block"] boolValue]) { blockRule = r; break; }
    }
    if (blockRule) {
        rec.status = -1;
        rec.failed = YES;
        rec.errText = @"已被规则阻断";
        rec.note = @"已阻断";
        if (collect) FCNetPushRecord(rec);
        NSError *e = [NSError errorWithDomain:@"FCNet" code:-999
                                     userInfo:@{NSLocalizedDescriptionKey: @"FCNet blocked"}];
        [self.client URLProtocol:self didFailWithError:e];
        return;
    }

    // ② 伪造响应
    NSDictionary *mock = nil;
    for (NSDictionary *r in rules) {
        if ([r[@"mock"] isKindOfClass:[NSDictionary class]]) { mock = r[@"mock"]; break; }
    }
    if ([mock isKindOfClass:[NSDictionary class]]) {
        NSInteger st = [mock[@"status"] integerValue] ?: 200;
        NSDictionary *hs = FCNetHeaders(mock[@"headers"]) ?: @{@"Content-Type": @"application/json"};
        NSString *bodyStr = mock[@"body"];
        NSData *body = [bodyStr isKindOfClass:[NSString class]]
            ? [bodyStr dataUsingEncoding:NSUTF8StringEncoding] : nil;
        if (body.length) {
            NSData *rw = [self applyResponseRules:rules data:body resp:nil rec:rec];
            if (rw) body = rw;
        }
        NSHTTPURLResponse *resp = [[NSHTTPURLResponse alloc] initWithURL:origin.URL
                                                             statusCode:st
                                                            HTTPVersion:@"HTTP/1.1"
                                                           headerFields:hs];
        rec.status = st;
        rec.respHeaders = hs;
        rec.respBody = FCNetClip(body);
        rec.note = @"已伪造响应";
        rec.cost = 0;
        if (collect) FCNetPushRecord(rec);
        [self.client URLProtocol:self didReceiveResponse:resp cacheStoragePolicy:NSURLCacheStorageNotAllowed];
        if (body.length) [self.client URLProtocol:self didLoadData:body];
        [self.client URLProtocolDidFinishLoading:self];
        return;
    }

    // ③ 应用请求改写后自己发
    NSMutableURLRequest *m = [origin mutableCopy];
    [self applyRequestRules:rules to:m];
    // 保留原请求的会话语义（缓存策略、超时、Cookie 处理等）；mutableCopy 已带上大部分字段。
    m.cachePolicy = origin.cachePolicy;
    m.timeoutInterval = origin.timeoutInterval;
    m.HTTPShouldHandleCookies = origin.HTTPShouldHandleCookies;
    [NSURLProtocol setProperty:@YES forKey:kFCNetHandled inRequest:m];

    NSTimeInterval t0 = CFAbsoluteTimeGetCurrent();
    __weak typeof(self) weakSelf = self;
    self.fcTask = [FCNetSharedSession()
        dataTaskWithRequest:m
        completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
            typeof(self) self_ = weakSelf;
            if (!self_) return;
            // v52：被 stopLoading 取消的请求，回调可能还在路上——此时再向 client 发消息
            // 会撞上已失效的协议实例（真机表现为偶发崩溃）。立过标记就直接丢。
            if (self_.fcStopped) return;
            rec.cost = CFAbsoluteTimeGetCurrent() - t0;
            if ([resp isKindOfClass:[NSHTTPURLResponse class]]) {
                NSHTTPURLResponse *hr = (NSHTTPURLResponse *)resp;
                rec.status = hr.statusCode;
                rec.respHeaders = FCNetHeaders([hr allHeaderFields]);
                // 记录里保留的是服务器原始头（更真实）；但 sharedSession 已自动解压 gzip，
                // 标注一下，免得老大看到 Content-Encoding: gzip 却看到明文 body 而困惑
                NSDictionary *oh = [hr allHeaderFields];
                if (oh[@"Content-Encoding"] || oh[@"content-encoding"]) {
                    rec.note = rec.note.length
                        ? [rec.note stringByAppendingString:@" / 响应体已解压(gzip)"]
                        : @"响应体已解压(gzip)";
                }
            }
            NSData *finalData = data ?: [NSData data];
            // ④ 响应改写（在回给 App 之前）
            NSData *rewritten = [self_ applyResponseRules:rules data:finalData resp:resp rec:rec];
            if (rewritten) finalData = rewritten;
            rec.respBody = FCNetClip(finalData);
            if (err) { rec.failed = YES; rec.errText = err.localizedDescription; }
            if (collect) FCNetPushRecord(rec);

            if (err) {
                [self_.client URLProtocol:self_ didFailWithError:err];
                return;
            }
            if (resp) {
                // v57：净化响应头 + 应用规则里的响应头改写，再补上新的 Content-Length。
                NSURLResponse *outResp = resp;
                if ([resp isKindOfClass:[NSHTTPURLResponse class]]) {
                    NSHTTPURLResponse *hr = (NSHTTPURLResponse *)resp;
                    NSMutableDictionary *h = FCNetSanitizedHeaderDict(hr);
                    FCNetApplyResponseHeaderRules(rules, h);
                    outResp = FCNetResponseWithHeaders(hr, h, finalData.length);
                }
                NSURLCacheStoragePolicy policy = FCNetCachePolicyForRequest(origin, rules.count > 0);
                [self_.client URLProtocol:self_ didReceiveResponse:outResp
                       cacheStoragePolicy:policy];
            }
            if (finalData.length) [self_.client URLProtocol:self_ didLoadData:finalData];
            [self_.client URLProtocolDidFinishLoading:self_];
        }];
    if (self.fcTask) [self.fcTask resume];
}

- (void)applyRequestRules:(NSArray<NSDictionary *> *)rules to:(NSMutableURLRequest *)m {
    if (![rules isKindOfClass:[NSArray class]] || !m) return;
    for (NSDictionary *rule in rules) {
        if (![rule isKindOfClass:[NSDictionary class]]) continue;
        NSDictionary *setH = rule[@"reqHeadersSet"];
        if ([setH isKindOfClass:[NSDictionary class]]) {
            for (NSString *k in setH) [m setValue:[setH[k] description] forHTTPHeaderField:k];
        }
        NSArray *rmH = rule[@"reqHeadersRemove"];
        if ([rmH isKindOfClass:[NSArray class]]) {
            for (id k in rmH) if ([k isKindOfClass:[NSString class]]) [m setValue:nil forHTTPHeaderField:k];
        }
        NSString *find = rule[@"reqBodyFind"];
        NSString *repl = rule[@"reqBodyReplace"];
        if ([find isKindOfClass:[NSString class]] && find.length && m.HTTPBody.length) {
            NSString *s = [[NSString alloc] initWithData:m.HTTPBody encoding:NSUTF8StringEncoding];
            if (s.length && [s containsString:find]) {
                NSString *ns = [s stringByReplacingOccurrencesOfString:find
                                                            withString:(repl ?: @"")];
                NSData *nd = [ns dataUsingEncoding:NSUTF8StringEncoding];
                if (nd) {
                    m.HTTPBody = nd;
                    [m setValue:[NSString stringWithFormat:@"%lu", (unsigned long)nd.length]
                        forHTTPHeaderField:@"Content-Length"];
                }
            }
        }
    }
}

- (NSData *)applyResponseRules:(NSArray<NSDictionary *> *)rules data:(NSData *)data
                          resp:(NSURLResponse *)resp rec:(FCNetRecord *)rec {
    if (![rules isKindOfClass:[NSArray class]] || !data.length) return nil;
    NSData *current = data;
    BOOL changed = NO;
    for (NSDictionary *rule in rules) {
        if (![rule isKindOfClass:[NSDictionary class]]) continue;
        // ① JSON 路径改写（自动分析生成，避免字段名重复时改错位置）
        NSDictionary *jsonSet = rule[@"respJSONSet"];
        if ([jsonSet isKindOfClass:[NSDictionary class]] && jsonSet.count) {
            NSData *jd = FCNetApplyJSONRules(current, jsonSet);
            if (jd.length) { current = jd; changed = YES; }
        }
        // ② 兼容旧规则：字面替换
        NSString *find = rule[@"respBodyFind"];
        NSString *repl = rule[@"respBodyReplace"];
        if ([find isKindOfClass:[NSString class]] && find.length) {
            NSString *s = [[NSString alloc] initWithData:current encoding:NSUTF8StringEncoding];
            if (s.length && [s containsString:find]) {
                NSString *ns = [s stringByReplacingOccurrencesOfString:find withString:(repl ?: @"")];
                NSData *nd = [ns dataUsingEncoding:NSUTF8StringEncoding];
                if (nd.length) { current = nd; changed = YES; }
            }
        }
    }
    if (!changed) return nil;
    rec.note = rec.note.length ? [rec.note stringByAppendingString:@" / 已改响应"]
                               : @"已改响应";
    return current;
}

@end

#pragma mark - Deep 档：URLSession 采集（补上走 delegate 的请求）

#ifdef FC_DEEP_HOOKS

// v52：键是 NSValue(Method 指针)，不是 NSString——所以这里不能写
// NSMutableDictionary<NSString *, NSValue *>，那样 objectForKey: 只收 NSString，
// 传 NSValue 会直接 -Werror 编译失败。
static NSMutableDictionary *gOrigIMPs = nil;   // NSValue(Method) → NSValue(原 IMP)
static NSMutableSet *gHookedKeys = nil;

static BOOL FCNetHookMethod(Class cls, SEL sel, IMP tramp, NSUInteger argc) {
    if (!cls) return NO;
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return NO;
    if (!gOrigIMPs) gOrigIMPs = [NSMutableDictionary dictionary];
    NSValue *mk = [NSValue valueWithPointer:(void *)m];
    if ([gOrigIMPs objectForKey:mk]) return YES;
    if (!gHookedKeys) gHookedKeys = [NSMutableSet set];
    NSString *key = [NSString stringWithFormat:@"%s|%s", class_getName(cls), sel_getName(sel)];
    if ([gHookedKeys containsObject:key]) return YES;
    NSMethodSignature *sig = [NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(m)];
    if (!sig || sig.numberOfArguments != argc) return NO;
    IMP orig = method_getImplementation(m);
    [gOrigIMPs setObject:[NSValue valueWithPointer:orig] forKey:mk];
    method_setImplementation(m, tramp);
    [gHookedKeys addObject:key];
    return YES;
}

static IMP FCNetOrigIMP(id self, SEL sel) {
    if (!gOrigIMPs) return NULL;
    Method m = class_getInstanceMethod(object_getClass(self), sel);
    if (!m) return NULL;
    NSValue *v = [gOrigIMPs objectForKey:[NSValue valueWithPointer:(void *)m]];
    return v ? (IMP)v.pointerValue : NULL;
}

// completionHandler 版本：包一层，拿到完整 data + response
static NSURLSessionDataTask *FCHookDataTaskCH(id self, SEL _cmd, NSURLRequest *req,
                                             void (^completion)(NSData *, NSURLResponse *, NSError *)) {
    IMP orig = FCNetOrigIMP(self, _cmd);
    if (!orig) return nil;
    if (!FCNetEnabled() || !req) {
        return ((NSURLSessionDataTask *(*)(id, SEL, NSURLRequest *, id))orig)(self, _cmd, req, completion);
    }
    // 命中改写规则时原样交给下层——让 NSURLProtocol 接管去改写/伪造/阻断。
    // 注意：这里**绝不能**打 kFCNetHandled 标记，打了 canInitWithRequest 就会跳过，规则失效。
    if (FCNetHasRuleForRequest(req)) {
        return ((NSURLSessionDataTask *(*)(id, SEL, NSURLRequest *, id))orig)(self, _cmd, req, completion);
    }
    // v53：静态资源不记（图片/脚本会挤爆 100 条环形，把真正的 API 顶掉）
    if (FCNetIsStaticResource(req.URL.absoluteString)) {
        return ((NSURLSessionDataTask *(*)(id, SEL, NSURLRequest *, id))orig)(self, _cmd, req, completion);
    }
    NSString *method = req.HTTPMethod.length ? req.HTTPMethod.uppercaseString : @"GET";
    NSTimeInterval t0 = CFAbsoluteTimeGetCurrent();
    void (^wrapped)(NSData *, NSURLResponse *, NSError *) = ^(NSData *d, NSURLResponse *r, NSError *e) {
        FCNetRecord *rec = [FCNetRecord new];
        rec.date = [NSDate date];
        rec.method = method;
        rec.url = req.URL.absoluteString;
        rec.suspectScore = FCNetUrlSuspectScore(rec.url);   // v56
        rec.host = req.URL.host;
        rec.path = req.URL.path.length ? req.URL.path : @"/";
        rec.reqHeaders = FCNetHeaders([req allHTTPHeaderFields]);
        rec.reqBody = FCNetClip(req.HTTPBody);
        rec.source = @"会话";
        rec.cost = CFAbsoluteTimeGetCurrent() - t0;
        if ([r isKindOfClass:[NSHTTPURLResponse class]]) {
            rec.status = ((NSHTTPURLResponse *)r).statusCode;
            rec.respHeaders = FCNetHeaders([((NSHTTPURLResponse *)r) allHeaderFields]);
        }
        rec.respBody = FCNetClip(d);
        if (e) { rec.failed = YES; rec.errText = e.localizedDescription; }
        FCNetPushRecord(rec);
        if (completion) completion(d, r, e);
    };
    return ((NSURLSessionDataTask *(*)(id, SEL, NSURLRequest *, id))orig)(self, _cmd, req, wrapped);
}

static NSURLSessionDataTask *FCHookDataTask(id self, SEL _cmd, NSURLRequest *req) {
    IMP orig = FCNetOrigIMP(self, _cmd);
    if (!orig) return nil;
    if (!FCNetEnabled() || !req)
        return ((NSURLSessionDataTask *(*)(id, SEL, NSURLRequest *))orig)(self, _cmd, req);
    if (FCNetHasRuleForRequest(req)) {
        // 同上：交给 NSURLProtocol 接管，不打标记
        return ((NSURLSessionDataTask *(*)(id, SEL, NSURLRequest *))orig)(self, _cmd, req);
    }
    // v53：静态资源不记
    if (FCNetIsStaticResource(req.URL.absoluteString)) {
        return ((NSURLSessionDataTask *(*)(id, SEL, NSURLRequest *))orig)(self, _cmd, req);
    }
    // 走 delegate 的请求：这里只能记下请求侧，响应体靠 NSURLProtocol 旁听补不齐，
    // 所以在记录里明确标注「仅请求」，避免老大以为响应体是空的。
    // 注意：这里**不能**用 FCNetBodyOfRequest 读 HTTPBodyStream——stream 只能读一次，
    // 读完下面 orig 调用就拿到空 body，等于把 App 的请求弄坏了。只取 HTTPBody。
    FCNetRecord *rec = [FCNetRecord new];
    rec.date = [NSDate date];
    rec.method = req.HTTPMethod.length ? req.HTTPMethod.uppercaseString : @"GET";
    rec.url = req.URL.absoluteString;
    rec.suspectScore = FCNetUrlSuspectScore(rec.url);   // v56
    rec.host = req.URL.host;
    rec.path = req.URL.path.length ? req.URL.path : @"/";
    rec.reqHeaders = FCNetHeaders([req allHTTPHeaderFields]);
    rec.reqBody = FCNetClip(req.HTTPBody);
    rec.source = @"会话(delegate)";
    rec.note = @"仅请求侧（响应由 App 的 delegate 消费，未采集）";
    FCNetPushRecord(rec);
    return ((NSURLSessionDataTask *(*)(id, SEL, NSURLRequest *))orig)(self, _cmd, req);
}

static void FCNetInstallHooks(void) {
    // v53：Bootstrap 与「打开采集」两处都会调，用 once 保证只装一次（否则日志刷两遍）
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        Class sess = [NSURLSession class];
        BOOL a = FCNetHookMethod(sess, @selector(dataTaskWithRequest:completionHandler:),
                                 (IMP)FCHookDataTaskCH, 4);
        BOOL b = FCNetHookMethod(sess, @selector(dataTaskWithRequest:), (IMP)FCHookDataTask, 3);
        NSLog(@"[FCAdBlock] 网络采集hook：completion=%@ 纯task=%@",
              a ? @"装" : @"无", b ? @"装" : @"无");
    });
}

#endif  // FC_DEEP_HOOKS

#pragma mark - v59：局域网抓包导出（只读 HTTP 服务）

static NSString * const kFCNetShareKey      = @"FCNetShare_v1";
static NSString * const kFCNetShareTokenKey = @"FCNetShareToken_v1";
static const uint16_t kFCNetSharePort = 18765;
static const uint16_t kFCNetSharePortCount = 16;

static NSObject *FCShareLock(void) {
    static NSObject *lock = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ lock = [NSObject new]; });
    return lock;
}

static int gShareFD = -1;
static BOOL gShareRunning = NO;
static uint16_t gSharePort = kFCNetSharePort;
static NSString *gShareLastError = nil;

BOOL FCNetShareEnabled(void) {
    return [[NSUserDefaults standardUserDefaults] boolForKey:kFCNetShareKey];
}

BOOL FCNetShareRunning(void) {
    @synchronized (FCShareLock()) { return gShareRunning; }
}

NSUInteger FCNetSharePort(void) {
    @synchronized (FCShareLock()) {
        return gShareRunning ? (NSUInteger)gSharePort : (NSUInteger)kFCNetSharePort;
    }
}

NSString *FCNetShareLastError(void) {
    @synchronized (FCShareLock()) { return gShareLastError ?: @""; }
}

NSString *FCNetShareToken(void) {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSString *t = [ud stringForKey:kFCNetShareTokenKey];
    if (t.length < 6) {
        t = [NSString stringWithFormat:@"%08x", arc4random()];
        [ud setObject:t forKey:kFCNetShareTokenKey];
        [ud synchronize];
    }
    return t;
}

// v61：只把真实 Wi-Fi / 热点网卡当作 LAN 地址。
// 旧实现会在没有 en0 时兜底到 utun*/pdp_ip*，把 VPN 或蜂窝地址显示给电脑，
// 电脑当然连不上；这类接口必须排除。
static BOOL FCNetIsVirtualInterface(const char *name) {
    if (!name) return YES;
    static const char *skip[] = {
        "lo", "utun", "ipsec", "ppp", "pdp_ip", "awdl", "llw",
        "anpi", "gif", "stf", "vlan", "iptap", "tap", "tun"
    };
    for (size_t i = 0; i < sizeof(skip) / sizeof(skip[0]); i++) {
        if (strncmp(name, skip[i], strlen(skip[i])) == 0) return YES;
    }
    return NO;
}

static BOOL FCNetIPv4IsLAN(struct in_addr addr) {
    uint32_t v = ntohl(addr.s_addr);
    if ((v & 0xFF000000U) == 0x0A000000U) return YES;   // 10.0.0.0/8
    if ((v & 0xFFF00000U) == 0xAC100000U) return YES;   // 172.16.0.0/12
    if ((v & 0xFFFF0000U) == 0xC0A80000U) return YES;   // 192.168.0.0/16
    if ((v & 0xFFC00000U) == 0x64400000U) return YES;   // 100.64.0.0/10
    return NO;
}

static NSArray<NSString *> *FCNetLocalIPs(void) {
    NSMutableArray<NSString *> *en0 = [NSMutableArray array];
    NSMutableArray<NSString *> *en  = [NSMutableArray array];
    NSMutableArray<NSString *> *bridge = [NSMutableArray array];
    struct ifaddrs *addrs = NULL;
    if (getifaddrs(&addrs) != 0) return @[];
    for (struct ifaddrs *a = addrs; a; a = a->ifa_next) {
        if (!a->ifa_addr || a->ifa_addr->sa_family != AF_INET) continue;
        if (!(a->ifa_flags & IFF_UP) || !(a->ifa_flags & IFF_RUNNING)) continue;
        if (FCNetIsVirtualInterface(a->ifa_name)) continue;
        BOOL isEn = (strncmp(a->ifa_name, "en", 2) == 0);
        BOOL isBridge = (strncmp(a->ifa_name, "bridge", 6) == 0);
        if (!isEn && !isBridge) continue;
        struct sockaddr_in *sin = (struct sockaddr_in *)a->ifa_addr;
        if (!FCNetIPv4IsLAN(sin->sin_addr)) continue;
        char buf[INET_ADDRSTRLEN] = {0};
        if (!inet_ntop(AF_INET, &sin->sin_addr, buf, sizeof(buf))) continue;
        NSString *cand = [NSString stringWithUTF8String:buf];
        if (!cand.length || [cand hasPrefix:@"169.254."]) continue;
        NSMutableArray<NSString *> *dst = (strcmp(a->ifa_name, "en0") == 0) ? en0
                                        : (isEn ? en : bridge);
        if (![dst containsObject:cand]) [dst addObject:cand];
    }
    freeifaddrs(addrs);
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    [out addObjectsFromArray:en0];
    [out addObjectsFromArray:en];
    [out addObjectsFromArray:bridge];
    return out;
}

NSArray<NSString *> *FCNetShareURLs(void) {
    NSArray<NSString *> *ips = FCNetLocalIPs();
    if (!ips.count) return @[];
    uint16_t port = (uint16_t)FCNetSharePort();
    NSString *token = FCNetShareToken();
    NSMutableArray<NSString *> *out = [NSMutableArray arrayWithCapacity:ips.count];
    for (NSString *ip in ips) {
        [out addObject:[NSString stringWithFormat:@"http://%@:%u/?token=%@",
                        ip, (unsigned)port, token]];
    }
    return out;
}

NSString *FCNetShareURLString(void) {
    NSString *first = FCNetShareURLs().firstObject;
    if (first.length) return first;
    return [NSString stringWithFormat:@"http://127.0.0.1:%u/?token=%@",
            (unsigned)FCNetSharePort(), FCNetShareToken()];
}

NSString *FCNetShareStatusText(void) {
    if (!FCNetShareEnabled()) {
        return @"开启后手机在局域网监听 18765 端口（被占用时自动顺延），电脑浏览器可直接查看和下载抓包记录。\n"
                "仅同一局域网可访问，带随机 token，默认脱敏。";
    }
    if (!FCNetShareRunning()) {
        NSString *err = FCNetShareLastError();
        return [NSString stringWithFormat:@"共享开关已开，但监听服务没有启动：%@\n请点「重试启动」。",
                err.length ? err : @"未知原因"];
    }
    NSArray<NSString *> *urls = FCNetShareURLs();
    if (!urls.count) {
        return [NSString stringWithFormat:
                @"服务已在端口 %u 监听，但没有检测到 Wi-Fi / 热点局域网地址。\n"
                 "请确认手机连接的是 Wi-Fi（不是只有 VPN/蜂窝），并保持本 App 在前台。\n"
                 "如果手机开了 VPN，请先关闭 VPN 再试。",
                (unsigned)FCNetSharePort()];
    }
    NSString *bundle = [[NSBundle mainBundle] bundleIdentifier] ?: @"";
    NSMutableString *s = [NSMutableString stringWithFormat:
        @"同一 Wi-Fi / 热点下，电脑浏览器打开：\n%@\n\n", [urls componentsJoinedByString:@"\n"]];
    [s appendFormat:@"当前服务：%@（端口 %u）\n", bundle, (unsigned)FCNetSharePort()];
    [s appendString:@"连通性测试：浏览器打开 http://手机IP:端口/ping（无需 token）\n"
                   @"注意：手机保持本 App 前台且屏幕常亮；电脑不要开 VPN；路由器若开启 AP 隔离需关闭。\n"
                   @"多个 App 同时共享时端口会自动顺延，以本页地址为准。"];
    return s;
}

static NSString *FCNetJSONBodyString(NSData *d, BOOL mask) {
    if (!d.length) return nil;
    NSString *s = [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
    if (!s) return [@"base64:" stringByAppendingString:[d base64EncodedStringWithOptions:0]];
    return mask ? FCNetMaskSensitiveText(s) : s;
}

NSData *FCNetRecordsJSONData(BOOL mask) {
    NSArray<FCNetRecord *> *recs = FCNetRecords();
    NSMutableArray *arr = [NSMutableArray arrayWithCapacity:recs.count];
    NSISO8601DateFormatter *fmt = [[NSISO8601DateFormatter alloc] init];
    for (FCNetRecord *r in recs) {
        NSMutableDictionary *d = [NSMutableDictionary dictionary];
        d[@"id"] = @(r.rid);
        d[@"time"] = r.date ? [fmt stringFromDate:r.date] : @"";
        d[@"method"] = r.method ?: @"";
        d[@"url"] = mask ? FCNetMaskSensitiveText(r.url ?: @"") : (r.url ?: @"");
        d[@"host"] = r.host ?: @"";
        d[@"path"] = r.path ?: @"";
        d[@"status"] = @(r.status);
        d[@"costMs"] = @((long long)(r.cost * 1000.0));
        d[@"source"] = r.source ?: @"";
        d[@"note"] = r.note ?: @"";
        d[@"failed"] = @(r.failed);
        d[@"suspect"] = @(r.suspectScore);
        if (r.errText.length) d[@"error"] = mask ? FCNetMaskSensitiveText(r.errText) : r.errText;
        NSDictionary *rh = r.reqHeaders ?: @{};
        NSDictionary *sh = r.respHeaders ?: @{};
        d[@"reqHeaders"] = mask ? FCNetMaskHeaders(rh) : rh;
        d[@"respHeaders"] = mask ? FCNetMaskHeaders(sh) : sh;
        NSString *rb = FCNetJSONBodyString(r.reqBody, mask);
        if (rb) d[@"reqBody"] = rb;
        NSString *sb = FCNetJSONBodyString(r.respBody, mask);
        if (sb) d[@"respBody"] = sb;
        [arr addObject:d];
    }
    return [NSJSONSerialization dataWithJSONObject:arr options:0 error:nil] ?: [NSData data];
}

NSString *FCNetRecordsJSONL(BOOL mask) {
    NSData *jd = FCNetRecordsJSONData(mask);
    id arr = jd.length ? [NSJSONSerialization JSONObjectWithData:jd options:0 error:nil] : nil;
    if (![arr isKindOfClass:[NSArray class]]) return @"";
    NSMutableString *out = [NSMutableString string];
    for (id o in (NSArray *)arr) {
        NSData *d = [NSJSONSerialization dataWithJSONObject:o options:0 error:nil];
        if (!d) continue;
        NSString *s = [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
        if (s.length) [out appendFormat:@"%@\n", s];
    }
    return out;
}

static NSString *FCNetShareHTML(void) {
    return @"<!doctype html><html><head><meta charset=utf-8><meta name=viewport content=\"width=device-width,initial-scale=1\">"
           "<title>FCAdBlock 抓包</title><style>body{font:13px -apple-system,sans-serif;margin:0;background:#f5f6f8;color:#222}"
           "header{position:sticky;top:0;background:#111;color:#fff;padding:10px 14px;display:flex;gap:8px;align-items:center;flex-wrap:wrap}"
           "button{background:#2a7;color:#fff;border:0;border-radius:6px;padding:6px 10px;font-size:12px}input{flex:1;min-width:120px;padding:6px 8px;border-radius:6px;border:0;font-size:12px}"
           "table{width:100%;border-collapse:collapse;background:#fff}td,th{padding:6px 8px;border-bottom:1px solid #eee;text-align:left;vertical-align:top;font-size:12px}"
           "th{background:#fafafa;position:sticky;top:44px}tr.r{cursor:pointer}tr.r:hover{background:#f0f7ff}.hot{color:#c22;font-weight:600}.m{color:#666}"
           "pre{white-space:pre-wrap;word-break:break-all;margin:0;font:11px/1.5 ui-monospace,monospace;background:#fafafa;padding:8px;border-radius:6px}"
           "#d{padding:10px 14px}#d pre{margin:6px 0 12px}</style></head><body>"
           "<header><b>FCAdBlock v76 抓包</b><span id=app style=\"color:#9cf;font-size:11px\"></span>"
           "<input id=q placeholder=\"过滤 域名/路径/方法\"><button onclick=\"load()\">刷新</button>"
           "<button onclick=\"location.href='/export?token='+T\">下载JSONL</button><span id=s></span></header>"
           "<div id=d></div><table id=t><thead><tr><th>#</th><th>方法</th><th>地址</th><th>状态</th><th>大小</th><th>备注</th></tr></thead><tbody id=b></tbody></table>"
           "<script>var T=new URLSearchParams(location.search).get('token')||'';var R=[];"
           "function esc(s){return (s||'').replace(/[&<>]/g,function(c){return {'&':'&amp;','<':'&lt;','>':'&gt;'}[c]})}"
           "function size(n){return n>1048576?(n/1048576).toFixed(1)+'M':n>1024?(n/1024).toFixed(0)+'K':n+'B'}"
           "function load(){fetch('/records?token='+encodeURIComponent(T)).then(r=>r.json()).then(a=>{R=a;render()}).catch(e=>{document.getElementById('s').textContent='加载失败 '+e})}"
           "function render(){var q=document.getElementById('q').value.toLowerCase();var b=document.getElementById('b');b.innerHTML='';var n=0;"
           "R.slice().reverse().forEach(function(r){var hay=((r.method||'')+' '+(r.host||'')+' '+(r.path||'')+' '+(r.note||'')).toLowerCase();if(q&&hay.indexOf(q)<0)return;n++;"
           "var tr=document.createElement('tr');tr.className='r';tr.innerHTML='<td class=m>'+r.id+'</td><td>'+esc(r.method)+'</td><td class=\"'+(r.suspect>=3?'hot':'')+'\">'+esc(r.host+r.path)+'</td><td>'+r.status+'</td><td>'+size((r.respBody||'').length)+'</td><td class=m>'+esc(r.note||'')+'</td>';"
           "tr.onclick=function(){show(r)};b.appendChild(tr)});document.getElementById('s').textContent=n+'/'+R.length}"
           "function show(r){var d=document.getElementById('d');d.innerHTML='<b>'+esc(r.method+' '+r.url)+'</b><div class=m>'+esc(r.time)+' · '+r.status+' · '+r.costMs+'ms · '+esc(r.note||'')+'</div>'+sec('请求头',r.reqHeaders)+sec('请求体',r.reqBody)+sec('响应头',r.respHeaders)+sec('响应体',r.respBody);window.scrollTo(0,0)}"
           "function sec(t,v){if(!v)return '';if(typeof v==='object')v=JSON.stringify(v,null,2);return '<h4>'+t+'</h4><pre>'+esc(v)+'</pre>'}"
           "document.getElementById('q').oninput=render;load();setInterval(load,3000);"
           "fetch('/info?token='+encodeURIComponent(T)).then(r=>r.json()).then(i=>{"
           "document.getElementById('app').textContent=(i.appName||i.bundle||'')+' :'+i.port"
           "}).catch(function(){});</script></body></html>";
}

static void FCNetShareSend(int fd, int code, const char *status, const char *ctype,
                           NSData *body, const char *extra) {
    NSMutableString *h = [NSMutableString stringWithFormat:
        @"HTTP/1.1 %d %s\r\nContent-Type: %s\r\nContent-Length: %lu\r\n"
         "Cache-Control: no-store\r\nConnection: close\r\nAccess-Control-Allow-Origin: *\r\n",
        code, status, ctype, (unsigned long)body.length];
    if (extra) [h appendFormat:@"%s\r\n", extra];
    [h appendString:@"\r\n"];
    NSMutableData *buf = [NSMutableData dataWithData:[h dataUsingEncoding:NSUTF8StringEncoding]];
    if (body.length) [buf appendData:body];
    const char *p = buf.bytes;
    size_t left = buf.length;
    while (left > 0) {
        ssize_t n = send(fd, p, left, 0);
        if (n <= 0) break;
        p += n;
        left -= (size_t)n;
    }
}

static void FCNetShareReplyJSON(int fd, int code, const char *status, NSData *body) {
    FCNetShareSend(fd, code, status, "application/json; charset=utf-8", body, NULL);
}

static void FCNetShareHandle(int fd) {
#ifdef SO_NOSIGPIPE
    int one = 1;
    setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof(one));
#endif
    struct timeval tv = { 3, 0 };
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
    char buf[8192];
    ssize_t n = recv(fd, buf, sizeof(buf) - 1, 0);
    if (n <= 0) return;
    buf[n] = '\0';
    NSString *req = [[NSString alloc] initWithBytes:buf length:(NSUInteger)n encoding:NSUTF8StringEncoding];
    if (!req.length) return;
    NSArray<NSString *> *lines = [req componentsSeparatedByString:@"\r\n"];
    NSArray<NSString *> *parts = [(lines.firstObject ?: @"") componentsSeparatedByString:@" "];
    if (parts.count < 2) return;
    if (![parts[0] isEqualToString:@"GET"]) {
        NSData *b = [@"{\"error\":\"read-only: GET only\"}" dataUsingEncoding:NSUTF8StringEncoding];
        FCNetShareReplyJSON(fd, 405, "Method Not Allowed", b);
        return;
    }
    NSString *target = parts[1];
    NSString *path = target, *query = @"";
    NSRange qr = [target rangeOfString:@"?"];
    if (qr.location != NSNotFound) {
        path = [target substringToIndex:qr.location];
        query = [target substringFromIndex:qr.location + 1];
    }
    // v61：无需 token 的连通性探测，用来区分“网络不通”和“token/页面问题”。
    if ([path isEqualToString:@"/ping"]) {
        NSDictionary *info = @{
            @"ok": @YES, @"app": @"FCAdBlock", @"version": @"v76",
            @"port": @(FCNetSharePort()),
            @"bundle": [[NSBundle mainBundle] bundleIdentifier] ?: @"",
        };
        NSData *b = [NSJSONSerialization dataWithJSONObject:info options:0 error:nil] ?: [NSData data];
        FCNetShareReplyJSON(fd, 200, "OK", b);
        return;
    }
    if ([path isEqualToString:@"/favicon.ico"]) {
        FCNetShareSend(fd, 204, "No Content", "image/x-icon", [NSData data], NULL);
        return;
    }
    NSString *token = nil;
    BOOL raw = NO;
    for (NSString *kv in [query componentsSeparatedByString:@"&"]) {
        NSRange eq = [kv rangeOfString:@"="];
        if (eq.location == NSNotFound) continue;
        NSString *k = [kv substringToIndex:eq.location];
        NSString *v = [kv substringFromIndex:eq.location + 1];
        if ([k isEqualToString:@"token"]) token = v;
        if ([k isEqualToString:@"raw"] && [v isEqualToString:@"1"]) raw = YES;
    }
    if (!token) {
        for (NSString *ln in lines) {
            if ([ln.lowercaseString hasPrefix:@"x-fc-token:"]) {
                token = [[ln substringFromIndex:11] stringByTrimmingCharactersInSet:
                         [NSCharacterSet whitespaceCharacterSet]];
                break;
            }
        }
    }
    if (![token isEqualToString:FCNetShareToken()]) {
        NSData *b = [@"{\"error\":\"token required\"}" dataUsingEncoding:NSUTF8StringEncoding];
        FCNetShareReplyJSON(fd, 401, "Unauthorized", b);
        return;
    }
    BOOL mask = !raw;
    if ([path isEqualToString:@"/"] || [path isEqualToString:@"/index.html"]) {
        NSData *b = [FCNetShareHTML() dataUsingEncoding:NSUTF8StringEncoding];
        FCNetShareSend(fd, 200, "OK", "text/html; charset=utf-8", b, NULL);
    } else if ([path isEqualToString:@"/records"]) {
        FCNetShareReplyJSON(fd, 200, "OK", FCNetRecordsJSONData(mask));
    } else if ([path isEqualToString:@"/export"]) {
        NSData *b = [FCNetRecordsJSONL(mask) dataUsingEncoding:NSUTF8StringEncoding];
        FCNetShareSend(fd, 200, "OK", "application/x-ndjson; charset=utf-8", b,
                       "Content-Disposition: attachment; filename=\"fcnet.jsonl\"");
    } else if ([path isEqualToString:@"/info"]) {
        NSString *appName = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleDisplayName"];
        if (!appName.length) appName = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleName"];
        NSDictionary *info = @{
            @"app": @"FCAdBlock", @"version": @"v76",
            @"bundle": [[NSBundle mainBundle] bundleIdentifier] ?: @"",
            @"appName": appName ?: @"",
            @"records": @(FCNetRecordCount()),
            @"port": @(FCNetSharePort()),
            @"running": @(FCNetShareRunning()),
            @"urls": FCNetShareURLs(),
            @"collecting": @(FCNetEnabled()),
            @"listenOnly": @(FCNetListenOnly()),
        };
        NSData *b = [NSJSONSerialization dataWithJSONObject:info options:0 error:nil] ?: [NSData data];
        FCNetShareReplyJSON(fd, 200, "OK", b);
    } else {
        NSData *b = [@"{\"error\":\"not found\"}" dataUsingEncoding:NSUTF8StringEncoding];
        FCNetShareReplyJSON(fd, 404, "Not Found", b);
    }
}

static void FCNetShareLoop(void) {
    while (YES) {
        int fd = -1;
        @synchronized (FCShareLock()) {
            if (!gShareRunning || gShareFD < 0) break;
            fd = gShareFD;
        }
        // v61：用 select 等 1 秒，避免关闭共享时 accept 永久阻塞。
        fd_set rfds;
        FD_ZERO(&rfds);
        FD_SET(fd, &rfds);
        struct timeval wait = { 1, 0 };
        int sel = select(fd + 1, &rfds, NULL, NULL, &wait);
        if (sel < 0) {
            if (errno == EINTR) continue;
            @synchronized (FCShareLock()) { if (!gShareRunning) break; }
            usleep(100 * 1000);
            continue;
        }
        if (sel == 0) continue;
        struct sockaddr_in cli;
        socklen_t clen = sizeof(cli);
        int c = accept(fd, (struct sockaddr *)&cli, &clen);
        if (c < 0) {
            if (errno == EINTR) continue;
            @synchronized (FCShareLock()) { if (!gShareRunning) break; }
            usleep(100 * 1000);
            continue;
        }
        @autoreleasepool { FCNetShareHandle(c); }
        close(c);
    }
}

#if TARGET_OS_IPHONE
static UIBackgroundTaskIdentifier gShareBgTask;
static BOOL gShareBgTaskActive = NO;
static BOOL gShareIdleChanged = NO;
static BOOL gSharePrevIdleDisabled = NO;

// v61：共享期间保持屏幕常亮，并申请一段后台任务时间。
// 注意：iOS 切到后台后仍会很快挂起进程，最稳的用法是让本 App 留在前台。
static void FCNetShareApplyKeepAwake(BOOL on) {
    void (^work)(void) = ^{
        UIApplication *app = [UIApplication sharedApplication];
        if (!app) return;
        if (on) {
            if (!gShareIdleChanged) {
                gSharePrevIdleDisabled = app.idleTimerDisabled;
                gShareIdleChanged = YES;
            }
            app.idleTimerDisabled = YES;
            if (!gShareBgTaskActive) {
                gShareBgTask = [app beginBackgroundTaskWithName:@"FCNetShare"
                                              expirationHandler:^{
                    UIApplication *a = [UIApplication sharedApplication];
                    if (gShareBgTaskActive) {
                        [a endBackgroundTask:gShareBgTask];
                        gShareBgTaskActive = NO;
                    }
                }];
                gShareBgTaskActive = (gShareBgTask != UIBackgroundTaskInvalid);
            }
        } else {
            if (gShareBgTaskActive) {
                [app endBackgroundTask:gShareBgTask];
                gShareBgTaskActive = NO;
            }
            if (gShareIdleChanged) {
                app.idleTimerDisabled = gSharePrevIdleDisabled;
                gShareIdleChanged = NO;
            }
        }
    };
    // 始终异步到主线程：构造函数期可能还没有 UIApplication，不能在这里提前碰 UIKit。
    dispatch_async(dispatch_get_main_queue(), work);
}
#else
static void FCNetShareApplyKeepAwake(BOOL on) { (void)on; }
#endif

static BOOL FCNetShareStart(void) {
    @synchronized (FCShareLock()) {
        if (gShareRunning) return YES;
        // v77：只绑定真实 Wi-Fi/热点局域网地址，不监听 VPN/蜂窝等全部网卡（INADDR_ANY）
        NSArray<NSString *> *lanIPs = FCNetLocalIPs();
        if (!lanIPs.count) {
            gShareLastError = @"无可用 Wi-Fi/热点地址，共享未启动";
            return NO;
        }
        NSString *bindIP = lanIPs.firstObject;
        int lastErrno = EADDRINUSE;
        for (uint16_t i = 0; i < kFCNetSharePortCount; i++) {
            uint16_t port = (uint16_t)(kFCNetSharePort + i);
            int fd = socket(AF_INET, SOCK_STREAM, 0);
            if (fd < 0) { lastErrno = errno; break; }
            int one = 1;
            setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &one, sizeof(one));
#ifdef SO_NOSIGPIPE
            setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof(one));
#endif
            struct sockaddr_in addr;
            memset(&addr, 0, sizeof(addr));
            addr.sin_family = AF_INET;
            addr.sin_port = htons(port);
            if (inet_pton(AF_INET, bindIP.UTF8String, &addr.sin_addr) != 1) {
                lastErrno = EINVAL;
                close(fd);
                break;
            }
            if (bind(fd, (struct sockaddr *)&addr, sizeof(addr)) != 0 || listen(fd, 16) != 0) {
                lastErrno = errno;
                close(fd);
                if (lastErrno == EADDRINUSE) continue;
                break;
            }
            gShareFD = fd;
            gSharePort = port;
            gShareRunning = YES;
            gShareLastError = nil;
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{ FCNetShareLoop(); });
            FCNetShareApplyKeepAwake(YES);
            // 构造函数期可能早于 UIApplication 就绪，2 秒后再补一次（幂等）。
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                if (FCNetShareRunning()) FCNetShareApplyKeepAwake(YES);
            });
            return YES;
        }
        NSString *reason = [NSString stringWithUTF8String:strerror(lastErrno)];
        gShareLastError = [NSString stringWithFormat:@"端口 %u-%u 均无法监听（errno=%d：%@）",
                           (unsigned)kFCNetSharePort,
                           (unsigned)(kFCNetSharePort + kFCNetSharePortCount - 1),
                           lastErrno, reason ?: @"未知错误"];
        return NO;
    }
}

static void FCNetShareStop(void) {
    int fd = -1;
    @synchronized (FCShareLock()) {
        gShareRunning = NO;
        fd = gShareFD;
        gShareFD = -1;
        gSharePort = kFCNetSharePort;
        gShareLastError = nil;
    }
    if (fd >= 0) {
        shutdown(fd, SHUT_RDWR);
        close(fd);
    }
    FCNetShareApplyKeepAwake(NO);
}

void FCNetShareBootstrap(void) {
    if (!FCNetShareEnabled()) return;
    BOOL ok = FCNetShareStart();
    NSLog(@"[FCAdBlock] 局域网导出：%@ %@", ok ? @"已开启" : @"启动失败(端口占用?)",
          FCNetShareURLString());
}

void FCNetSetShareEnabled(BOOL on) {
    [[NSUserDefaults standardUserDefaults] setBool:on forKey:kFCNetShareKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
    if (on) {
        if (FCNetShareStart())
            NSLog(@"[FCAdBlock] 局域网导出已开启：%@", FCNetShareURLString());
        else
            NSLog(@"[FCAdBlock] 局域网导出启动失败：%@", FCNetShareLastError());
    } else {
        FCNetShareStop();
        NSLog(@"[FCAdBlock] 局域网导出已关闭");
    }
}

#pragma mark - 对外：启动

void FCNetRegisterEarly(void) {
    BOOL on = [[NSUserDefaults standardUserDefaults] boolForKey:kFCNetEnabledKey];
    BOOL listen = [[NSUserDefaults standardUserDefaults] boolForKey:kFCNetListenKey];
    @synchronized (FCNetLock()) {
        gNetOn = on;
        gNetListenOnly = listen;
    }
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        Class proto = NSClassFromString(@"FCNetProtocol");
        if (proto) [NSURLProtocol registerClass:proto];
    });
}

void FCNetBootstrap(void) {
    // v77：复用早期注册入口，消除无调用点的死接口；幂等，不重复注册协议
    FCNetRegisterEarly();
    BOOL on = [[NSUserDefaults standardUserDefaults] boolForKey:kFCNetEnabledKey];
    BOOL listen = [[NSUserDefaults standardUserDefaults] boolForKey:kFCNetListenKey];
    @synchronized (FCNetLock()) {
        gNetOn = on;
        gNetListenOnly = listen;
    }

    // v53：注册与装 hook 都**无条件**做。
    // v77：调用点也已改为无条件，保证只加网络规则不开采集时规则同样生效。
    Class proto = NSClassFromString(@"FCNetProtocol");
    NSLog(@"[FCAdBlock] 网络模块 Bootstrap：采集=%@ 模式=%@ 协议注册=%@",
          on ? @"开" : @"关",
          listen ? @"安全(不接管)" : @"接管(采集全量)",
          proto ? @"成功" : @"失败(类不存在)");
#ifdef FC_DEEP_HOOKS
    FCNetInstallHooks();
#endif
    FCNetShareBootstrap();   // v59：恢复局域网导出开关
}

NSString *FCNetSuggestedRuleForRecord(FCNetRecord *rec) {
    if (!rec.host.length) return nil;
    // 给「按域名整站」用的粗规则：路径里带 id 数字的容易变，退化成域名
    if (rec.path.length > 1 && rec.path.length < 120) {
        NSMutableString *p = [NSMutableString stringWithString:rec.path];
        // 把 6 位以上数字替换成 \d+，提高复用性
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"\\d{6,}"
                                                                          options:0 error:nil];
        [re replaceMatchesInString:p options:0 range:NSMakeRange(0, p.length)
                        withTemplate:@"\\\\d+"];
        return [NSString stringWithFormat:@"https?://%@%@", rec.host, p];
    }
    return [NSString stringWithFormat:@"https?://%@", rec.host];
}
