//
//  FCNet.h —— 进程内网络取证 / 重写 / 拦截（v76）
//
//  为什么能在进程内看到明文：dylib 注入在目标 App 的进程里，TLS 早就在这个进程内解完了，
// 我们看到的是「解密之后、加密之前」的数据。所以不需要装证书、不需要代理，
// 天然不受 SSL Pinning 影响（Pinning 校验的是远端链，跟本地明文无关）。
//
//  三层采集：
//    ① NSURLProtocol 接管（FCNetProtocol）：能改请求、能造 mock 响应、能阻断。
//       这是唯一能「改写」的一层，也是本模块的主力。
//    ② Deep 档额外 hook NSURLSession 的 task 创建与 delegate/completion：
//       只读采集，用于补上「走 delegate 而不是 completionHandler」的请求。
//    ③ NSURLConnection 老接口：只读，现在几乎见不到，留个兜底位置。
//
//  Pure 档说明：①是注册 NSURLProtocol（合法 API，不是 hook，nm -u 里不会出现
//  method_setImplementation），所以 Pure 档也有完整的采集/重写/拦截能力；
//  只有②要 hook 系统类，严格放在 #ifdef FC_DEEP_HOOKS 内。
//
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// 一条网络记录。body 可能是二进制，为了 UI 与内存都安全，这里只存「裁剪后的副本」。
@interface FCNetRecord : NSObject
@property (nonatomic, assign) NSUInteger rid;
@property (nonatomic, strong) NSDate *date;
@property (nonatomic, copy)   NSString *method;
@property (nonatomic, copy)   NSString *url;
@property (nonatomic, copy)   NSString *host;
@property (nonatomic, copy)   NSString *path;
@property (nonatomic, strong, nullable) NSDictionary<NSString *, NSString *> *reqHeaders;
@property (nonatomic, strong, nullable) NSData *reqBody;
@property (nonatomic, assign) NSInteger status;
@property (nonatomic, strong, nullable) NSDictionary<NSString *, NSString *> *respHeaders;
@property (nonatomic, strong, nullable) NSData *respBody;
@property (nonatomic, assign) NSTimeInterval cost;      // 秒
@property (nonatomic, copy)   NSString *source;         // 协议/会话/连接
@property (nonatomic, copy, nullable) NSString *note;   // 被哪条规则改过 / 被拦
// v56：可疑度（0 = 正常）。采集时按 URL 关键词粗算；做过「全站分析」后会被
// 结构分（响应体里的广告字段）覆盖，列表据此标红。
@property (nonatomic, assign) NSInteger suspectScore;
@property (nonatomic, assign) BOOL failed;
@property (nonatomic, copy, nullable) NSString *errText;
@end

// 采集开关（会同时决定 NSURLProtocol 是否接管）
void FCNetSetEnabled(BOOL on);
BOOL FCNetEnabled(void);

// v53：采集模式
//   NO （默认）= 接管模式：接管所有 http(s) API 请求，能拿到请求体/响应头/响应体，也能改写。
//                代价是请求由我们重发（HTTP/2→1.1、自动跟随重定向、自动解 gzip）。
//                静态资源（图片/脚本/字体/音视频）不接管，避免拖慢首屏。
//   YES        = 安全模式：完全不接管，一条都不记录，App 网络行为零影响。
//                这是「接管导致某个 App 出错」时的应急逃生口。
// 上一版「面板没有记录」的根因是采集被绑在「命中规则才接管」上，这个开关是配套逃生口。
BOOL FCNetListenOnly(void);
void FCNetSetListenOnly(BOOL on);

// 统计（面板顶部显示，用来区分「没开」「开了没抓到」「抓到了」）
NSUInteger FCNetHandledCount(void);      // 累计接管并采集的请求数
NSUInteger FCNetStaticSkipCount(void);   // 累计因静态资源而跳过的请求数

