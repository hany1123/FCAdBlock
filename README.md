# FCAdBlock

通用去广告插件（v60），支持丰巢 HiveConsumer、淘宝/天猫以及其它 App 的通用点选隐藏。

## 能力

- **A 档（Pure）**：零 hook 纯视图扫描，不调用 `method_setImplementation`。
- **B 档（Deep）**：额外源头拦截宿主广告类与动态化模板，支持表格/集合行高归零。
- **通用点选**：点选广告元素后生成 `tpl:` / `path:` / `cls:` / `pos:` 等规则；不再一次保存多个宽泛 `cls:`。
- **H5 规则**：网页内规则可逆隐藏，删除/清空规则后节点自动恢复；内置词表按 App 隔离；MutationObserver 已节流。
- **进程内网络模块**：NSURLProtocol 采集/改写/阻断，支持多规则叠加、mock、请求/响应头与体改写、JSON 路径改写、全站分析；安全模式完全不接管。
- **淘宝内置拦截（v58）**：淘宝/天猫进程自动阻断开屏接口（`tao_splash`、云视频查询、首页开屏接口），Deep 档额外接管 5 个淘宝广告位方法；受「内置规则」开关控制。
- **局域网抓包导出（v59）**：手机进程内起只读 HTTP 服务（默认端口 18765，随机 token），同一 Wi-Fi 下电脑浏览器可直接查看抓包、下载 JSONL；默认脱敏，`&raw=1` 看原始头/体。
- **开屏/促销弹窗自动关闭（v60）**：右上角命中关闭/跳过/× 且浮层含开屏或促销文案时自动关闭；丰巢内置词表补充「立减金 / 最高可领」，内置文案命中时隐藏整块小卡片。
- **隐私**：网络详情与复制内容默认对 Authorization/Cookie/token/session/password 等敏感字段脱敏。

## 构建

```sh
make package
```

Pure 档为默认构建；Deep 档使用 `make FC_VARIANT=deep package`。

## 已知限制

- 进程内网络模块无法还原单个请求上的自定义 TLS、代理、`URLProtocolClasses` 配置。
- `HTTPBodyStream` 请求只采集请求头与 URL，不消费流、不改写流式 body（避免损坏上传）。
- 行高归零依赖 Deep 档与「系统hook」开关，关闭后不再改行高。

两档均不链接 CydiaSubstrate，install name 为 @rpath。仅供个人自用与逆向研究。