// 采集记录（最近 N 条，环形）
NSArray<FCNetRecord *> *FCNetRecords(void);
NSUInteger FCNetRecordCount(void);
void FCNetClearRecords(void);

// 面板
void FCNetShowPanel(void);
void FCNetHidePanel(void);
BOOL FCNetPanelVisible(void);
void FCNetRefreshPanelIfVisible(void);

// 重写 / 拦截规则：数组元素是 NSDictionary，结构见 FCNetRuleExplain()
NSArray<NSDictionary *> *FCNetRules(void);
void FCNetSetRules(NSArray<NSDictionary *> *_Nullable rules);
void FCNetAddRule(NSDictionary *rule);
void FCNetRemoveRuleAtIndex(NSUInteger idx);
NSString *FCNetRuleExplain(NSDictionary *rule);   // 一行中文描述，给 UI 用

// 给主模块用的：把抓到的请求做成「元素隐藏规则」的辅助（域名+路径）
NSString * _Nullable FCNetSuggestedRuleForRecord(FCNetRecord *rec);

// ===== v54：一键分析 =====
// 分析一条记录，产出：可读报告 + 广告特征分 + 一组「点了就能用」的候选规则。
// 规则字典的结构与 FCNetRules() 的元素一致，可直接 FCNetAddRule()。
@interface FCNetAnalysis : NSObject
@property (nonatomic, copy)   NSString *report;        // 完整可读报告（含结构树/评分/建议）
@property (nonatomic, assign) NSInteger adScore;       // 广告特征分，0 = 没看出广告特征
@property (nonatomic, copy)   NSString *verdict;       // 一句话判定
@property (nonatomic, strong) NSArray<NSString *> *highlights;   // 关键发现（一行一条）
@property (nonatomic, strong) NSArray<NSDictionary *> *suggestedRules;  // 可直接添加的规则
@end

FCNetAnalysis *FCNetAnalyzeRecord(FCNetRecord *rec);

// ===== v54：自动正则 =====
// 把一条 URL 泛化成「能复用于同类请求」的正则：
//   · scheme → https?
//   · 子域泛化（api.example.com → ([a-z0-9-]+\.)*example\.com）
//   · 路径里的纯数字 → \d+，长 token/UUID → [\w-]+
//   · query 直接丢弃（变化最频繁，保留会让命中率归零）
NSString *FCNetAutoPatternForURL(NSString * _Nullable url);

// 回测：这条正则能命中当前已抓记录里的几条（返回命中的 URL，最多 20 条）
NSArray<NSString *> *FCNetPatternHits(NSString * _Nullable pattern);
NSUInteger FCNetPatternHitCount(NSString * _Nullable pattern);
BOOL FCNetPatternIsValid(NSString * _Nullable pattern);

// ===== v55：全站一键分析 =====
// v54 的 FCNetAnalyzeRecord 分析「选中的一条」，要求用户先会挑记录、会看 JSON。
// 这个接口把**整个抓包结果**一次性分析完：按「接口族」归组、打分、排序、给可执行建议，
// 让完全不懂技术的人也能只点一个按钮就走完「分析 → 处理 → 验证」。
//
// 一条硬约束：全局建议里**绝不含「阻断」**。阻断一个接口会让页面缺块甚至白屏，
// 只有用户明确知道自己在断什么时才允许（详情页手动加）。一键处理只做「关开关」——
// 把广告布尔位改成 false、把广告数组清空，最坏结果是某块内容空着，不会崩。
@interface FCNetGroupStat : NSObject
@property (nonatomic, copy)   NSString *pattern;   // 这一族接口的正则（自动生成）
@property (nonatomic, copy)   NSString *sample;    // 代表 URL
@property (nonatomic, copy)   NSString *why;       // 为什么可疑（人话，逐条逗号分隔）
@property (nonatomic, assign) NSUInteger hits;     // 抓到几次
@property (nonatomic, assign) NSInteger score;     // 广告特征分
@property (nonatomic, strong) NSArray<NSDictionary *> *rules;   // 这一族可执行的建议（不含阻断）
@end

@interface FCNetGlobalAnalysis : NSObject
@property (nonatomic, copy)   NSString *report;      // 完整可读报告（结论 / 最可疑 / 三步走 / 排行）
@property (nonatomic, copy)   NSString *verdict;     // 一句话结论
@property (nonatomic, strong) NSArray<FCNetGroupStat *> *groups;   // 按分数降序
@property (nonatomic, strong) NSArray<NSDictionary *> *rules;      // 汇总建议（去重、已限量、不含阻断）
@property (nonatomic, assign) NSUInteger recordCount;
@property (nonatomic, assign) NSUInteger groupCount;
@property (nonatomic, assign) NSUInteger suspectCount;   // 有广告嫌疑的接口族数
@end

FCNetGlobalAnalysis *FCNetAnalyzeAllRecords(void);

// v56：只按 URL 关键词算一个粗分（不解析响应体，采集线程上可以调）。
// >=3 表示「这条 URL 本身就像广告接口」，列表据此标红。
NSInteger FCNetUrlSuspectScore(NSString * _Nullable url);

// 启动时调一次：恢复开关状态、装好 NSURLProtocol
void FCNetBootstrap(void);

// v58：构造函数期同步注册 NSURLProtocol（赶在 App 首屏/开屏请求之前）。
// 必须在 main queue 之前调用；不碰 UIKit，只读开关并注册协议。
void FCNetRegisterEarly(void);

// ===== v59：局域网抓包导出（电脑浏览器直接看，不依赖电脑做代理）=====
// 在手机进程内起一个只读 HTTP 服务（BSD socket，不经过 NSURLProtocol，不会自我递归）。
// 同一 Wi-Fi / 热点下，电脑浏览器打开 FCNetShareURLString() 即可查看、下载 JSONL。
// 只读、带随机 token、默认脱敏；?raw=1 返回原始头/体（分析 mtop 签名时用）。
//
// v61：修复“显示地址但电脑打不开”：
//   · 端口 18765 被其它已注入 App 占用时自动顺延到 18766..18780，并以实际端口生成地址；
//   · 只把 Wi-Fi(en*) / 热点(bridge*) 的私网 IPv4 作为地址，不再把 VPN(utun*) / 蜂窝(pdp_ip*) 当 LAN IP；
//   · 开启共享时保持屏幕常亮并申请后台任务，尽量延长 App 在前台/后台的可服务时间；
//   · 接受连接的 socket 设置 SO_NOSIGPIPE，浏览器中途断开不会把宿主 App 带崩；
//   · 新增无需 token 的 /ping 与状态接口，方便确认端口是否真的在监听。
BOOL FCNetShareEnabled(void);
BOOL FCNetShareRunning(void);
void FCNetSetShareEnabled(BOOL on);
NSUInteger FCNetSharePort(void);
NSString *FCNetShareLastError(void);
NSString *FCNetShareToken(void);
NSArray<NSString *> *FCNetShareURLs(void);
NSString *FCNetShareURLString(void);
NSString *FCNetShareStatusText(void);
void FCNetShowSharePanel(void);
void FCNetShareBootstrap(void);
NSData *FCNetRecordsJSONData(BOOL mask);       // 全部记录 → JSON 数组
NSString *FCNetRecordsJSONL(BOOL mask);        // 全部记录 → JSON Lines

// v57：敏感信息脱敏（UI / 剪贴板用；规则匹配仍使用原始记录）。
// 覆盖 Authorization / Cookie / Set-Cookie / Proxy-Authorization 等头，
// 以及 URL query / JSON / 表单里的 token、session、password 等字段。
NSString *FCNetMaskSensitiveText(NSString * _Nullable text);
NSDictionary<NSString *, NSString *> *FCNetMaskHeaders(NSDictionary<NSString *, NSString *> * _Nullable headers);

NS_ASSUME_NONNULL_END
