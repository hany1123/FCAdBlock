//
//  FCAdBlockEntry.m —— 通用去广告插件 v77（任意 App 通用 + 进程内网络抓包/重写/拦截）
//
//  v77 相对 v76（源码功能缺陷审核全部修复）
//    1. FCSanitizeUserRules 不再整类删除 tpl:/path:/cls: 正式规则，只按危险类名/短词精确自愈。
//    2. H5 注入新增 W.__fcadExceptions 与 exempt()，@@ 例外与原生同语义；__fcadVer 57→77。
//    3. FCAddUserRule 返回 BOOL；H5 点选一次只写一条最优规则并按实际结果提示。
//    4. 构造函数主队列无条件 FCNetBootstrap()（内部复用 FCNetRegisterEarly），保证只加网络规则也生效。
//    5. FCPickConfirmFinish 补 FCPreviewClear；FCEnsureBadgeWindow 优先前台 Scene；
//       Deep 源头拦截验签排除 @? / # 返回类型。
//
//  v76 相对 v75（老大实测「一键恢复后搜索框出来了，但下面拦截位置仍有白框」）
//    1. FCZeroDXHeightSpec 置0前安全保存 originalHeightSpec，恢复时写回并触发布局，
//       解决一键恢复/删规则后 DX 槽位仍为 0 高度留下的空白框。
//    2. 新增 FCResetAllRowMarks：一键恢复时清空行高/集合项归零登记并 reloadData，
//       避免行高仍被 trampoline 压成 0 或留白。
//    3. FCRestoreZeroRecord 同步清 kFCBlockedRoot 并恢复 DX 高度规格。
//    4. 修复丰巢「未命中元素」：点选递归不再整枝剪掉 UILayoutContainerView/UITransitionView，
//       且高层空窗口未命中时继续向下一层业务窗口查找。
//
//  v75 相对 v74（老大实测「清空全部规则+关闭内置运营规则，开启拦截仍隐藏搜索栏」）
//    1. 搜索栏/导航栏硬保护：识别 UISearchBar/UISearchTextField/DX 搜索框及搜索栏容器，
//       直接跳过整枝隐藏与源头压0；同时补齐 DX/淘宝自绘搜索框（无系统 UITextField 也会保护）。
//    2. 新增「一键恢复页面」：清空规则、关闭内置规则、清所有压0/源头标记并还原被隐藏视图，
//       再开拦截从干净状态开始，避免旧实例残留标记继续隐藏搜索栏。
//    3. 关闭内置规则时同步清除源头/外壳/压0残留，保证开关立即生效。
//
//  v74 相对 v73（老大实测「点选时搜索条正常，退出点选后搜索条消失；
//  已点选窗口在点选模式中复现，且部分点选窗口无法隐藏」）
//    1. 恢复搜索框内容保护：FCRectContainsSearchField 从「任意相交」收紧为「候选矩形包含
//       输入控件中心」，避免误保护相邻运营位；FCRefreshSearchRects 同时收集搜索条容器外框。
//    2. 点选入口拒绝覆盖搜索框的卡片，防止把搜索条存成规则。
//    3. 放宽 FCSanitizeUserRules 对满宽 pos: 的误删，只清超过 45% 屏高的大块，
//       保留淘宝满宽运营位（如 430x142）这类可正常点选的 pos: 规则。
//    4. 大块免压只放行自动内置命中，放行用户点选过的规则；点选模式只还原自动拦截，
//       不还原用户已确认隐藏的卡片，避免已点选广告复现/退出点选后又闪一下。
//
//  v73 相对 v72（第二轮代码审查）
//    1. 大块免压：去掉进程级 sFCBigBlockRestored，改为每轮统一「还原 + 移除」所有大块记录；
//       四张表全覆盖且同步清 kFCZeroRec，杜绝置留标记与残影。
//    2. 规则面板：FCRuleRow 绑定 rawRule，替代全局 gFCPosRuleRaw 字典，避免展示串碰撞/陈旧写回。
//    3. 清理死逻辑：删除 FCIsTopProtectedRect 与 FCMaybeUpgradeRuleToTpl 的 #if 0 块，
//       FCHookSetHeightSpec 用 @try/@finally 保证 inHeightHook 复位。
//    4. 精简 H5 拾取确认文案，统一窗口过滤白名单与红框提示。
//
//  v72 相对 v71（代码审查 & 图片建议）
//    1. 移除扫描定时器 1200 次硬失效（约 5.6 分钟），改为常驻；后台通过系统节能机制自然降频。
//    2. FCCloseRulePanelAndCommit 与 FCSetUserRules 对齐：@@ 例外规则跳过危险/垃圾过滤。
//    3. FCRecordRuleStillValid 对 pos:/cls:/path:/sel:/tpl: 等指纹规则改为精确相等，
//       仅纯文本规则保留子串兼容，避免删一条 pos: 误还原另一条。
//    4. FCTopViewController 统一收敛到 FCAllWindows()/FCHostTopVC()，不依赖 keyWindow。
//    5. FCNetProbe 关闭时显式 unregisterClass 并清空 URL 缓存。
//    6. FCPickConfirmShow 确保浮标存在；清理所有压0表的关联对象标记并限制峰值数量。
//
//  v71 相对 v70（老大实测：「点选广告无法选取窗口，选取的是整个屏幕；开启大块免压界面元素会闪烁」）
//    1. 按 iOS 真实渲染层级重做点选拾取：先按 windowLevel 从高到低选窗口，再按 UIKit hitTest
//       的逆序（前→后）找触点下最上层可见 view；不再用栈遍历把更上层/更深的节点覆盖掉。
//    2. 点选目标优先取「最小完整广告窗口/卡片」：从叶节点向上逐级比较，选包含触点、
//       不跨导航/标签栏、不含输入控件、尺寸合理且包含文字/图片的最近业务容器；
//       严格拒绝整屏根容器（宽≥92%屏且高≥50%屏），杜绝「选中整个屏幕」。
//    3. 点选范围与预览红框、最终 pos: 规则三者统一；不再把满宽卡片盲扩到整屏。
//    4. 大块免压改为「一次性还原 + 闸门持续跳过」，不再每轮还原/重压同一节点造成闪烁；
//       并同步清理行高/源头/空壳记录，避免还原后仍被压住。
//
//  v70 相对 v69（老大实测：「点选了红框窗口，上面的位置拦了但还会留白块，要直接隐藏整个窗口；
//  插件界面上这些说明文字都去掉」）
//    1. Deep 档（FC_DEEP_HOOKS）点选后默认开启系统布局归零，命中整块卡片时按 DX 高度规格 +
//       UICollectionView/UITableView 行高归零从布局源头塌陷槽位，不留白块；高阶父容器仍受 50%/35% 闸门保护。
//    2. 点选目标取确认红框对应的完整窗口容器（FCCardContainerFrom 放宽到满宽卡片），
//       并继续只写 1 条 pos: 规则，规则不再暴涨。
//    3. 菜单与确认层去掉所有括号说明文字；修正「清空全部规则 / 关闭内置规则」保存时的取反 bug。
//
//  v69 相对 v68（老大 v68 实测：「只点了几个元素，规则管理里多出 21 条，淘宝首页整页空白，仍卡顿」）
//    1. 一次点选只写 1 条精准 pos: 规则（对应确认预览红框），不再同时追加文字、tpl:、cls:、path:，
//       也不再升级整行/整项或猜压空壳父容器 —— 从源头杜绝「点几下攒出十几条规则」和「点小块、拦大片」。
//    2. 禁止自动扫描把几何命中升级成 tpl: 模板规则（FCMaybeUpgradeRuleToTpl 直接返回）。
//    3. 收紧危险规则判据：拒绝 DXRootView 等通用容器 cls:、拒绝末段为 UIView/UILabel 等通用控件的
//       path:、拒绝过大 pos:，并拒绝 2~4 字纯中文自动文字规则（短词双向包含会命中整页）。
//    4. FCSanitizeUserRules 启动即执行并收紧自愈口径，自动清理用户手机上 v68 残留的 21 条坏规则；
//       规则上限从 40 降到 12，避免继续累积。
//    5. 扫描降频：合并快/慢双定时器为单个 0.28s 定时器（原 0.12s + 0.25s 约 8 次/秒重叠扫描），
//       减少主线程视图树遍历与重排压力。
//
//  v52 相对 v51（老大原话：「可以使用所有 app，根据页面上的元素点击隐藏内容，所以不能按一个 app
//  的框架写死；另外把通过网络接口抓包的功能进行加强…可以对数据进行重写、请求拦截等各种操作」）
//    【方向一·通用化】把「按淘宝/丰巢框架写死」拆成两层：
//      ① 专属规则包（FCPackForCurrentApp）：丰巢的词表/类名、淘宝的 DX 模板身份，
//         全部按 BundleID 自动挂载；其它 App 三张内置表一律返回空 → 不会拿淘宝规则误伤别人。
//      ② 通用能力（点选 + 容器识别 + 多指纹规则）对所有 App 一致生效。
//    【方向二·网络模块】新增 FCNet.h / FCNet.m / FCNetPanel.m：
//      · 进程内明文可见（TLS 在 App 进程内已解开，不需要证书、不受 SSL Pinning 影响）；
//      · 采集请求地址/方法/请求头/请求体 + 响应码/响应头/响应体/耗时；
//      · 规则引擎：block 阻断 / mock 伪造响应 / 改请求头 / 改请求体 / 改响应头 / 改响应体；
//      · 面板：列表 + 搜索 + 详情 + 一键「按这条生成规则」三步向导。
//    注：NSURLProtocol 是合法 API 不是 hook，Pure 档同样具备完整的采集/重写/拦截；
//        只有 NSURLSession 的 task/delegate 旁听放在 #ifdef FC_DEEP_HOOKS 内。
//
//  v51 相对 v50（老大 v50 真机截图：「这里会误判为导航栏」）
//    【现场】两张截图，浮标都写着 `FCv50 顶部保护区(搜索/导航)不处理`：
//      · 首页「关注 / 推荐 / 直播 / 超级88 / 穿搭」频道栏 `DXRootView 430x86`；
//      · 我的淘宝「本月已省5.0元 / 会员中心 / 88VIP / 红包优惠券…」会员卡 `DXRootView 430x184`。
//      两块都是运营位，都被保护区挡下 → 老大点都点不掉。
//    【根因】v50 的判据是「满宽 && 高 ≤ 22%屏(205pt) && 下沿 ≤ 35%屏」，这两个条件
//      86pt 和 184pt 都满足。**几何上分不开"导航条"和"运营条"**——它们都满宽、都靠上。
//    【做法一·收紧几何】真正的高度是天然分开的：搜索框 44pt、频道栏 86pt、会员卡 184pt。
//      判据改成「满宽 && 高 ≤ 70pt && 下沿 ≤ 20%屏」，一刀下去只有搜索框命中。
//      **不能**附加「含输入控件」条件——淘宝搜索框是 DX 自绘的，里面不一定有 UITextField，
//      加了反而让搜索框失去保护、退回 v48 那个"搜索框被压掉找不回"的状态。
//    【做法二·新增内容保护】`FCRectContainsSearchField`：每轮扫描开头把「真·输入控件」
//      （UITextField / UISearchTextField / UISearchBar，屏幕上部 30%）的矩形收一遍，
//      命中矩形只要与其中之一相交就一律不压。这是防止「已存规则把搜索框包进去」的硬闸门，
//      与几何保护区互补：几何拦"点选时误存"，内容拦"旧规则命中"。
//    【做法三·两处口径必须一致】`FCSanitizeUserRules` 的自愈判据同步改成同一口径，
//      否则会出现「保护住了但规则删不掉」（v49 就是这么来的）。
//
//  v50 相对 v49（老大 v49 真机：「部分元素刷新还是会恢复，页面会显示下再消失」）
//    【症状合起来是一件事】只有几何（pos）规则时必然两个毛病：
//      · 压0 只能在扫描 tick 里发生 → DX 每次重建先渲染出来、约 0.12s 后才被压掉 = 闪一下；
//      · pos 靠容差（±7/±14/±20pt）匹配 → 布局一移位（某板块消失导致整体上移）就失配 = 恢复。
//      两个症状同时消失只有一个办法：拿到**模板名**，让 `setTemplateItem:` 在渲染前就拦。
//    【根因一·首页板块从来没被压过】`FCRowZeroCapable` 从 v45 起只认 `UITableViewCell`。
//      真机 v49 诊断：`[高度] DXRootView | 201x265 @y613 | 宿主=AliIFCollectionView`——
//      首页双列卡片在集合里，不是表格行 → 判「不能归零」→ 大块免压（阈值 120pt）永远挡住
//      （265/333pt 全超阈值）→ 压0 一次都没发生，点选当场 hidden 有效、刷新就回来。
//      修：认 `UICollectionViewCell`；同时把「升级到整行」扩成「升级到整行/整项」，
//      集合项阈值 40% 屏（333pt/932=35.7%，用 30% 会漏）。
//    【根因二·27 条规则只有 4 条是 tpl】`FCTemplateNameOfView` 只沿祖先链向上找 DXRootView。
//      而目标一旦升级成整行 cell，DXRootView 在 cell **内部**，向上永远返回 nil →
//      点选只能退化成 pos 规则。修：加一条向下 BFS（限 160 节点），并且
//      压0 成功后自动把该节点背后的模板名追加成 `tpl:` 规则（`FCMaybeUpgradeRuleToTpl`，
//      规则数 ≥34 时停手，留余量给用户手动加）——下一轮重建就由源头拦截接管，不闪也不回弹。
//    【根因三·搜索框那条规则清不掉】v49 的顶部保护区判据是「下沿 ≤ 22% 屏」，
//      而真机那条 `pos:0.000,0.115,1.000,0.197` 下沿是 31.2% 屏（107~291pt / 932pt）
//      → 既没被保护、也没被自愈清掉，搜索框一直被压。改成「满宽 && 高 ≤ 22%屏 && 下沿 ≤ 35%屏」，
//      实测只命中搜索框那条，不波及 y313~403 的运营位（规则8）与 y429 起的板块。
//
//  v49 相对 v48（老大原话：「先放宽硬性约束，验证技术上的可行性，增加系统hook开关兜底」；
//  另反馈两点：首页也是「点选时消失、返回又恢复」；搜索框要保留但规则里找不到、恢复不了）
//    【需求拆解】
//      ①留白去不掉已到「不动系统类」的极限（v48 诊断：尺寸钩子已装在 MTDinamicXCell 上，
//        但行高仍是 -1/automatic，说明 UIKit 在这张表上根本不走 systemLayoutSizeFittingSize）；
//      ②首页板块在 UICollectionView 里，v46 那道防黑屏闸门只修了 UITableView 侧；
//      ③顶部搜索条被点选规则误压后，规则列表里十几条 pos 长得一样，用户无从辨认、无法恢复。
//    【做法一·系统 hook 总开关（Deep 档，默认关）】`FCAdBlockSystemHook_v1`
//      ·通用安装器 `FCHookGeneric(cls, sel, tramp, argc, retFirst)`：先验参数个数 + 返回类型
//        再 method_setImplementation（DM2：签名不对去调 = 100% 崩）；
//      ·接管点：UITableView 的 `heightForRowAtIndexPath:` / `_heightForRowAtIndexPath:`，
//        UICollectionViewLayout 的 `layoutAttributesForElementsInRect:`（**真正决定摆放的那个**）
//        与 `layoutAttributesForItemAtIndexPath:`，以及代理的
//        `collectionView:layout:sizeForItemAtIndexPath:`；
//      ·只对「登记过的 indexPath」动手，其它一律原样转发；trampoline **每次都查开关**，
//        关掉立刻恢复，不必重启（这是「兜底」的含义，不是一锤子买卖）。
//    【做法二·集合视图登记】`FCMarkCollectionItem`：以前 FCMarkRowZero 发现不在表格里就直接
//      return，首页点选等于什么都没做。现在会向上找 UICollectionViewCell → 登记 indexPath，
//      并在开关打开时挂上面那几个布局入口。
//      配套修 `FCPruneRowMarks`：原来一律发 `cellForRowAtIndexPath:`，集合类没这个方法 →
//      @catch 吞掉 → 登记永不失效 → cell 复用会把正常内容压成 0。现在按 UITableView /
//      UICollectionView 分开取，撤销逻辑才算真的成立。
//    【做法三·顶部保护区】`FCIsTopProtectedRect`：满宽（≥85%屏）且整条落在顶部 22% 屏内
//      = 搜索框/导航条，不是运营位。三处生效：点选不记任何规则、扫描不压、规则自愈清掉存量。
//      规则删掉后 `FCRestoreFlattenedIfNeeded` 会把搜索框自动插回来 —— 这就是「恢复显示」。
//    【做法四·规则面板看得懂】pos 规则在列表里显示成「位·顶部 x0% 11%~20% 满宽」，
//      原文按「展示串→原始串」记在 gFCPosRuleRaw，保存时换回去。这是老大「找不到这个」的正解。
//
//  v45 相对 v44（老大 v44 真机：还是那句「这个领券中心总是去不掉」，附诊断 + 截图）：
//    【现场】我的淘宝页：规则 5 条（全是首页模板/文字）、被挡节点 0、压0 容器 0、留白 0pt，
//    目标 `MTDinamicXCell | 0,501 430x142 | 压:否 tpl:- 拦:否`；坐标反查外层是
//    `UITableViewCellContentView` → **它是 UITableView 的一行**；浮标却写着
//    「是键盘容器(UIInputSetContainerView)，请点广告内容区」。
//    【根因一·点了白点】`FCHitViewAtPoint` 遍历所有窗口、后遍历到的窗口会覆盖前面的结果，
//    键盘/输入窗口里看不见的 `UIInputSetContainerView` 把命中抢走 → 点选在入口就被劝退
//    （那条 return 在 `FCPickNative` 最前面）。扫描侧早就跳过这些窗口，点选侧漏了同一个过滤。
//    修：点选侧整窗跳过 UITextEffects/UIRemoteKeyboard/_UI/含 Input|Keyboard 的窗口。
//    【根因二·就算命中也会被免压跳过】目标 142pt > 阈值 120pt，而「大块免压」是开着的 →
//    四个压0 入口一律 continue。免压的本意是「别制造大留白」，但表格行可以真归零、不会留白，
//    于是新增 `FCRowZeroCapable`：能归零的行不受免压限制。
//    【根因三·压了也是白块】压0 只把内容藏起来，行高 142pt 由 UITableView 决定，位置还在。
//    修：新增「行高归零」（Deep 档）——接管表格 delegate 的
//    `tableView:heightForRowAtIndexPath:` / `estimatedHeightForRowAtIndexPath:`，
//    只对自己点名登记过的行返回 0，其它行原样交给原实现；每轮校验行号归属，换人就撤销。
//    【配套】命中点落在表格行里时，压0 目标与点选目标都**升级到整行**（守卫：行高≤45%屏、
//    有效文字≤12 条），这样「压的是行、归零的也是行」，不会出现「文字没了、行还在」。
//
//  v44 相对 v43（老大 v43 真机：「我的淘宝」里「超级88领券中心」怎么点都去不掉）：
//    【现场】规则 5 条、压0 12 个、留白 466pt，目标卡片 `MTDinamicXCell 0,501 430x142`
//    诊断里是 `压:否 tpl:- 拦:否`——没有任何规则认领它，而且规则列表里也没有它的指纹。
//    【根因一·点选直接被劝退】`FCPickNative` 里 `fromWeb && trulyH5` 一成立就 `return`，
//    只弹一句「网页拾取失败」。而这块卡片的引擎被判定成 H5（页面有满屏空壳 WKWebView 干扰），
//    于是**一条 cls:/pos: 规则都没存下来**，用户点多少次都是白点。
//    修：H5 判定时不再中断——仍然不隐藏（隐藏等于藏整个网页），但 cls:/pos: 指纹照存，
//    交给扫描阶段的几何匹配去认领；提示也从「失败」改成「判定H5·已记N类+位置(不回退隐藏)」。
//    【根因二·满宽卡片永远存不了 pos:】原门槛要求「宽 <90%屏 **且** 高 <90%屏」，
//    可淘宝运营位几乎都满宽（430/430=100%），于是所有满宽卡片都被拒绝。
//    修：与 `FCIsUnsafeClassRule` 对齐——危险条件是「宽≥90% 且 高≥90%」**同时**成立
//    （那才是页面根容器的特征），只满足一个是正常卡片，允许保存。
//    【顺手修】大块免压开关打开后，把「已经压掉的」大位还原——否则开关只对新命中生效，
//    之前压的 155pt 大位照样留着白，等于没开。还原在 `FCReapplyAllZeroFrames` 开头做一次，
//    并且四个压0 入口都已带 `FCShouldSkipBigBlock` 判断，不会压回去造成抖动。
//
//  v43 相对 v42（老大 v42 真机：点选能用了、挡的数字也不再涨，但首页顶部出现 ~580pt 大白块）：
//    【现象】浮标 `规则9 挡0 压33`，首页 tab 栏以下到商品流之间整片空白。
//    【根因】不是回归 bug，是「压0 只让内容消失、不减坑位高度」这条硬约束在规则变多后被放大：
//    9 条规则里有 4 条压的是大运营位（gongge 四宫格 155pt、88 活动卡 135pt×2、直播卡 155pt），
//    每压一块就留一块等高空白，叠起来正好 ~580pt。
//    【修法·三项，都不动布局层】
//      ① 规则质量门槛 FCRuleIsJunk：拒绝点选误触产生的垃圾规则——含逗号/顿号/竖线的复合串
//        （真机「猜你喜欢,已选中」= tab 标题+状态词被拼成一串）、纯状态词（待使用/返回顶部/
//        已选中/去使用…）。这类规则拦不到广告，只会误伤含相同字串的正常容器。
//      ② 留白可见化：`FCWhiteSpaceEstimate()` 按「其祖先无压0记录」去重累加被压坑位高度，
//        浮标直接显示 `白~580pt`，诊断新增 `[留白] 合计 Npt（约 X% 屏高）` 与每条
//        `[压0清单] … 留白155pt 父=Cls`——压哪条值不值，一眼可判。
//      ③ 大块免压开关（持久化 `FCAdBlockBigBlockPass_v1`，默认关）：打开后高度 >120pt 的
//        运营位在四个入口（用户规则 / 源头模板 / 外壳 cell / 轮播空壳）一律跳过，
//        小广告（商品流推广卡 60~100pt）照常压，几乎不留白。
//    【已知边界】压0 无法真正减高度：UICollectionView 的 item 高度由 layout/dataSource 给，
//    改子视图 frame 不影响它。要根治只能在宿主布局层动手（hook 系统布局类违反本工程铁律，
//    故不做）。当前策略是「压得准、留白看得见、大块可跳过」。
//
//  v42 相对 v41（老大 v41 真机：不闪退了、白块也没了，但**无法选择广告元素**，且
//  浮标上「挡」的数字一直往上涨）：
//    【问题1 · 数字一直涨】v12 加的 gFCBuiltinBlocked 是「命中却被尺寸闸门挡下的**次数**」，
//    每轮扫描遍历到同一节点就再 +1，真机 978 看着像挡了上千个广告，其实只有几个节点。
//    修：加弱表 gFCBlockedSeen 按节点只计一次，新增 gFCBlockedUnique 表示「被挡节点数」；
//    浮标/诊断显示去重数，动作轮次另列。数字从此稳定，不再每 tick 往上涨。
//    【问题2 · 选不中广告元素】根因是「自己把想选的广告压成 0 了」——那一片是空白，
//    hitTest 够不着内容，点下去只能命中外层容器；再加上淘宝首页满屏空壳 WKWebView
//    (frame 0,0 430x932 DOM空) 会抢命中，v24 的穿透只认 DX/RN/Flutter/小程序四种引擎，
//    兜不住纯 UIKit 运营位 → 走网页通道 → 报「网页拾取失败」。
//    修：①**点选进入即临时还原全部拦截并冻结扫描**（FCRestoreAllBlockedForPicking +
//    gFCPickFreeze），退出点选解冻、按最新规则重新拦——这是「选得到」的根本前提；
//    ②穿透放宽为两档：引擎宿主优先，兜底取同坐标下非 WK、非系统私有、尺寸真实的
//    最深业务 view；③菜单新增「暂停拦截（恢复原样·用于点选）」——DX 已渲染过的卡片
//    光还原 frame 不会自动重新 setData，下拉刷新一次才真的回来，这个开关是兜底路径；
//    ④还原时连实例级 kFCBlockedRoot 标记一起清（弱表 gFCBlockedRoots 登记过），
//    否则 setData hook 看到旧标记继续 return，还原了也是空白。
//    【安全】暂停/冻结只作用于本插件自己的行为，不 hook 任何新系统方法；两档残留都会在
//    退出点选/恢复拦截后由常规扫描重新建立，无需重启进程。
//
//  v41 相对 v40（老大 v40 真机：注入后淘宝**闪退**，.ips 已定位到本插件）：
//    【崩溃铁证】Taobao4iPhone-2026-11-19-002646.ips：EXC_BAD_ACCESS(SIGSEGV)
//    KERN_INVALID_ADDRESS at 0x3fffffff，faultingThread = com.apple.uikit.datasource.diffing，
//    栈为 [objc_retain + 8] ← [FCAdBlock_Deep_v40 + 0x182EC] ← [initializeRootView + 316]
//    ← cellForItemAtIndexPath ← _createAndAppendViewAnimationsForInserts ← performBatchUpdates。
//    反汇编核对：0x182EC 正是 FCHookSetHeightSpec 里 objc_getAssociatedObject 之后那条
//    objc_retainAutoreleasedReturnValue（stub 0x1951c/0x19594 已按 indirect symtab 验证）。
//    【根因】v40 在被拦实例的 setter 里**同步**调 invalidateLayout/beginUpdates-endUpdates。
//    diffable data source 正在做 insert 动画、预取 cell 的过程中重入布局，正在初始化的
//    DXRootView 被提前释放 → initializeRootView 拿着野指针继续调 setOriginalHeightSpec:
//    → hook 第一行读关联对象就把垃圾指针交给 ARC retain → 崩。另外 FCZeroDXHeightSpec 用
//    valueForKey: 读 originalHeightSpec 旧值，在半初始化对象上同样会拿到垃圾指针（同类风险）。
//    【修法】① 重排改为「弱引用入队 FCEnqueueRelayout」+「扫描 tick 里 FCPerformPendingRelayout
//    统一执行」，hook 内绝不再同步重排；② 高度规格改「只写不读」，直接 objc_msgSend setter @0，
//    不再 KVC 读旧值；③ hook 内不再对 spec 做 FCProbeRecord/[description] 内省；④ 加重入闸。
//    例行 __fcadVer 40→41。
//
//  v40 相对 v39（老大 v39 真机：浮标 FCv39 压3→压15，但白块不但没消、反而更大——天猫图标和
//  淘宝秒杀卡也一起没了，商品流起点仍在 y≈590）：
//    【决定性铁证】把 v35 与 v39 两张截图并排：中间那段区域高度两版都是 ≈480pt，商品流第一行
//    都在 y≈590（占屏63%）。压掉 12 个东西，高度一毫米没减 → **压内部子视图只删内容、不减高度**。
//    这才是 v32~v39 八版打不动的真正原因：方向错了，不是判据不够准。
//    【v39 另一处死因】去类名闸门后函数内第一道排除是 hasPrefix:@"UI" —— 而目标恰恰是 UIView。
//    诊断里三层 UIView 全「压:否」就是它挡的。
//    【修法·从布局源头减高度】新增 FCZeroDXHeightSpec：把被拦 DXRootView 的 originalHeightSpec
//    置 0；同时 hook setOriginalHeightSpec:，让任何来源设的高度都被强制归零；再调
//    FCTriggerHostRelayout 让最近的 UICollectionView/UITableView invalidateLayout 重排。
//    安全边界：只在 spec 是 NSNumber 时改写，自定义 spec 对象只记日志不硬塞（绝不搞崩引擎）。
//    v39 的几何空壳调用停用（代码保留便于回退）。诊断新增 [高度归零]/[高度归属] 两段取证。
//    例行 __fcadVer 39→40。
//
//  v39 相对 v38（老大 v38 真机：白块仍在，浮标「规则3 内0 挡0 原3 压3」——压3全是老逻辑，v38 塌陷零触发）：
//    【v38 失败根因】v38 把几何判据套在 AliIFDXCollectionViewCell 类名闸门后，但真机撑白块的外层
//    容器类名又漂移了——坐标反查抓到 0,143 430x86 是普通 UIView + DXRootView(tpl:slider_icons)、
//    0,236 430x155 / 0,400 430x135 是普通 UIView（内部 gongge/88_campaign 的 DXRootView 已被压0）。
//    一个都不是 AliIFDXCollectionViewCell → 类名闸门把所有目标挡在门外，几何判据再对也没机会执行。
//    【三次真机类名漂移】v36/37 = AliIFDXCollectionViewCell → v38/39 = UIView / DXRootView，
//    证明「靠类名认领」此路不通。
//    【修法·去类名闸门】FCZeroRotorCellIfEmpty 对扫描到的所有容器统一跑几何+可见文字判据：
//    满宽≥75%屏 + 高60~170(覆盖86/135/155三层) + 屏幕y100~450 + 有效可见文字≤1；
//    内加系统容器/Scroll/tabbar 排除 + 已认领幂等。gongge/88 外壳的「文3」是内部 kFCZeroRec
//    压0节点的假文字，FCCellLiveTextCount 整枝跳过后数成0 → 正确认领；秒杀卡片(真文4~5)/商品流不误伤。
//    自愈仍用 FCPruneRotorCells 同源口径（离树或子树冒出>1条正常文字才还原）。例行 __fcadVer 38→39。
//
//  v38 相对 v37（老大 v37 真机：商品流防误伤成功，但白块塌陷一次没触发——浮标「内0 挡0 压68」、
//  白块 cell 仍「压:否 tpl:- 拦:否」）：
//    【v37 失败根因·三条交叉】①v37 只从「带源头痕迹的 DXRootView」向上找 cell，但真正白块
//    AliIFDXCollectionViewCell 0,143 430x86 上 tpl:- 拦:否、内部无源头痕迹，触发链根本走不到；
//    ②压0清单证明里面被压的 132x155 卡片是用户文字规则(kFCZeroRec)压的，v37 口径不认；
//    ③白块候选判据 height≥120 把 86pt 轮播位天然排除，反而报了带正常商品的 430x155 秒杀卡片。
//    【精准修法·几何判据认领】新增 FCZeroRotorCellIfEmpty：扫描阶段直接对 AliIFDXCollectionViewCell
//    按四重判据认领——满宽≥75%屏 + 高60~120(覆盖86、排除155秒杀) + 屏幕y100~300(搜索栏下轮播区、
//    排除y400+商品流) + 有效可见文字≤1(秒杀卡片文4~5被挡)。留树重压、独立 gFRotorZeroed 表。
//    【专属自愈口径】v37 的「源头痕迹消失才还原」对无痕迹的轮播位会刚压就还原，故 v38 另立
//    FCPruneRotorCells：cell 离树或子树冒出>1条正常文字才还原；配 FCCellSubtreeLiveText 专计数子树
//    （绕开 cell 自身 kFCZeroRec 导致 FCCellLiveTextCount 首行返回0的坑）。例行 __fcadVer 37→38。
//
//  v37 相对 v36（老大 v36 诊断三修后带回决定性证据——白块真凶第一次锁死）：
//    【交叉印证】v36 [白块候选] AliIFDXCollectionViewCell 0,400 430x135（压:否 tpl:-）
//    与 [压0清单·源] DXRootView 原0,0 430x135→0x0（88_campaign）尺寸完全吻合=同一坑位内外两层；
//    坐标反查采样点覆盖的最内层也全是这个 cell。根因定案：源头拦/压0只作用于内部 DXRootView，
//    外层 AliIFDXCollectionViewCell 仍占满宽高度=白块。second_pit/campaign_bottom_bar 走 hook
//    return、连压0表都不进，同样留空壳 cell。
//    【精准修法·不误伤商品流】新增 FCZeroBlockedCellShell：扫描阶段从「带 kFCBlockedRoot /
//    bridge模板命中」的 DXRootView 向上最多4层找 AliIFDXCollectionViewCell，满宽+高80~32%屏+
//    无有效内容(≤2文字)才压0外壳(留树重压,独立gFCShellZeroed表)；商品流 recommend_* 无源头
//    痕迹、根本不触发。FCPruneBlockedCellShells 每轮自愈：cell离树/内部痕迹消失(模板复用成正常
//    卡片)即还原。kFCBlockedRoot 前移到全局区供扫描阶段读取。
//    例行 __fcadVer 36→37。
//
//  v36 相对 v35（老大 v35 同页真机：截图+诊断都在首页推荐tab——[源头拦截]secondfloor_10
//    首次命中，但搜索栏下白块仍在（天猫入口+淘宝秒杀卡片还在）；且诊断[白块候选]报「无」
//    与截图白块矛盾——诊断判据把自己过滤瞎了）：
//    【诊断三修·不改任何拦截/压0逻辑，零功能风险】老大选「修诊断再精准打」：
//    ①放宽 FCAppendBlankContainerDiag：UIScrollView/UICollectionView/UITableView 不再排除、
//      子树文字阈值 2→8（白块右侧秒杀卡片多文字被挡）、已压0容器也列出并标 originalFrame；
//    ②新增 FCAppendCoordinateProbe：对白块采样点(x中心,y=200/350/500)遍历全树，
//      列覆盖它的大容器(面积小→大),类名+frame+压0+alpha+模板名——按坐标抓无文字大容器；
//    ③新增 FCAppendZeroedList：列所有高度≥100的压0记录 originalFrame→当前frame，
//      专抓「压0后 DX 重设 frame 回来」撑白块那层。
//    ④修误导提示：深扫未捕获secondfloor=源头拦截生效(正常)，不再提示进「我的淘宝」页。
//    例行 __fcadVer 35→36。
//
//  v35 相对 v34（老大 v34 真机：second_pit 源头拦截命中+源头压0容器4个，但首页
//    搜索栏下白块仍在，天猫入口+轮播点还在——被压的4个容器都不含白块主体）：
//    【白块真凶修正】v34 误判「secondfloor 是首页信息流容器、拦了会整页空白」，
//    实际 golden 取证：商品信息流是 recommend_* 系列（recommend_m_home_*/
//    recommend_newface_*），secondfloor（secondfloor_10/secondfloor.zip,columnType=one）
//    是独立的搜索栏下运营楼层。老大授权「拦+压，天猫入口一起去掉」。
//    改：①内置身份表加 secondfloor 子串（拦内容+FCZeroSourceRoot 压容器，商品流不碰）；
//    ②诊断加「白块候选容器」只读段（宽≥90%屏/高150~600/无文字大容器，列类名+frame+
//    bridge模板名+是否命中拦截），若 v35 仍未消白块，一段定位真凶不再猜容器层级。
//    例行 __fcadVer 34→35。
//
//  v34 相对 v33（老大 v33 真机：88横幅已消失=源头拦截生效；只剩搜索栏下方大白块，
//    压0从42暴涨到101仍压不掉）：
//    【白块真因】它是 second_pit_searchbar_slim 运营坑位（轮播+天猫入口，约半屏），
//    既不在内置拦截表、用户也没加 tpl: 规则；内容文字被压0后，承载它的 DXRootView
//    容器仍占着 frame → 空壳留白。空壳清理的 45%屏闸门+非空壳判定都够不到它。
//    改：①内置身份表加「second_pit」子串（绝不写 secondfloor——那是信息流容器，
//    拦了整页空白）；②扫描阶段按 bridge 模板映射找到命中的 DXRootView 容器，
//    FCZeroSourceRoot 把它压0（独立 gFCSourceZeroed 表 + 每轮重压），命中即拦内容、
//    容器也塌；③FCPruneSourceZeros 每轮自愈——容器离树/模板被复用成正常卡片时还原，
//    防误伤。例行 __fcadVer 33→34。
//
//  v33 相对 v32（老大 v32 真机：压0生效42个/重压81次，但大白块与88横幅仍在）：
//    【两处根因——源码+真机取证交叉锁定，非猜】
//    ①大白块：FCRemoveEmptyShellIfNeeded 只查直接父一层 + 高度上限 30%屏；真机
//      secondfloor 坑位约 35%屏(325pt)、且命中文字隔 2~3 层才到坑位 → 两关都挡掉，
//      于是「文字压0了、坑位容器仍占一大块高度」= 搜索栏下方纯白空白。
//      改：向上最多3层逐层判空壳，上限放宽 45%屏（仍低于50%黑屏硬闸门），必须真·空壳
//      （自身无文字+可见子view≤1且有尺寸）才压，遇根容器/大容器立即停。
//    ②88横幅：真机取证模板名只在 setTemplateItem:(DXTemplateItem:recommend_m_home_2025_88_
//      campaign_card_67) 出现，setData: 数据里 template=0键为空；v29~v32 只 hook setData，
//      所以日志显示「源头拦截命中」但横幅照常完整渲染。
//      改：FCHookSetTemplate 命中 tpl:/内置模板即不设模板并打实例标记，FCHookSetData 联动
//      return；模板名不命中时清标记自愈，防 DXRootView 复用导致正常卡片被误拦。
//    例行 __fcadVer 32→33。
//
//  v32 相对 v31（老大 v31 深扫定案 + 明确指令「把窗口大小改成0」）：
//    【定案】深扫输出「数据里未找到广告文案——文案写在远程模板zip」——证明 secondfloor
//    的消费券/领券中心文案写死在远程模板包，数据层无法按文案删，只能视图层处理。
//    【核心改造】隐藏手段从 removeFromSuperview 改为「压0塌陷」：命中元素不摘出视图树，
//    只把 frame.size 压成 0 + alpha=0 + clipsToBounds=YES。原因：remove 后节点离开视图树，
//    DX 动态化引擎下一帧重建该节点 → 扫描器够不着 → 「删→重绘」拉锯、留白复现；压0则节点
//    一直在树里，新增 FCReapplyAllZeroFrames() 每轮扫描开头重新压制，DX 重设 frame 也压得回。
//    FCFlattenRecord 增 originalFrame/alpha/clips/zeroCollapsed，规则删除时 FCRestoreZeroRecord 还原。
//    空壳父容器（留白框）同样改压0。诊断/浮标新增「压N个窗口」实时可见。
//    例行 __fcadVer 31→32。
//
//  v31 相对 v30（老大 v30 真机——源头拦截验证成功+发现点选误判 bug）：
//    【成功证据】内置命中5、日志出现两条 [源头拦截]（88_campaign/campaign_bottom_bar），
//    hook 数据入口链路通；超级88数据被拦后剩模板空壳（留白）。
//    【点选 bug】老大点「3张177元消费券」报「这是输入控件」——运营条按钮正是系统
//    UITextField/UITextView，v21 加的精确输入拦截挡住了广告点选。改为只拦键盘私有容器
//    (UIInputSet/UIKeyboard)，放行普通输入控件。
//    【深扫定案】添加 FCProbeDeepWalk 递归8层，对 secondfloor 数据把命中广告文案的
//    完整 key 路径打进诊断——判定文案在不在数据里：在→下版做 item 级精准删（不碰我的订单）；
//    不在→文案写在远程模板zip，只能视图层/源头模板拦。诊断新增「secondfloor 文案深扫」段。
//    例行 __fcadVer 30→31。
//
//  v30 相对 v29（老大 v29 诊断：Deep 档对了，但规则仍 10 条旧文字——没重新点选，
//  且发现两个真 bug 让点选即使做了也可能白费）：
//    ①模板提取漏分支：真机取证多数卡片模板名在 data.style.template（22键那批），
//      v29 只取顶层 template / data.template，补 style.template 两级；
//    ②点选取名不可靠：v29 靠 KVC 读 DXRootView.data 属性（Swift/ObjC 混合很可能读不到），
//      改为 hook 在 setTemplateItem:/setData: 时建立「实例→模板名」bridge 映射，
//      点选直接查表；
//    ③内置两个身份型广告模板 88_campaign(超级88) / campaign_bottom_bar(底部活动条)，
//      用核心身份子串匹配避开版本号，尊重内置开关——不点选也能先见效；
//    ④每版例行 __fcadVer 29→30。
//    说明：tpl: 规则仍需用户点选生成，内置只覆盖两个铁证模板。
//
//  v29 相对 v28（老大 Deep 档源头参数取证决定性证据）：
//    【证据】12 条 setData: 参数全是 NSDictionary，data.template.name/version 直接可读
//    （如 name=secondfloor/version=10 → DXTemplateItem:secondfloor_10）；
//    setTemplateItem: 对象 description 带完整模板名（recommend_m_home_2025_88_campaign_card_67
//    即老大一直要去的「超级88领券中心」）。用户文字规则 0 命中——文案不在这两层摘要深度内，
//    但模板名确定可见且比文案稳定（服务端改文案不改模板身份）。
//    【根治思路】不再视图层删了被 DX 重绘：源头 setData: 若模板名命中 tpl: 规则，
//    直接不调原 IMP——数据不进引擎，卡片无从渲染，自然不会重绘。
//    ①点选命中元素向上找 DXRootView，读 data.template 或 templateItem description，
//      自动存 tpl:模板名 规则（通用能力，不硬编码淘宝模板）；
//    ②Deep 档 FCHookSetData 精确匹配 tpl: 规则命中即返回，未命中才调原实现；
//    ③tpl: 纳入指纹类规则（精确去重/160字上限/面板「模」标签/诊断类型标注）；
//    ④浮标提示显示模板名，老大一次截图即可确认点中了哪个模板。
//    【安全】仅精确匹配，不用子串；只拦用户明确点选的模板；清空规则菜单可即时自救。
//
//  v28 相对 v27（老大回传 v27 真机 DX 类表/方法名——取证成功）：
//    【拿到的证据】DXRootView 确有 setData:/setTemplateItem: 数据入口；Swift 类
//    _TtC23TurboUIBuilderFramework11DXCardModel 真机存在但自身仅 init/.cxx_destruct，
//    业务方法不暴露 ObjC 运行时 → 印证 swizzle 够不着，静态判断被真机证实。
//    【仍缺一环】不知道 setData: 传进来的数据形态，无法判断广告文案在不在数据里；
//    猜着写过滤会清空整页数据（黑屏）。故 v28 只在 Deep 档加「源头参数取证」hook：
//    ①hook DXRootView setData:/setTemplateItem: 与 DXScrollerLayoutCell setViewModel:，
//      只旁听参数、先记后调原 IMP，不改返回值与调用顺序；
//    ②递归摘要(深度≤3/层6键3元素/单条单行≤700字)+去重40条上限，防日志爆炸；
//    ③扫描用户文字规则，命中即打【命中广告:xxx】——一眼判定源头可否精准过滤。
//    Pure 档保持零 hook 不变；诊断面板输出取证段，精简复制优先收录。
//
//  v27 相对 v26（老大真机诊断：命中:✓的「领券中心」「待使用」仍可见）：
//    【停止盲改，转源头取证】v24/v25/v26 连续三版在 Pure 视图层猜「删哪层容器」均无效，
//    诊断「命中✓仍可见」证明删掉的 DX 节点被引擎下一帧重绘恢复，视图层已到天花板。
//    静态分析确认 DXCardModel 是 Swift 类(_TtC23TurboUIBuilderFramework11DXCardModel)，
//    常规 ObjC method swizzle 够不着；ObjC 侧 DXBaseDataParser/DXRootView 虽存在，但没有
//    真机方法名就无法写精准 hook。故 v27 只加「只读运行时取证」，不动任何隐藏逻辑：
//    ①objc_copyClassList 扫全部类，列出真实 DX/TurboUI 类名（从真机反推前缀，不猜）；
//    ②对 DXRootView/DXBaseDataParser/DXImageView/DXTextView 等关键类，列自身+两层父类
//      的 selector 清单，定位 data/model/bind/render 入口，供 Deep 档源头拦截；
//    ③诊断面板输出 [DX类表]/[DX方法]，精简复制同步保留。纯只读，A/B 两档均不 hook。
//
//  v26 相对 v25（老大真机诊断决定性证据：命中:✓的元素仍可见、留白框还在）：
//    【纠正方向】v25「猜外层卡片整块删」是错的——诊断显示命中✓元素仍在树里可见，
//    真相是删了 DX 管理的容器后，阿里 DX 动态化引擎下一帧重绘恢复，进入「删→重绘」打架，
//    表现为留白/时有时无。改为：①FCCardShellForHide 回退为「只删命中元素自身」，不碰
//    DX 大容器，粒度精确不与引擎打架；②新增 FCRemoveEmptyShellIfNeeded——删掉命中元素后
//    若直接父容器被删空（无文字+子view≤1+尺寸像块）则连空壳一起移除，消除留白框。
//    【技术天花板】DX 是服务端驱动的原生动态化，视图层删除存在「删了又重绘」的拉锯，
//    Pure 档视图扫描有天然上限；彻底根治需 Deep 档从宿主广告数据/源头拦截（待评估）。
//
//  v25 相对 v24（老大真机：点选生效、内置命中2，但①隐藏后留空白方块②部分元素选不中）：
//    ①留白根因：命中文字 label（如「淘宝直播抢10亿」/「芭芭农场」）只删了 label，外层带
//      背景/固定高度的卡片容器还在占位置。新增 FCCardShellForHide：从命中 view 往上找
//      最内层「宽≥60/高36~30%屏/子view≤8/父更大」的卡片整块移除，下方元素自动补齐；
//      高度上限远小于 50%屏 防黑屏闸门。
//    ②「这是输入控件」误判：阿里 DX 的 DXTextView 内部继承 UITextField 被 isKindOfClass
//      误判。改为只有类名精确等于 UITextField/UITextView 或系统输入私有前缀才拦，宿主
//      自定义子类一律放行。
//    ③定位增强：点选红框标签带「引擎·类名/文字」，截图一次定位命中了什么，不再靠猜。
//
//  v24 相对 v23（老大真机：不再黑屏，但「界面元素都无法选取」，浮标「H5内元素·网页拾取
//  失败」/「这是输入控件」；诊断显示残留 pos:0,0,1,1 全屏垃圾规则）：
//    根因：①FCHitViewAtPoint 自写深度遍历把覆盖在最上的空壳 WKWebView 内部 WKScrollView 当
//    hit（DOM空），引擎判 H5→JS失败→降级又被 webInternal(祖先链有WK)拦死；真正运营位在
//    下面 DX 层够不着。②输入控件误判：rangeOfString:Keyboard/InputSet 太宽泛。③残留全屏
//    pos 规则:0,0,1,1。
//    修复：①点选命中落在 WK 内部时，穿透找同坐标下最深的 DX/RN/Flutter 宿主 view 替换 hit；
//    ②降级原生只看命中元素「自身引擎」是否 H5，不再看祖先链 WK；③输入拦截收紧为精确前缀；
//    ④pos/cls 规则拒绝占屏≥90% 的根容器，启动时自愈清除历史全屏规则。
//    网络取证真机已验证：捕获 91 条 URL（alicdn 图片/字体/JS），证明旁听通道有效。
//
//  v23 相对 v22（老大真机：打开软件直接黑屏，浮标「原17」=17 个元素被塌陷）：
//    【黑屏根因】v22 让「用户硬命中」绕过全部尺寸闸门，含 height>50%屏 的根容器保护；
//    点选存的 cls: 祖先链规则命中页面根容器(DXRootView 等) → 整块 removeFromSuperview → 黑屏。
//    修复①：大容器闸门(height>50%屏 或 width>95%屏)无条件生效，任何规则不得移除，防黑屏底线；
//    仅小元素(height<18/width<40)的用户硬命中仍放行，保留 17pt「领券中心」可隐藏。
//    修复②：浮标菜单 topVC 用 FCHostTopVC 兜底，黑屏/异常时仍能弹出「清空规则」自救。
//    ③【新增】进程内网络取证（替代电脑 Fiddler）：注册 FCNetProbe(NSURLProtocol) 只读旁听
//    App 请求 URL，canInitWithRequest 记下即 return NO——不接管/不改包/不 hook 系统方法，
//    默认关闭、菜单主动开启；诊断面板输出「----- 网络取证」段，精简版保留。天然不受 SSL
//    Pinning 影响（不解密只读 URL）。局限：宿主若有拦截型 protocol 先处理可能漏记。
//
//  v22 相对 v21（老大发来 v21 诊断文本——日志能发了，但暴露诊断口径误导 + 小元素隐藏失效）：
//    诊断证据：领券中心=[DX动态] DXImageView 130x17 (19,663)、顶层VC:-、所有元素「命中:无」
//    但有 1 条用户规则。三个根因一并修：
//    ①诊断口径误导：v21 只拿元素「自身文字」(FCOwnTextOf) 判命中，不查 cls:/pos: 指纹与
//      类名，隐藏已生效也会显示「命中:无」。新增 FCDiagHitRule 完整复刻 FCApplyNativeRules
//      的真实判定（类名精确→指纹→子树文字），命中行显示「✓规则」。
//    ②诊断不显示规则内容——无法判断点选存的到底是文字还是指纹。顶部逐条打印
//      「规则N[类名/位置/文字]: 内容」，精简版也保留。
//    ③真隐藏 bug：尺寸闸门 height<18 在命中判定之前，真机「领券中心」仅 17pt 被直接跳过，
//      存了规则也永远隐藏不了。改为先判用户规则硬命中、命中即绕过尺寸闸门；内置词仍走闸门。
//    ④修顶层VC:-（FCDiagWindow 抢 keyWindow）——新增 FCHostTopVC 遍历非插件 window。
//    ⑤诊断结束语文案「一键复制全部」→「复制精简」。
//
//  v21 相对 v20（老大反馈「日志文件字数太多我无法发送」+ 点搜索框误选键盘容器截图）：
//    ①诊断日志瘦身：新增 FCOwnTextOf 只取 view 自身文字，不再对每个 view 递归整棵子树
//      收集文字（旧版父容器与子 label 反复重复输出同样内容，日志暴涨到无法发送）；
//      诊断循环按 class+文字+坐标 去重，正文最多 80 行，超限提示改走复制精简。
//    ②复制双模式：诊断顶栏改为「关闭 / 复制精简 / 复制全文」三按钮；新增
//      FCDiagBriefString 从全文提炼要点（标题/顶层VC/用户规则/引擎图例/命中行），
//      最多 45 行，用户直接粘贴精简版发我，无需截图也无需发超长日志。
//    ③点选系统输入控件拦截：FCPickNative 开头跳过 UITextField/UITextView/UIInput*/
//      _UIInput*/Keyboard/InputSet 等键盘与输入容器，浮标提示「点广告内容区」，
//      杜绝点搜索框选中 UIInputSetContainerView 记 0 类。
//    ④注入脚本 __fcadVer 20→21，确保热更新后的新词表/幂等锁生效。
//
//  v20 相对 v19（老大三张真机截图 + 诊断输出定案）：
//    诊断证据：所有板块都是 [原生] DXRootView/DXScrollerLayoutCell/DOOTabItem/AUIconFontView，
//    顶层VC=TBMainViewController；唯一 WKWebView frame 0,0 430x932 却 DOM空=空壳容器。
//    → 之前判「运营位是 H5」错误！真相是阿里 DX 原生动态化，被空壳 webview 带偏。
//    修复三块：
//    ①新增元素引擎识别体系 FCEngine/FCEngineOfClass/FCEngineOfView——点选按命中元素
//      真实引擎(DX动态/RN/H5/原生/Flutter/小程序)路由：非 H5 直接走原生，不再看祖先链
//      有无 webview；浮标显示「DX动态·已记N类」让用户看清点中了哪类板块。
//    ②诊断面板：关闭/复制按钮移到 TextView 上方的固定顶栏（旧版 TextView 覆盖按钮点不到）；
//      新增「一键复制全部」+ toast，用户粘贴文本发我，无需截图；每行标注板块引擎。
//    ③诊断开头加引擎图例与「空壳 webview」提示，便于用户理解为何有的板块选不中。
//
//  v19 相对 v18（真机截图：浮标「网页未中→原生·已记0类+位置」，红框「已选中:WKScrollView」）：
//    证据链：v18 降级链路生效，但选中 WKScrollView=运营位其实是 H5 渲染在 WKWebView 内，
//    网页 JS 拾取失败、降级原生对 H5 无效（原生树无宿主类可记，0类）。
//    修复：①FCPickJSFmt 加固——命中 body/空白时在触点周围偏移再试；向上找容器时限制不越过
//      body、高度≤85%视口；容器过大退回用命中元素本身（避免隐藏整版）；补抓 innerText/alt/id/class/img。
//    ②JS 具体失败码透传浮标（网页空点/网页过大/网页报错），截图一次即可定位；
//    ③降级原生时若命中在 webview 内部(hit→祖先含 WK*)，只记诊断不隐藏、不存全屏 pos 规则，
//      提示「H5内元素·网页拾取失败,请点文字处重试」，杜绝隐藏整个网页。
//
//  v18 相对 v17（真机截图：淘宝「我的淘宝」页点选运营位，浮标显示「网页·未命中元素」）：
//    根因：FCPickAtPoint 只要触点祖先链有 WKWebView 就锁死走网页通道，elementFromPoint
//    返回 MISS/TOOBIG/err 就直接失败、不降级原生。而淘宝页面常驻各种 H5 容器 webview
//    （预热/广告SDK），会员中心/超级88领券中心/金刚区这些运营位是原生/Weex 渲染，
//    被 webview 带偏后 JS 抓不到 → 点选永远失败。
//    修复：①web 通道加前置校验（可见 + 宽高≥160 + frame 覆盖触点），排除 1x1 隐藏 webview；
//    ②网页 JS 失败(MISS/TOOBIG/err/无特征)自动降级到 FCPickNative 走原生拾取，浮标提示
//      「网页未中→原生·已记N类」让用户看降级发生；③原生拾取抽成函数两路复用，并排除
//      WKContentView/WebView 私有类，避免存下无效 cls: 规则。
//
//  v17 相对 v16（老大要求：全面分析淘宝 10.56.10 广告，补进列表，标注广告类型，适配通用）：
//    ①新增「通用广告类型体系」FCAdTypeClassTable——7 大类型（开屏/激励/插屏/横幅/信息流/
//      运营位/联盟），丰巢类(v14 真机实证) + 淘宝类(10.56.10 主二进制 17385 个 ObjC 类静态
//      提取, 74 个高置信类)统一进表，新增 App 只加一行即可。
//    ②FCClassIsAd 改为「权威表精确匹配 + 通用强特征词根兜底」双通道，保留 Adress/Address 防护。
//    ③FCResolveClass 支持多宿主命名空间（HiveConsumer. / Taobao4iPhone. / 无前缀 ObjC）。
//    ④FCAdBlock.plist 增加淘宝 Bundle，巨魔注入不读 plist 但 deb/插桩路径也需要能命中。
//    ⑤诊断面板每条命中标注广告类型；规则面板类型标签补充类型色。
//    ⑥B 档 deep hook 增加淘宝开屏/激励/联盟 SDK 源头拦截。
//    淘宝广告架构证据：SPSplash*/TBBootImage*Splash/TXSplash*(开屏)、TBRewardKit/
//    TBCashRewardService(激励)、TBTDBanner*(横幅)、AKTsAlimamaAdAbility/Munion*/(联盟)、
//    MMAdBizSDKBundle.bundle；中文广告文案多在服务端动态下发，主二进制命中少。
//    静态分析未真机验证淘宝，标注为「静态推断」，以真机反馈为准。
//
//  v14 相对 v13（真机浮标「FCv13 规则9 内0 挡0 原19 H50」，运营位仍不动）：
//    连续多版盲改无效——停止猜测，改为「诊断优先」。真因待定：内0挡0 说明原生扫描
//    完全没匹配到这些运营位文字，它们极可能在 WKWebView 里（H5）或文字画在切图上。
//    v14：①浮标菜单加「诊断当前页面」——把原生视图树(class+文字+frame)和
//    WKWebView 的 DOM 文本/图片名全部导出到浮标可滚动文本框，截图即可一次定位；
//    ②网页 sweep 加固：glob 匹配 alt/aria-label、放宽文字长度、body 直接文本兜底。
//
//  v13 相对 v12（老大问「规则里为什么都是文字」+ 浮标内0挡0）：
//    根因：点选拾取只取「最长中文串」当规则（FCPickRuleText），图片型运营位
//    （文字画在图片里、无真实文本节点）根本记不住 → 规则面板清一色「文」。
//    v13 点选改为「元素指纹」：①网页生成 CSS 选择器路径存 `sel:` 规则，注入脚本
//    用 querySelectorAll 精确命中；②原生存 `cls:类名` + 屏幕相对位置 `pos:`；
//    ③规则面板新增「选/位」类型标签；④注入脚本加版本号 __fcadVer，避免
//    __fcadLoaded 幂等导致旧词表闭包常驻、新关键词不生效。
//
//  v12 相对 v11（真机十一次反馈：「FCv11 规则8 内0」，部分运营位仍没隐藏）：
//    截图「我的」页明确显示 寄件省钱卡/查价领返现/100元寄件券包，但内置命中 0。
//    两个原因：①v11 的内置闸门要求宽≥120pt，而这些卡片实测约 109pt，全被挡；
//    ②「100元寄件券包 / 69.9元 / 马上抢 / 洗护券」不在内置关键词里（旧词是
//      「百元券包 / 69.9元抢」），文案对不上。v12 放宽闸门到 90pt、按截图补词、
//      H5 的 K 同步，并在浮标加「挡N」显示被闸门拦下的命中数供诊断。
//
//  v11 相对 v10（真机十次反馈：重启后隐藏仍没生效，规则 5 条都在）：
//    真因不是持久化——截图浮标「FCv10 规则5」证明规则完好。是**内置运营广告关键词
//    只喂给 FCTextsAreOperationAd 做诊断计数 gFCOpEvidence，从不参与任何 view 隐藏**；
//    FCApplyNativeRules 只匹配「用户点选规则」，而用户那 5 条全是业务文案（生活服务/
//    我的卡包…），订单页「百元券包限量1折」banner 从来就没进过隐藏流程。
//    v11：①内置关键词并入有效规则表，真正隐藏；②关键词按真机文案更新（限量1折、
//    5元立减券、69.9元抢、立即抢购、9.9洗衣、领福利…），H5 的 K 数组同步；
//    ③内置命中加严格尺寸闸门（高≤25%屏/宽≥120/子树文本≤14）防整页误伤；
//    ④恢复判定改用合并规则表，避免内置规则被当成「已删」而立刻恢复；
//    ⑤菜单加「关闭内置规则」逃生口；⑥浮标加「内N」计数供诊断。
//
//  v10 相对 v9（真机九次反馈：App 退出重开后隐藏失效）：
//    两个方向同时堵死——①数据丢失：规则 NSUserDefaults + Library/plist 双保险，互为兜底；
//    ②重开没重扫：监听 UIApplicationDidBecomeActive，前台激活延迟 0.6s 强制重扫+重注入
//      （冷启动时页面 view 全新、无隐藏标记，必须重建隐藏态）。浮标「规则N」供诊断。
//
//  v9：修隐藏元素跳动/失效真因（FCTextsOf 读不到 hidden view）+ 规则类型标记与左滑编辑删除。
//    ①修复隐藏「失效」真因：v7 的可逆判定对 hidden view 调 FCTextsOf 读文字，但
//      FCCollectText 见 hidden 直接 return → 读到空 → 每 0.3s 误判「规则已删」自动恢复显示。
//      v9 改为隐藏时把「命中的规则串」存 associatedObject，恢复判定改为查该规则是否还在规则表。
//    ②规则面板：每条规则左侧显示类型标签（文/ID/类/图，按 #/. /img: 前缀判定，配色区分），
//      左滑露出「编辑/删除」按钮，编辑聚焦输入框、删除移除该行；点空白/完成统一保存。
//
//  v8：点选浮标让位到顶部 + 点击自动识别并用红框文字标记选中元素。
//    ①点选时浮标盖住页面上方 banner，且「点浮标=取消」，导致那一条区域元素选不中 →
//      进入点选把浮标挪到顶部安全区(y=52)让开内容区，点选改为连续模式（点顶部浮标才退出）。
//    ②点击命中后画临时标记：红框覆盖元素 frame + 标签显示识别到的文字/class，2.5s 消失；
//      网页 JS 回传元素 rect(x,y,w,h)，原生用 convertRect:toView:nil。
//
//  v7：止血 class 规则泛化误伤整页 + 隐形菜单连锁循环点击。
//    根因：v6 点选无文字元素时把触点最深的 UILabel/UIImageView 等**系统通用类**存成 class 规则，
//         扫描用 substring 匹配 → 命中整页同类控件（浮标显示 原141），连 UIAlertController
//         弹窗内容也被隐藏 → 用户点浮标后菜单弹出但内容不可见，误以为没弹，继续点屏幕误触
//         「点选广告元素」这个隐形按钮进入 picking → 表现为「循环点击吃掉整页」。
//    修复：①系统通用类禁止入库 + 启动时自愈剔除历史危险 class 规则；②class 名改精确相等匹配；
//         ③扫描排除 UIAlertController/键盘/文字特效 window 与 view；④被隐藏 view 记标记，
//         规则删除后恢复 hidden=NO（隐藏可逆）；⑤菜单加「清空全部规则(恢复页面)」紧急入口；
//         ⑥picking 模式点浮标自身=取消，不再误拾取。
//
//  v6：修浮标边缘吸附几何 bug + 点选多特征（文案/alt/id/class/img）。
//    1) 浮标可拖动：touchesMoved 更新位置；松手靠近左右边缘自动收成「小白条」吸附贴边；
//       点小白条展开回完整浮标。tap 完整浮标弹出操作菜单（点选广告/规则管理/复位）。
//       区分 tap 与 drag（位移阈值），拖动不误触发菜单。
//    2) 规则管理面板：独立 gFCPanelWindow（canBecomeKeyWindow=YES，可弹键盘），列出已生效规则，
//       每条是可编辑 UITextField + 删除按钮，支持新增/完成；写回 NSUserDefaults 并即时重注入。
//    3) 修复「进其他页面再返回隐藏失效」：文案收集读 attributedText.string；规则匹配改双向
//       （规则⊇文案 或 文案⊇规则，短串设 3 字门槛防误伤）；FCApplyNativeRules 每次扫描强制重扫，
//       不设启动后轮数上限（技能第九节：页面返回后重建，必须周期性幂等重扫）。
//
//  沿用 v4：点选自动识别网页(WKWebView→JS elementFromPoint)/原生(视图树容器→hidden)；
//  开屏强特征；网页规则 JS 注入；B 档源头拦截宿主自有类；排除 Adress/Address。
//
//  硬约束：不 hook 系统类方法（自定义 UIWindow 子类重写 hitTest 不属于 hook）；
//  纯 .m 无 Logos；B 档只改宿主自有类；A 档零 hook。
//

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>   // v41：只写不读地调 setter，避免 KVC/读属性碰到野指针
#import "FCNet.h"          // v52：进程内网络抓包 / 重写 / 拦截

#define FCLog(fmt, ...) NSLog((@"[FCAdBlock] " fmt), ##__VA_ARGS__)

#pragma mark - 前置声明

static void FCUpdateBadge(void);
static void FCShowBadgeMsg(NSString *msg);
static NSArray<NSString *> *FCUserRules(void);
static void FCSetUserRules(NSArray *rules);
static NSString *FCJSSafe(NSString *s);
static NSString *FCBuildInjectionJS(void);
static NSArray<NSString *> *FCBuiltinAdKeys(void);
static BOOL FCBuiltinEnabled(void);
static BOOL FCNetInjectionEnabled(void);
static void FCNetSetInjectionEnabled(BOOL on);
static UIViewController *FCHostTopVC(void);
static void FCApplyNativeRules(void);
static void FCInjectWebViews(BOOL force);
static void FCPickAtPoint(CGPoint p);
static void FCPickNative(UIView *hit, CGPoint screenP, NSString *fallbackHint);  // v18：网页失败降级原生
static void FCPickNativeApply(UIView *hit, CGPoint screenP, NSString *fallbackHint);
static void FCEnableSystemHookIfNeeded(void);
static void FCPickConfirmShow(NSString *title, NSString *detail,
                              UIView *previewTarget, void (^onConfirm)(void));
static void FCPickConfirmFinish(BOOL confirmed);
static void FCPickConfirmDismiss(void);
static void FCPreviewSetTarget(UIView *target, BOOL hidden);
static void FCPreviewClear(void);
static void FCShowActionMenu(void);
static void FCEnsureBadgeWindow(void);
static void FCShowRulePanel(void);
static void FCHidePanel(void);
static void FCCloseRulePanelAndCommit(BOOL commit);
static NSArray<NSString *> *FCTextsOf(UIView *root);
static BOOL FCRuleMatchesText(NSString *rule, NSString *text);
static CGRect FCDefaultBadgeFrame(void);
static void FCShowPickMark(CGRect screenRect, NSString *text);
static void FCPickModeEnter(void);
static void FCPickModeExit(void);
static BOOL gFCPickConfirming = NO;
static void FCShowDiagnose(void);   // v14：页面结构诊断面板
static void FCAppendDiagText(NSString *s);
static UIView *FCCardShellForHide(UIView *hit);   // v25：隐藏时找整块卡片外壳
static UIView *FCCardContainerFrom(UIView *hit, BOOL allowWideMatch);  // v73：最小完整广告窗口/卡片查找
static UIWindow *FCPickWindowAtPoint(CGPoint screenP);                // v73：按 iOS 窗口层级找最上层业务窗口
static UIView *FCHitViewInWindow(UIWindow *w, CGPoint screenP);       // v73：UIKit hitTest 同序的逆序命中
static UIView *FCHitRecursive(UIView *v, UIWindow *window, CGPoint windowPoint, NSUInteger depth);
static BOOL FCEnclosingRowIsOverreach(UIView *card, UIView *rowItem);  // v73：防点选扩张误杀
static NSString *FCShortClassName(NSString *c);  // v73：前置声明，供危险 path: 规则判定使用
static void FCRemoveEmptyShellIfNeeded(UIView *removedFrom, NSString *rule);  // v26：空壳父容器清理
static void FCZeroSourceRoot(UIView *root, NSString *tpl);   // v34：源头模板压0
static void FCZeroSourceRootIfBlocked(UIView *v);            // v34：扫描阶段判定+压0
static void FCPruneSourceZeros(void);   // v34：源头压0复用自愈
static void FCZeroBlockedCellShell(UIView *root);            // v37：源头拦截/压0 root → 塌陷外层空壳 cell
static void FCPruneBlockedCellShells(void);                  // v37：外壳 cell 压0复用自愈
static void FCZeroRotorCellIfEmpty(UIView *cell);            // v38：满宽矮轮播空壳 cell → 压0（不依赖源头痕迹）
static void FCPruneRotorCells(void);                         // v38：轮播空壳自愈——内部出现正常文字即还原
static void FCZeroDXHeightSpec(UIView *root);                 // v40：把被拦 root 的 DX 高度规格置0（真减高度）
static void FCRestoreDXHeightSpec(UIView *root);              // v76：恢复被置0的 DX 高度规格
static void FCEnqueueRelayout(UIView *v);                     // v41：重排只入队（弱引用），绝不在 cell 配置期同步重排
static void FCPerformPendingRelayout(void);                   // v41：扫描 tick 里统一执行入队的重排
static NSUInteger FCCellLiveTextCount(UIView *v, int depth);  // v45：前向声明（压0 目标升级到整行时要用）
static void FCMarkRowZero(UIView *cell);                      // v45：把所在表格行登记为高度 0（Deep 才有实现）
static void FCPruneRowMarks(void);                            // v45：每轮校验行号归属，防止压错正常行
static void FCUnmarkRowZero(UIView *cell);                     // v46：撤销行高归零登记（规则被删/记录还原时）
static void FCResetAllRowMarks(void);                         // v76：一键恢复时清空所有行高/集合项归零登记
static void FCMarkCollectionItem(UIView *cell);                // v49：集合视图 cell 登记（Deep 才有实现）
static NSString *FCTemplateNameOfView(UIView *v);              // v50：pos 规则自动升级 tpl 要用（定义在后面）

#pragma mark - H5 脚本模板

static NSString * const FCJSAdCardsTemplate =
@"(function(){var W=window;W.__fcadUserRules=%@;W.__fcadBuiltin=%@;W.__fcadExceptions=%@;"
// v13：版本号——规则/词表热更新时必须重建 sweep（闭包里的 K 是旧词表，幂等 return 会让它永不更新）
// v77：57→77，确保已加载旧注入脚本的页面重装例外白名单逻辑
"if(W.__fcadLoaded&&W.__fcadVer===77){if(W.__fcadSweep){W.__fcadSweep();}return;}"
"W.__fcadLoaded=1;W.__fcadVer=77;W.__fcadHits=0;W.__fcadHidden=W.__fcadHidden||[];"
"var K=W.__fcadBuiltin||[];"
"function keys(e){var a=[];function add(s){if(s&&(''+s).length>=2&&a.indexOf(''+s)<0)a.push(''+s);}"
"add((e.innerText||e.textContent||'').trim());"
"if(e.getAttribute){add(e.getAttribute('alt'));add(e.getAttribute('aria-label'));"
"if(e.id)add('#'+e.id);"
"var c=e.className&&(''+e.className).trim().split(/\\s+/)[0];if(c)add('.'+c);"
"var src=e.getAttribute('src')||e.getAttribute('data-src');"
"if(src){var m=src.split('/').pop().split('?')[0];"
"if(m&&m.length>=4&&/\\.(png|jpg|jpeg|gif|webp)/i.test(m))add('img:'+m);}"
// v14：CSS 背景图（很多运营位用 background-image，img 标签抓不到）
"var bg=e.style&&e.style.backgroundImage?e.style.backgroundImage:'';"
"var bm=bg.match(/url\\(['\"]?([^'\")]+)/i);"
"if(bm){var bn=bm[1].split('/').pop().split('?')[0];if(bn&&bn.length>=4)add('img:'+bn);}}"
"return a;}"
// v77：uBlock 式 @@ 例外——原生与 H5 同语义，命中例外即保留元素，优先于内置词表与正向规则
"function exempt(e,t,ks){var E=W.__fcadExceptions||[];for(var i=0;i<E.length;i++){var a=E[i];if(!a)continue;"
"if(a.charAt(0)==='#'){if(e.id&&e.id===a.slice(1))return true;continue;}"
"if(a.charAt(0)==='.'){if(e.className&&(''+e.className).split(/\\s+/).indexOf(a.slice(1))>=0)return true;continue;}"
"if(a.indexOf('img:')===0){var s=(e.getAttribute('src')||'')+' '+(e.getAttribute('data-src')||'');"
"if(s.indexOf(a.slice(4))>=0)return true;continue;}"
"if(a.indexOf('sel:')===0){var q=a.slice(4);try{if(e.matches&&e.matches(q))return true;"
"if(e.querySelector&&e.querySelector(q))return true;}catch(ex){}continue;}"
"if(a.indexOf('pos:')===0)continue;"
"if(t&&t.indexOf(a)>=0)return true;"
"for(var j=0;j<ks.length;j++){if(ks[j].indexOf(a)>=0)return true;}}"
"return false;}"
"function hit(e){"
"if(!e||e.nodeType!==1)return false;"
"var t=(e.innerText||e.textContent||'').trim();if(t.length>160)return false;"
"var ks=keys(e);if(exempt(e,t,ks))return false;"
"var A=K.concat(W.__fcadUserRules||[]);"
"for(var i=0;i<A.length;i++){var a=A[i];if(!a)continue;"
"if(a.charAt(0)==='#'){if(e.id&&e.id===a.slice(1))return true;continue;}"
"if(a.charAt(0)==='.'){if(e.className&&(''+e.className).split(/\\s+/).indexOf(a.slice(1))>=0)return true;continue;}"
"if(a.indexOf('img:')===0){var s=(e.getAttribute('src')||'')+' '+(e.getAttribute('data-src')||'');"
"if(s.indexOf(a.slice(4))>=0)return true;continue;}"
// v13：sel: 精确 CSS 选择器路径——图片型运营位无文字，靠结构指纹命中
"if(a.indexOf('sel:')===0){var q=a.slice(4);try{if(e.matches&&e.matches(q))return true;"
"if(e.querySelector&&e.querySelector(q))return true;}catch(ex){}continue;}"
"if(a.charAt(0)==='*'){var g=a.slice(1);if(g&&(t.indexOf(g)>=0))return true;"
"for(var z=0;z<ks.length;z++){if(ks[z].indexOf(g)>=0)return true;}continue;}"
"if(t&&t.indexOf(a)>=0)return true;"
"for(var j=0;j<ks.length;j++){if(ks[j].indexOf(a)>=0)return true;}}"
"return false;}"
"var H=W.__fcadHidden;"
"function hide(e){if(!e||e.nodeType!==1)return;if(!e.__fcadHiddenByUs){e.__fcadOrigDisplay=e.style.getPropertyValue('display');e.__fcadOrigPriority=e.style.getPropertyPriority('display');e.__fcadHiddenByUs=1;H.push(e);}e.style.setProperty('display','none','important');}"
"function restore(e){if(!e||!e.__fcadHiddenByUs)return;if(e.__fcadOrigDisplay){e.style.setProperty('display',e.__fcadOrigDisplay,e.__fcadOrigPriority||'');}else{e.style.removeProperty('display');}e.__fcadHiddenByUs=0;}"
"W.__fcadHide=hide;W.__fcadRestore=restore;"
"function sweep(){var i;"
// v57：先撤销不再命中当前规则的隐藏节点——删规则/清规则后页面自动恢复
"for(i=H.length-1;i>=0;i--){var h=H[i];if(!h||!h.isConnected){H.splice(i,1);continue;}if(!hit(h)){restore(h);H.splice(i,1);}}"
"var all=document.querySelectorAll('div,li,a,section,article,img,span');"
"for(i=0;i<all.length;i++){var e=all[i];if(!e||e.__fcadHiddenByUs)continue;"
"if(!hit(e))continue;"
"var t=e;for(var k=0;k<2;k++){var p=t.parentElement;if(!p||p===document.body)break;"
"var pr=p.getBoundingClientRect();var tr=t.getBoundingClientRect();"
"if(tr.height>0&&pr.height<=tr.height*1.6&&pr.width<=window.innerWidth*0.96){t=p;}else{break;}}"
"var r=t.getBoundingClientRect();if(r.height>window.innerHeight*0.6){continue;}"
"hide(t);}"
"var n=0;for(i=0;i<H.length;i++){if(H[i]&&H[i].isConnected)n++;}W.__fcadHits=n;}"
"W.__fcadSweep=sweep;sweep();"
"if(document.documentElement&&!W.__fcadOb){var tm=0;W.__fcadOb=new MutationObserver(function(){if(tm)return;tm=setTimeout(function(){tm=0;sweep();},120);});"
"W.__fcadOb.observe(document.documentElement,{childList:true,subtree:true});}})();";

static NSString * const FCPickJSFmt =
@"(function(){var X=%f,Y=%f;var e=document.elementFromPoint(X,Y);"
"function vis(el){if(!el||el===document.body||el===document.documentElement)return false;"
"var r=el.getBoundingClientRect();return r.width>8&&r.height>8;}"
// v19：命中 body/空白时，在触点周围小范围偏移再试，抓真正的最上层元素
"if(!vis(e)){var O=[[6,0],[-6,0],[0,6],[0,-6],[16,10],[-16,10],[16,-10],[-16,-10],[0,20],[0,-20]];"
"for(var i=0;i<O.length;i++){var q=document.elementFromPoint(X+O[i][0],Y+O[i][1]);"
"if(vis(q)){e=q;break;}}}"
"if(!vis(e))return 'MISS';"
// v19：从命中元素向上找「可隐藏的卡片容器」——限制不越过 body，且高度不超 85% 视口
"var t=e;for(var k=0;k<3;k++){var p=t.parentElement;if(!p||p===document.body||p===document.documentElement)break;"
"var pr=p.getBoundingClientRect(),tr=t.getBoundingClientRect();"
"if(tr.height>0&&pr.height<=tr.height*1.8&&pr.width<=window.innerWidth*0.97&&pr.height<=window.innerHeight*0.85){t=p;}else{break;}}"
"var r=t.getBoundingClientRect();"
// v19：容器过大时不用整块，退回用命中元素本身（更精准，避免隐藏整个版块）
"if(r.height>window.innerHeight*0.85||r.width>window.innerWidth*0.99){t=e;r=t.getBoundingClientRect();"
"if(r.height>window.innerHeight*0.85)return 'TOOBIG';}"
"var out=[];function add(s){if(s&&(''+s).length>=1&&out.indexOf(''+s)<0)out.push(''+s);}"
"add((t.innerText||t.textContent||'').trim());"
"add((e.innerText||e.textContent||'').trim());"
"if(t.getAttribute){add(t.getAttribute('alt'));add(t.getAttribute('aria-label'));"
"if(t.id)add('#'+t.id);"
"var c=t.className&&(''+t.className).trim().split(/\\s+/)[0];if(c)add('.'+c);"
"var src=t.getAttribute('src')||t.getAttribute('data-src')||e.getAttribute('src');"
"if(src){var m=src.split('/').pop().split('?')[0];"
"if(m&&m.length>=4&&/\\.(png|jpg|jpeg|gif|webp)/i.test(m))add('img:'+m);}}"
// v13：CSS 结构指纹——图片型运营位靠路径记住
"function cssel(el){var a=[];var p=el;for(var d=0;d<5&&p&&p.tagName&&p.tagName!=='BODY';d++){"
"var s=p.tagName.toLowerCase();"
"if(p.id){s+='#'+p.id;a.unshift(s);break;}"
"var cl=p.className&&(''+p.className).trim().split(/\\s+/)[0];if(cl)s+='.'+cl;"
"var par=p.parentElement,ix=1;if(par){var sib=par.children;for(var z=0;z<sib.length;z++){"
"if(sib[z]===p)break;if(sib[z].tagName===p.tagName)ix++;}}"
"if(ix>1)s+=':nth-of-type('+ix+')';a.unshift(s);p=p.parentElement;}"
"return a.join(' > ');}"
"var sel=cssel(t);if(sel&&sel.length>2)add('sel:'+sel);"
"if(window.__fcadHide){window.__fcadHide(t);}else{t.style.setProperty('display','none','important');t.__fcadDone=1;}"
"return Math.round(r.left)+','+Math.round(r.top)+','+Math.round(r.width)+','+Math.round(r.height)+'|'+out.join('|');})();";

#pragma mark - 用户规则持久化

static NSString * const FCUserRulesKey = @"FCAdBlockUserRules_v3";  // 保留 key，延续已存规则
static NSString * const FCRuleMetaKey  = @"FCAdBlockRuleMeta_v1";

// v73：规则添加时间元数据（规则串 → 时间戳）。规则数组本身仍按添加顺序追加，
// 元数据只负责显示与排序；旧版本规则没有时间时显示「历史规则」，不伪造时间。
static NSString *FCRuleMetaFilePath(void) {
    NSString *dir = NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES).firstObject;
    return [dir stringByAppendingPathComponent:@"fcadblock_rule_meta.plist"];
}

static NSMutableDictionary<NSString *, NSNumber *> *FCRuleMeta(void) {
    NSDictionary *d = [[NSUserDefaults standardUserDefaults] dictionaryForKey:FCRuleMetaKey];
    if (![d isKindOfClass:[NSDictionary class]] || !d.count) {
        d = [NSDictionary dictionaryWithContentsOfFile:FCRuleMetaFilePath()];
    }
    return [NSMutableDictionary dictionaryWithDictionary:
            ([d isKindOfClass:[NSDictionary class]] ? d : @{})];
}

static void FCSetRuleMeta(NSDictionary<NSString *, NSNumber *> *meta) {
    NSMutableDictionary *clean = [NSMutableDictionary dictionary];
    for (id k in meta) {
        if (![k isKindOfClass:[NSString class]]) continue;
        id v = meta[k];
        if (![v isKindOfClass:[NSNumber class]]) continue;
        if ([v doubleValue] <= 0) continue;
        clean[k] = v;
    }
    [[NSUserDefaults standardUserDefaults] setObject:clean forKey:FCRuleMetaKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
    [clean writeToFile:FCRuleMetaFilePath() atomically:YES];
}

static void FCPruneRuleMeta(NSArray<NSString *> *rules) {
    NSMutableDictionary *meta = FCRuleMeta();
    if (!meta.count) return;
    NSSet *set = [NSSet setWithArray:rules ?: @[]];
    BOOL changed = NO;
    for (NSString *k in [meta.allKeys copy]) {
        if (![set containsObject:k]) {
            [meta removeObjectForKey:k];
            changed = YES;
        }
    }
    if (changed) FCSetRuleMeta(meta);
}

static NSDate *FCRuleAddedDate(NSString *rule) {
    if (!rule.length) return nil;
    NSNumber *n = FCRuleMeta()[rule];
    double ts = [n isKindOfClass:[NSNumber class]] ? n.doubleValue : 0;
    return ts > 0 ? [NSDate dateWithTimeIntervalSince1970:ts] : nil;
}

static void FCRecordRuleAddedDate(NSString *rule, NSDate *date) {
    if (!rule.length || !date) return;
    NSMutableDictionary *meta = FCRuleMeta();
    if (!meta[rule]) {
        meta[rule] = @(date.timeIntervalSince1970);
        FCSetRuleMeta(meta);
    }
}

// v10：规则双保险文件——注入环境下 NSUserDefaults 可能被宿主清理/迁移，额外落盘一份
static NSString *FCRulesFilePath(void) {
    NSString *dir = NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES).firstObject;
    return [dir stringByAppendingPathComponent:@"fcadblock_rules.plist"];
}

// v7：系统通用类黑名单——这些类作规则会命中整页控件，造成「页面被吃掉」
static BOOL FCRuleIsRestricted(NSString *rule) {
    if ([rule hasPrefix:@"@@"]) return NO;
    if ([rule hasPrefix:@"pos:"] || [rule hasPrefix:@"sel:"] || [rule hasPrefix:@"img:"] ||
        [rule hasPrefix:@"#"] || [rule hasPrefix:@"."]) return NO;
    NSUInteger len = rule.length;
    if (len >= 2 && len <= 4) {
        BOOL allCN = YES;
        for (NSUInteger i = 0; i < len; i++) {
            unichar c = [rule characterAtIndex:i];
            if (c < 0x4e00 || c > 0x9fff) { allCN = NO; break; }
        }
        if (allCN) return YES;
    }
    return NO;
}

static BOOL FCIsUnsafeClassRule(NSString *rule) {
    if (rule.length < 2) return YES;
    // v57：cls: 前缀也要校验实际类名——旧实现直接放行，cls:UILabel / cls:UIView
    // 这类会隐藏整页控件的规则可以绕过检查。
    if ([rule hasPrefix:@"cls:"]) {
        NSString *name = [rule substringFromIndex:4];
        if (name.length < 2) return YES;
        if ([name hasPrefix:@"UI"] || [name hasPrefix:@"NS"] || [name hasPrefix:@"_UI"]) return YES;
        static NSSet<NSString *> *generic = nil;
        static dispatch_once_t once;
        dispatch_once(&once, ^{ generic = [NSSet setWithArray:@[
            @"Cell", @"View", @"Label", @"Image", @"Button", @"Stack",
            @"Content", @"Container", @"Wrapper", @"Control", @"Window",
            @"DXRootView",
        ]]; });
        if ([generic containsObject:name]) return YES;
        return NO;
    }
    // v24：全屏 pos 规则判危险——真机残留 pos:0,0,1,1 曾导致点中根容器→整页黑屏。
    // 覆盖 ≥90% 屏宽的 pos 规则毫无去广告价值（不可能有广告占满整屏），一律拒绝+自愈清除。
    if ([rule hasPrefix:@"pos:"]) {
        NSArray *p = [[rule substringFromIndex:4] componentsSeparatedByString:@","];
        if (p.count == 4 && [p[2] doubleValue] >= 0.90 && [p[3] doubleValue] >= 0.90) return YES;
        return NO;
    }
    if ([rule hasPrefix:@"#"] || [rule hasPrefix:@"."] || [rule hasPrefix:@"img:"] ||
        [rule hasPrefix:@"sel:"] ||
        [rule hasPrefix:@"path:"]) {            // v73：结构指纹末段是通用控件时必须拒绝
        if ([rule hasPrefix:@"path:"]) {
            NSArray *segs = [[rule substringFromIndex:5] componentsSeparatedByString:@">"];
            NSString *last = FCShortClassName(segs.lastObject);
            if ([last isEqualToString:@"UIView"] || [last isEqualToString:@"UILabel"] ||
                [last isEqualToString:@"UIImageView"] || [last isEqualToString:@"UIButton"] ||
                [last isEqualToString:@"DXRootView"]) return YES;
        }
        return NO;
    }
    if ([rule isEqualToString:@"DXRootView"] || [rule isEqualToString:@"UIView"]) return YES;
    // 只把「首字母大写、纯字母」的串当作 class 规则来检查
    unichar h = [rule characterAtIndex:0];
    if (!(h >= 'A' && h <= 'Z')) return NO;
    BOOL allLetter = YES;
    for (NSUInteger i = 0; i < rule.length; i++) {
        unichar c = [rule characterAtIndex:i];
        if (!((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z'))) { allLetter = NO; break; }
    }
    if (!allLetter) return NO;
    static NSArray *unsafe = nil; static dispatch_once_t once;
    dispatch_once(&once, ^{
        unsafe = @[@"UIView",@"UILabel",@"UIImageView",@"UIButton",@"UIControl",@"UICollectionViewCell",
                   @"UITableViewCell",@"UICollectionView",@"UITableView",@"UIStackView",@"UIScrollView",
                   @"UITextField",@"UITextView",@"UIViewController",@"UIAlertController",@"UIWindow",
                   @"Cell",@"View",@"Label",@"Image",@"Button",@"Stack",@"Content",@"Container",@"Wrapper"];
    });
    for (NSString *u in unsafe)
        if ([rule rangeOfString:u options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    // 系统 UI/NS 前缀一律不放行
    if ([rule hasPrefix:@"UI"] || [rule hasPrefix:@"NS"]) return YES;
    return NO;
}

// v48：规则自愈——清掉「满宽且超过 1/3 屏」的 pos 规则。
// 真机 v47 证据：连点几下攒出 pos:0,0.690,1,0.827（占屏 82.7%）、pos:0,0,1,0.399（40%），
// 这类规则一命中就是大半页消失/大半页留白，而且会连带把几十个同类节点一起压
// （压0记录冲到 1428 条、累计重压 8738 次，「压」的数字于是一直涨）。
// 判定口径与「大块免压」一致：满宽 + 高度超过 35% 屏 = 页面板块，不可能是运营位广告。
static void FCSanitizeUserRules(void) {
    NSArray *rules = FCUserRules();
    if (!rules.count) return;
    NSMutableArray *keep = [NSMutableArray array];
    NSUInteger dropped = 0;
    for (NSString *r in rules) {
        BOOL bad = NO;
        if ([r hasPrefix:@"pos:"]) {
            NSArray *p = [[r substringFromIndex:4] componentsSeparatedByString:@","];
            if (p.count == 4) {
                CGFloat w = [p[2] doubleValue], h = [p[3] doubleValue];
                CGFloat y = [p[1] doubleValue];
                // v74：满宽运营位（430x142）是正常可点选广告，不能仅因满宽就清掉；
                // 搜索条由 FCRectContainsSearchField 内容保护兜底，这里只清超大块。
                if (h > 0.45 || y + h > 1.05) bad = YES;
            }
        }
        // v77：tpl:/path:/cls: 是规则系统的正式能力（写入口、匹配层、面板、README 均支持），
        // 自愈不得整类清除；只按 FCIsUnsafeClassRule 精确剔除通用控件类名，避免误删业务指纹。
        if (!bad && ![r hasPrefix:@"@@"] &&
            (FCIsUnsafeClassRule(r) || FCRuleIsRestricted(r))) bad = YES;
        if (bad) { dropped++; continue; }
        if ([keep containsObject:r]) { dropped++; continue; }
        [keep addObject:r];
    }
    if (dropped) {
        FCSetUserRules(keep);
        FCLog(@"规则自愈：清掉 %lu 条「过大/通用类/短词/重复」的规则，剩 %lu 条",
              (unsigned long)dropped, (unsigned long)keep.count);
    }
}

static NSArray<NSString *> *FCUserRules(void) {
    NSArray *a = [[NSUserDefaults standardUserDefaults] arrayForKey:FCUserRulesKey];
    if (a.count) return a;                                                    // NSUserDefaults 优先
    NSArray *file = [NSArray arrayWithContentsOfFile:FCRulesFilePath()];      // v10：兜底读文件
    if (file.count) {
        [[NSUserDefaults standardUserDefaults] setObject:file forKey:FCUserRulesKey];  // 回填
        return file;
    }
    return @[];
}

// v73：按添加时间升序（旧规则在前，同时间按原数组顺序）。规则面板按此顺序展示。
static NSArray<NSString *> *FCUserRulesSorted(void) {
    NSArray<NSString *> *rules = FCUserRules();
    if (rules.count < 2) return rules;
    NSDictionary<NSString *, NSNumber *> *meta = FCRuleMeta();
    NSMutableArray<NSDictionary *> *items = [NSMutableArray arrayWithCapacity:rules.count];
    [rules enumerateObjectsUsingBlock:^(NSString *r, NSUInteger idx, BOOL *stop) {
        double ts = [meta[r] doubleValue];
        [items addObject:@{ @"rule": r, @"ts": @(ts), @"idx": @(idx) }];
    }];
    [items sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        double ta = [a[@"ts"] doubleValue], tb = [b[@"ts"] doubleValue];
        if (ta < tb) return NSOrderedAscending;
        if (ta > tb) return NSOrderedDescending;
        NSUInteger ia = [a[@"idx"] unsignedIntegerValue], ib = [b[@"idx"] unsignedIntegerValue];
        if (ia < ib) return NSOrderedAscending;
        if (ia > ib) return NSOrderedDescending;
        return NSOrderedSame;
    }];
    NSMutableArray<NSString *> *out = [NSMutableArray arrayWithCapacity:items.count];
    for (NSDictionary *d in items) [out addObject:d[@"rule"]];
    return out;
}

// v7：启动自愈——把历史存下来的危险 class 规则剔除，避免老规则继续误伤
static void FCSanitizeRulesOnce(void) {
    FCSanitizeUserRules();
}

static BOOL FCRuleIsJunk(NSString *rule);

static void FCSetUserRules(NSArray *rules) {
    NSMutableArray *clean = [NSMutableArray array];
    for (NSString *s in rules) {
        NSString *v = FCJSSafe(s);
        if (v.length < 2) continue;
        // v73：@@ 例外白名单允许从规则面板保存；其余写入路径保持危险/垃圾/短词校验。
        if (![v hasPrefix:@"@@"] &&
            (FCIsUnsafeClassRule(v) || FCRuleIsJunk(v) || FCRuleIsRestricted(v))) continue;
        if (![clean containsObject:v]) [clean addObject:v];
    }
    [[NSUserDefaults standardUserDefaults] setObject:clean forKey:FCUserRulesKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
    // v10：双保险写文件（原子写），NSUserDefaults 被清时仍能恢复
    [clean writeToFile:FCRulesFilePath() atomically:YES];
    FCPruneRuleMeta(clean);   // v73：删规则时同步清理时间元数据
}

static NSString *FCJSSafe(NSString *s) {
    s = [s stringByReplacingOccurrencesOfString:@"'" withString:@""];
    s = [s stringByReplacingOccurrencesOfString:@"\\" withString:@""];
    s = [s stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
    s = [s stringByReplacingOccurrencesOfString:@"\r" withString:@" "];
    s = [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    // v13：指纹规则（sel: CSS 路径 / pos: 坐标）必须完整保留，截断就失效；改用更长上限
    NSUInteger cap = ([s hasPrefix:@"sel:"] || [s hasPrefix:@"pos:"] ||
                      [s hasPrefix:@"cls:"] || [s hasPrefix:@"img:"] ||
                      [s hasPrefix:@"path:"] ||                     // v52：结构指纹两段类名
                      [s hasPrefix:@"tpl:"]) ? 160 : 40;   // v29：tpl: 模板名必须完整保留
    if (s.length > cap) s = [s substringToIndex:cap];
    return s;
}

// v43：规则质量门槛——拦掉「点选误触」产生的垃圾规则。
// 真机实证：v42 点选把 9 条规则存进了这批垃圾——
//   「猜你喜欢,已选中」（tab 标题 + 状态词被拼成一串，命中只会误伤容器）
//   「待使用」「返回顶部」（按钮状态词，隐藏了也没意义）
// 这类规则既拦不到广告，又可能命中含相同字串的正常容器，必须在入口拦住。
static BOOL FCRuleIsJunk(NSString *rule) {
    if (rule.length < 2) return YES;
    BOOL fingerprint = [rule hasPrefix:@"tpl:"] || [rule hasPrefix:@"cls:"] ||
                       [rule hasPrefix:@"pos:"] || [rule hasPrefix:@"sel:"] ||
                       [rule hasPrefix:@"img:"] || [rule hasPrefix:@"path:"];   // v52
    if (fingerprint) return NO;                       // 指纹类规则不参与文字门槛
    // 复合串：点选时多个 label 的文本被拼在一起，一定不是单个广告标题
    NSCharacterSet *sep = [NSCharacterSet characterSetWithCharactersInString:@"，,、;；|｜/／"];
    if ([rule rangeOfCharacterFromSet:sep].location != NSNotFound) return YES;
    static NSArray<NSString *> *junkWords = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        junkWords = @[@"待使用", @"去使用", @"已选中", @"返回顶部", @"更多", @"全部",
                      @"设置", @"消息", @"客服", @"立即领取", @"查看更多", @"展开", @"收起"];
    });
    return [junkWords containsObject:rule];
}

// v77：返回是否真正写入，供点选确认层按实际结果提示（避免拒绝/重复时误报已记住）
static BOOL FCAddUserRule(NSString *raw) {
    NSString *rule = FCJSSafe(raw);
    if (rule.length < 2) return NO;
    // v73：@@ 例外白名单（uBlock 模型）——不按危险/垃圾规则过滤，原样保存。
    if (![rule hasPrefix:@"@@"]) {
        if (FCIsUnsafeClassRule(rule)) { FCLog(@"拒绝危险 class 规则：%@", rule); return NO; }   // v7
        if (FCRuleIsRestricted(rule)) { FCLog(@"拒绝短中文规则：%@", rule); return NO; }         // v73
        // v43：入口拦垃圾规则（误点产生的复合串/状态词），避免越点越乱
        if (FCRuleIsJunk(rule)) { FCLog(@"拒绝垃圾规则（误点产物）：%@", rule); return NO; }
    }
    NSMutableArray *a = [NSMutableArray arrayWithArray:FCUserRules()];
    BOOL isFingerprint = [rule hasPrefix:@"@@"] || [rule hasPrefix:@"sel:"] || [rule hasPrefix:@"cls:"] ||
                         [rule hasPrefix:@"pos:"] || [rule hasPrefix:@"img:"] ||
                         [rule hasPrefix:@"path:"] ||                // v52：结构指纹精确去重
                         [rule hasPrefix:@"tpl:"] ||                 // v29：模板指纹精确去重
                         [rule hasPrefix:@"#"] || [rule hasPrefix:@"."];
    for (NSString *exist in a) {
        // v13：指纹类规则（不同位置/选择器只是数字或路径不同）必须精确去重，包含判断会误杀
        if (isFingerprint) { if ([exist isEqualToString:rule]) return NO; }
        else if ([exist rangeOfString:rule].location != NSNotFound ||
                 [rule rangeOfString:exist].location != NSNotFound) return NO;
    }
    [a addObject:rule];
    if (a.count > 12) [a removeObjectsInRange:NSMakeRange(0, a.count - 12)];
    FCSetUserRules(a);
    FCRecordRuleAddedDate(rule, [NSDate date]);   // v73：记录添加时间
    FCLog(@"记录规则：%@", rule);
    return YES;
}

static NSString *FCBuildInjectionJS(void) {
    NSMutableString *rjs = [NSMutableString stringWithString:@"["];
    NSMutableString *ejs = [NSMutableString stringWithString:@"["];
    // v77：@@ 例外不得进入正向规则表，单独注入 W.__fcadExceptions
    for (NSString *s in FCUserRules()) {
        NSString *safe = FCJSSafe(s);
        if ([safe hasPrefix:@"@@"]) {
            NSString *body = [safe substringFromIndex:2];
            if (body.length >= 2) [ejs appendFormat:@"'%@',", body];
        } else {
            [rjs appendFormat:@"'%@',", safe];
        }
    }
    [rjs appendString:@"]"];
    [ejs appendString:@"]"];
    // v57：内置词表按 App 隔离——只有对应规则包才注入，其它 App 传空数组
    NSMutableString *bjs = [NSMutableString stringWithString:@"["];
    if (FCBuiltinEnabled()) {
        for (NSString *s in FCBuiltinAdKeys()) [bjs appendFormat:@"'%@',", FCJSSafe(s)];
    }
    [bjs appendString:@"]"];
    return [NSString stringWithFormat:FCJSAdCardsTemplate, rjs, bjs, ejs];
}

#pragma mark - 运行计数

static NSUInteger gFCWindows = 0, gFCEvidences = 0, gFCSplashHits = 0, gFCPopupHits = 0;
static NSHashTable *gFCOverlayHidden = nil;   // v60：自动关闭时隐藏的浮层（暂停/点选时恢复）
static NSUInteger gFCOpEvidence = 0, gFCWebViewFound = 0, gFCH5Hits = 0;
static NSUInteger gFCNativeHits = 0;
static NSUInteger gFCBuiltinHits = 0;   // v11：内置运营广告规则命中数（区别于用户点选规则）
static NSUInteger gFCBuiltinBlocked = 0; // v12：内置命中但被尺寸闸门拦下的次数（诊断用）

#pragma mark - 双向规则匹配（v5 修复返回失效核心）

static BOOL FCRuleMatchesText(NSString *rule, NSString *text) {
    if (rule.length < 3 || text.length < 2) return NO;   // 短规则/空文案不匹配，防误伤
    if ([text rangeOfString:rule].location != NSNotFound) return YES;       // 文案含完整规则
    if (text.length >= 3 && [rule rangeOfString:text].location != NSNotFound) return YES;  // 规则含文案（重建后文案变短）
    return NO;
}

// v13：原生元素指纹——cls:类名（精确）+ pos:x,y,w,h 屏幕比例（容差 3%）。图片型运营位无文字也能记住
static BOOL FCRuleMatchesFingerprint(NSString *rule, NSString *cls, CGRect rect, CGFloat sw, CGFloat sh) {
    if ([rule hasPrefix:@"cls:"]) {
        NSString *want = [rule substringFromIndex:4];
        return want.length >= 4 && [want isEqualToString:cls];   // v7 教训：class 必须精确相等
    }
    if ([rule hasPrefix:@"pos:"]) {
        NSArray *p = [[rule substringFromIndex:4] componentsSeparatedByString:@","];
        if (p.count != 4) return NO;
        CGFloat x = [p[0] doubleValue] * sw, y = [p[1] doubleValue] * sh;
        CGFloat w = [p[2] doubleValue] * sw, h = [p[3] doubleValue] * sh;
        CGFloat tx = 7, ty = 14;   // 容差 pt（top bar 高度浮动）
        return fabs(rect.origin.x - x) <= tx && fabs(rect.origin.y - y) <= ty &&
               fabs(rect.size.width - w) <= 20 && fabs(rect.size.height - h) <= 20;
    }
    return NO;
}

// ===== v52：path: 结构指纹（「不按一个 App 的框架写死」的核心一环）=====
// 格式：path:容器类>…>目标类（2~4 段，> 分隔；类名只取最后一段，忽略 HiveConsumer./Ali 之类的模块前缀）。
// 为什么需要它：
//   · cls: 太粗——同类的所有实例一起隐藏，点一个广告可能藏掉整屏同类；
//   · txt: 文案会变——服务端改一个字就失效；
//   · pos: 坐标会漂——一滚动/换机型就错位。
//   「这块卡片位于什么容器里 + 它自己是什么类」是三者之外更稳的一维，
//   同一个 App 的多个版本、甚至同架构的别的 App 都常常对得上。
// 匹配规则：最后一段必须等于当前 view 的类名；其余段按顺序在祖先链里找（允许跳过中间层），
//   限 8 层、不许回退——容得住层级微调，又不会乱认亲戚。
static NSString *FCShortClassName(NSString *c) {
    if (!c.length) return @"";
    NSRange dot = [c rangeOfString:@"." options:NSBackwardsSearch];
    return dot.location == NSNotFound ? c : [c substringFromIndex:dot.location + 1];
}

// 生成：从 v 往上找最近的「表格行/集合项」祖先，拼成 path:行类>自身类。
// v52：若 v 自己就是行/项（点选常被升级到整行），改用「父容器类 > 自身类」。
// 不在列表里就不生成（那种场景 pos:/cls: 已经够用，硬造 path 只会误伤）。
static NSString *FCPathRuleForView(UIView *v) {
    if (!v) return nil;
    NSString *selfCls = FCShortClassName(NSStringFromClass([v class]));
    if (selfCls.length < 4) return nil;
    BOOL selfIsRow = [v isKindOfClass:[UITableViewCell class]] ||
                     [v isKindOfClass:[UICollectionViewCell class]];
    if (selfIsRow) {
        UIView *p = v.superview;
        if (!p) return nil;
        NSString *pc = FCShortClassName(NSStringFromClass([p class]));
        if (pc.length < 4) return nil;
        return [NSString stringWithFormat:@"path:%@>%@", pc, selfCls];
    }
    UIView *cur = v.superview; int g = 0;
    while (cur && g++ < 8) {
        BOOL isRow = [cur isKindOfClass:[UITableViewCell class]] ||
                     [cur isKindOfClass:[UICollectionViewCell class]];
        if (isRow) {
            NSString *c = FCShortClassName(NSStringFromClass([cur class]));
            if (c.length >= 4) return [NSString stringWithFormat:@"path:%@>%@", c, selfCls];
            break;
        }
        cur = cur.superview;
    }
    return nil;
}

static BOOL FCViewMatchesPathRule(UIView *v, NSString *rule) {
    if (!v || ![rule hasPrefix:@"path:"]) return NO;
    NSArray *segs = [[rule substringFromIndex:5] componentsSeparatedByString:@">"];
    if (segs.count < 2 || segs.count > 4) return NO;
    if (![(NSString *)segs.lastObject isEqualToString:
          FCShortClassName(NSStringFromClass([v class]))]) return NO;
    NSUInteger want = segs.count - 1;          // 还需匹配掉的祖先段数
    UIView *cur = v.superview; int g = 0;
    while (cur && g++ < 8 && want > 0) {
        NSString *c = FCShortClassName(NSStringFromClass([cur class]));
        if ([c isEqualToString:segs[want - 1]]) want--;
        cur = cur.superview;
    }
    return want == 0;
}

#pragma mark - v17：通用广告类型体系（丰巢真机实证 + 淘宝 10.56.10 静态实证）

// v17：插件标注的常见广告类型。目标是持续补充、跨 App 通用。
typedef NS_ENUM(NSUInteger, FCAdType) {
    FCAdTypeUnknown = 0,
    FCAdTypeSplash,        // 开屏广告
    FCAdTypeReward,        // 激励视频
    FCAdTypeInterstitial,  // 插屏广告
    FCAdTypeBanner,        // 横幅广告
    FCAdTypeFeed,          // 信息流广告
    FCAdTypeOperation,     // 原生运营位（服务端下发卡片）
    FCAdTypeAlliance,      // 联盟 / 广告 SDK
};

static NSString *FCAdTypeName(FCAdType t) {
    switch (t) {
        case FCAdTypeSplash:       return @"开屏";
        case FCAdTypeReward:       return @"激励";
        case FCAdTypeInterstitial: return @"插屏";
        case FCAdTypeBanner:       return @"横幅";
        case FCAdTypeFeed:         return @"信息流";
        case FCAdTypeOperation:    return @"运营位";
        case FCAdTypeAlliance:     return @"联盟";
        default:                   return @"其他";
    }
}

// v17：类名 → 广告类型 权威表。新 App 的广告类只需往这里加一行，
// 类型标注 / FCClassIsAd 判定 / 诊断输出 / 规则面板 全部自动生效。
// 丰巢类来自 v14 诊断实证；淘宝类来自 10.56.10 主二进制 17385 个 ObjC 类静态提取。
static NSDictionary<NSString *, NSNumber *> *FCAdTypeClassTable(void) {
    static NSDictionary *t = nil; static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableDictionary *d = [NSMutableDictionary dictionary];
        // —— 丰巢 HiveConsumer（开屏 / 插屏 / 运营位）——
        d[@"FCSplashADSManager"] = @(FCAdTypeSplash);
        d[@"SplashAdManager"] = @(FCAdTypeSplash);
        d[@"SplashAdLibHandler"] = @(FCAdTypeSplash);
        d[@"NativeSplashAdView"] = @(FCAdTypeSplash);
        d[@"SplashAdBottomView"] = @(FCAdTypeSplash);
        d[@"SplashAdScreenShotManager"] = @(FCAdTypeSplash);
        d[@"CheckOutAlertInsertADViewController"] = @(FCAdTypeInterstitial);
        d[@"InterstScrAdLibTaku"] = @(FCAdTypeInterstitial);
        d[@"InterstScrAdLibUBIX"] = @(FCAdTypeInterstitial);
        d[@"OpenScrAdLibToBid"] = @(FCAdTypeInterstitial);
        d[@"OpenScrAdLibUBIX"] = @(FCAdTypeInterstitial);
        d[@"LifeServiceHomeADPopAlertView"] = @(FCAdTypeOperation);
        d[@"DSPHomeAdsAlertView"] = @(FCAdTypeOperation);
        d[@"SendOrderAdBannerView"] = @(FCAdTypeBanner);
        d[@"BoxMobilePickADBannerView"] = @(FCAdTypeBanner);
        d[@"BoxMobilePickADBannerLeftView"] = @(FCAdTypeBanner);
        d[@"BoxMobilePickADBannerTopView"] = @(FCAdTypeBanner);
        d[@"BoxMobilePickADBannerSuccessView"] = @(FCAdTypeBanner);
        d[@"CheckoutAdFeedBannerCell"] = @(FCAdTypeFeed);
        d[@"CheckoutAdFeedMixBannerCell"] = @(FCAdTypeFeed);
        d[@"CheckoutAdFeedSepBannerCell"] = @(FCAdTypeFeed);
        d[@"WashSOAdsView"] = @(FCAdTypeOperation);
        d[@"WashSOAdsSectionView"] = @(FCAdTypeOperation);
        d[@"LifeServiceDetailAdCell"] = @(FCAdTypeOperation);
        d[@"WashImportSendAdsCell"] = @(FCAdTypeOperation);
        d[@"CashDeskTakuADCell"] = @(FCAdTypeOperation);
        d[@"AdCenter"] = @(FCAdTypeAlliance);
        d[@"AdsHandle"] = @(FCAdTypeAlliance);
        d[@"AdsCNManager"] = @(FCAdTypeAlliance);
        // —— 淘宝 Taobao4iPhone 10.56.10（开屏）——
        d[@"SPSplashController"] = @(FCAdTypeSplash);
        d[@"SPSplashView"] = @(FCAdTypeSplash);
        d[@"SPSplashViewConfig"] = @(FCAdTypeSplash);
        d[@"SPSplashArchSelection"] = @(FCAdTypeSplash);
        d[@"TBBootImageSplashDO"] = @(FCAdTypeSplash);
        d[@"TBBootImageExtSplashDO"] = @(FCAdTypeSplash);
        d[@"TBBootImageSplashSubSectionDO"] = @(FCAdTypeSplash);
        d[@"TBBootImageExtSplashHelper"] = @(FCAdTypeSplash);
        d[@"TXSplashInteractView"] = @(FCAdTypeSplash);
        d[@"TXSplashLottilePopView"] = @(FCAdTypeSplash);
        d[@"TBHomeTabGuideSplashHandler"] = @(FCAdTypeSplash);
        d[@"TBSplashTransitionContext"] = @(FCAdTypeSplash);
        // —— 淘宝（激励视频）——
        d[@"TBRewardKit"] = @(FCAdTypeReward);
        d[@"TBRewardModel"] = @(FCAdTypeReward);
        d[@"TBRewardService"] = @(FCAdTypeReward);
        d[@"TBCashRewardModel"] = @(FCAdTypeReward);
        d[@"TBCashRewardService"] = @(FCAdTypeReward);
        // —— 淘宝（横幅）——
        d[@"TBTDBannerView"] = @(FCAdTypeBanner);
        d[@"TBTDBannerEngine"] = @(FCAdTypeBanner);
        d[@"TBTDBannerModel"] = @(FCAdTypeBanner);
        d[@"TBHBannerTracker"] = @(FCAdTypeBanner);
        // —— 淘宝（联盟 / 广告 SDK：阿里妈妈 + Munion + MMAdBiz）——
        d[@"AKTsAlimamaAdAbility"] = @(FCAdTypeAlliance);
        d[@"MunionAdParamUtil"] = @(FCAdTypeAlliance);
        d[@"MunionAdRequestMiddleware"] = @(FCAdTypeAlliance);
        d[@"MunionAdaptObj"] = @(FCAdTypeAlliance);
        d[@"MunionCpaBusiness"] = @(FCAdTypeAlliance);
        d[@"MunionTBSDKServer"] = @(FCAdTypeAlliance);
        d[@"MMAdBizOrange"] = @(FCAdTypeAlliance);
        t = d;
    });
    return t;
}

// v17：查类名对应的广告类型（精确 + 去命名空间前缀），供诊断/面板标注
static FCAdType FCAdTypeOfClass(NSString *cls) {
    if (!cls.length) return FCAdTypeUnknown;
    NSDictionary *tbl = FCAdTypeClassTable();
    NSNumber *n = tbl[cls];
    if (n) return (FCAdType)n.unsignedIntegerValue;
    NSRange dot = [cls rangeOfString:@"." options:NSBackwardsSearch];
    if (dot.location != NSNotFound) {
        n = tbl[[cls substringFromIndex:dot.location + 1]];
        if (n) return (FCAdType)n.unsignedIntegerValue;
    }
    return FCAdTypeUnknown;
}

#pragma mark - v20：元素板块引擎识别（原生 / DX-Weex / RN / H5 / Flutter / 小程序）

// iOS App 板块底层实现识别——按 view 类名特征判定渲染引擎。
// 依据：真机诊断「超级88领券中心」= DXRootView（阿里 DX 原生动态化），并非 H5；
// 页面里 frame 0,0 满屏但 DOM空 的 WKWebView 是空壳容器，不能据它判 H5。
typedef NS_ENUM(NSUInteger, FCEngine) {
    FCEngineUnknown = 0,
    FCEngineNative,    // 纯原生 UIKit（UILabel/UIImageView/自定义 UIView）
    FCEngineDX,        // 阿里 DX / Weex 原生动态化（DXRootView/DXScrollerLayoutCell...）
    FCEngineRN,        // React Native（RCTView/RCTText...）
    FCEngineH5,        // WKWebView 内的真 H5 DOM
    FCEngineFlutter,   // Flutter（FlutterView/FlutterViewController）
    FCEngineMiniApp,   // 小程序容器
};

static NSString *FCEngineName(FCEngine e) {
    switch (e) {
        case FCEngineNative:  return @"原生";
        case FCEngineDX:      return @"DX动态";
        case FCEngineRN:      return @"RN";
        case FCEngineH5:      return @"H5";
        case FCEngineFlutter: return @"Flutter";
        case FCEngineMiniApp: return @"小程序";
        default:              return @"未知";
    }
}

// 从类名判定引擎（用于沿祖先链找板块根容器）
static FCEngine FCEngineOfClass(NSString *cls) {
    if (!cls.length) return FCEngineUnknown;
    NSString *u = cls.uppercaseString;
    // 阿里 DX / Weex / Utah / Birdge：真机实证 DXRootView / DXScrollerLayoutCell / DOOTabItem
    if ([u hasPrefix:@"DX"] || [u hasPrefix:@"WX"] || [u rangeOfString:@"WEEX"].location != NSNotFound ||
        [u hasPrefix:@"Doo"] || [u hasPrefix:@"DOO"] || [u rangeOfString:@"DYNAMIC"].location != NSNotFound)
        return FCEngineDX;
    if ([u hasPrefix:@"RCT"] || [u rangeOfString:@"REACTNATIVE"].location != NSNotFound) return FCEngineRN;
    if ([u rangeOfString:@"FLUTTER"].location != NSNotFound || [u hasPrefix:@"FLT"]) return FCEngineFlutter;
    if ([u rangeOfString:@"MINIAPP"].location != NSNotFound || [u rangeOfString:@"MINIPROGRAM"].location != NSNotFound)
        return FCEngineMiniApp;
    if ([u hasPrefix:@"WK"] || [u rangeOfString:@"WEBVIEW"].location != NSNotFound) return FCEngineH5;
    if ([u hasPrefix:@"UI"] || [u hasPrefix:@"NS"] || [u isEqualToString:@"UIView"] ||
        [u hasPrefix:@"_UI"]) return FCEngineNative;
    // 其它宿主自定义类一律算原生（含 Swift 点号类名）
    return FCEngineNative;
}

// 从触点 view 沿祖先链找「板块引擎根」——返回最具体的引擎（DX/RN/H5 优先于原生）
static FCEngine FCEngineOfView(UIView *view) {
    FCEngine best = FCEngineUnknown;
    UIView *cur = view;
    for (int d = 0; cur && d < 10; d++) {
        FCEngine e = FCEngineOfClass(NSStringFromClass([cur class]));
        if (e == FCEngineDX || e == FCEngineRN || e == FCEngineH5 ||
            e == FCEngineFlutter || e == FCEngineMiniApp) { best = e; break; }
        if (e == FCEngineNative && best == FCEngineUnknown) best = FCEngineNative;
        cur = cur.superview;
    }
    return best == FCEngineUnknown ? FCEngineNative : best;
}

#pragma mark - 类名 / 文案判定

static NSArray<NSString *> *FCAdClassKeys(void) {
    // v17：单一数据源——直接取权威表全部类名，新增类只需改 FCAdTypeClassTable 一处
    static NSArray *keys = nil; static dispatch_once_t once;
    dispatch_once(&once, ^{ keys = FCAdTypeClassTable().allKeys; });
    return keys;
}

// v17：通用强特征词根——跨 App 兜底（静态分析未覆盖的同类广告 SDK 也能命中）。
// Ad vs Adress 防护：命中前先排除地址业务（FCIsExcludedClass）。
static NSArray<NSString *> *FCAdGenericRoots(void) {
    static NSArray *roots = nil; static dispatch_once_t once;
    dispatch_once(&once, ^{ roots = @[
        @"splash",          // 开屏：SPSplash/TBBootImageSplash/TXSplash
        @"rewardkit", @"rewardservice", @"cashreward",  // 激励（激励业务词，谨慎）
        @"interstitial", @"interstscr", @"popupad", @"fullscreenad",  // 插屏
        @"munion", @"alimama", @"gromore", @"pangolin",  // 联盟/SDK
    ]; });
    return roots;
}

static BOOL FCIsExcludedClass(NSString *cls) {
    NSString *l = cls.lowercaseString;
    if ([l rangeOfString:@"adress"].location != NSNotFound) return YES;
    if ([l rangeOfString:@"address"].location != NSNotFound) return YES;
    if ([cls hasPrefix:@"_UI"] || [cls hasPrefix:@"UI"] || [cls hasPrefix:@"NS"] ||
        [cls isEqualToString:@"UIAlertController"] ||
        [cls isEqualToString:@"UIActivityViewController"] ||
        [cls hasPrefix:@"SFSafari"] || [cls hasPrefix:@"MFMail"] ||
        [cls hasPrefix:@"QLPreview"] || [cls isEqualToString:@"UILabel"]) return YES;
    return NO;
}

static BOOL FCClassIsAd(NSString *cls) {
    if (!cls.length || FCIsExcludedClass(cls)) return NO;
    // v17：先精确查权威表（去命名空间前缀）
    if (FCAdTypeOfClass(cls) != FCAdTypeUnknown) return YES;
    // v17：再通用词根兜底——必须排除 adress/address，且要求词根边界完整
    NSString *l = cls.lowercaseString;
    if ([l rangeOfString:@"adress"].location != NSNotFound ||
        [l rangeOfString:@"address"].location != NSNotFound) return NO;
    for (NSString *root in FCAdGenericRoots())
        if ([l rangeOfString:root].location != NSNotFound) return YES;
    return NO;
}

// v17：多宿主命名空间解析——丰巢 Swift 类在 HiveConsumer.*，淘宝宿主类在 Taobao4iPhone.*，
// ObjC 类/联盟 SDK 通常无前缀。逐个尝试，覆盖两个 App 及后续新增宿主。
static Class FCResolveClass(NSString *name) {
    if (!name.length) return nil;
    Class c = NSClassFromString(name);
    if (c) return c;
    static NSArray *prefixes = nil; static dispatch_once_t once;
    dispatch_once(&once, ^{ prefixes = @[
        @"HiveConsumer.",      // 丰巢 Swift 模块名
        @"Taobao4iPhone.",     // 淘宝宿主命名空间（若有）
    ]; });
    for (NSString *p in prefixes) {
        c = NSClassFromString([p stringByAppendingString:name]);
        if (c) return c;
    }
    return nil;
}

static BOOL FCTextsAreAd(NSArray<NSString *> *texts) {
    BOOL hasAdTag = NO, hasAction = NO;
    for (NSString *raw in texts) {
        NSString *s = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (!s.length) continue;
        if ([s containsString:@"秒后可领奖励"] || [s containsString:@"后可领奖励"] ||
            [s containsString:@"跳过广告"] || [s containsString:@"看广告"] ||
            [s containsString:@"观看广告"] || [s containsString:@"看视频"] ||
            [s containsString:@"免广告"] || [s containsString:@"继续观看"] ||
            [s containsString:@"可获得奖励"] ||
            ([s containsString:@"再看"] && [s containsString:@"广告"])) return YES;
        if ([s isEqualToString:@"广告"] || [s isEqualToString:@"广告 |"] ||
            [s isEqualToString:@"广告｜"] || ([s hasPrefix:@"广告"] && s.length <= 5)) hasAdTag = YES;
        if ([s containsString:@"立即购买"] || [s containsString:@"跳过"] ||
            [s containsString:@"领奖励"] || [s containsString:@"去领奖"] ||
            [s containsString:@"领取奖励"] || [s containsString:@"立即领取"]) hasAction = YES;
    }
    return hasAdTag && hasAction;
}

static BOOL FCTextsAreSplash(NSArray<NSString *> *texts) {
    for (NSString *raw in texts) {
        NSString *s = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if ([s containsString:@"摇动或点击"]) return YES;
        if ([s containsString:@"点击查看详情"] && [s containsString:@"第三方"]) return YES;
        if ([s hasPrefix:@"跳过"] && s.length <= 8)
            for (NSUInteger i = 2; i < s.length; i++) {
                unichar ch = [s characterAtIndex:i];
                if (ch >= '0' && ch <= '9') return YES;
            }
    }
    return NO;
}

// v60：全屏促销弹窗文案判定（如拼多多「冬至优惠券会场 / 开心进入」）。
// 只在「浮层」上调用（见 FCTryCloseOverlay），不扫整页，避免误伤正常首页。
static BOOL FCTextsArePromoPopup(NSArray<NSString *> *texts) {
    if (!texts.count || texts.count > 60) return NO;
    static NSArray<NSString *> *promo = nil;
    static NSArray<NSString *> *cta = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        promo = @[@"会场", @"优惠券", @"立减金", @"补贴", @"狂欢", @"秒杀", @"红包", @"抽奖",
                  @"福利", @"限时", @"特惠", @"领券", @"大促", @"专场", @"红包雨", @"惊喜",
                  @"折扣", @"特价", @"低至", @"券"];
        cta = @[@"开心进入", @"立即领取", @"立即参与", @"立即抢", @"立即购买", @"去看看",
                @"进入会场", @"去逛逛", @"立即体验", @"查看详情", @"跳转详情", @"立即查看",
                @"领取", @"抢购", @"进入"];
    });
    BOOL promoHit = NO, ctaHit = NO;
    for (NSString *raw in texts) {
        NSString *s = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (!s.length) continue;
        for (NSString *k in promo) if ([s containsString:k]) { promoHit = YES; break; }
        for (NSString *k in cta) if ([s containsString:k]) { ctaHit = YES; break; }
    }
    return promoHit && ctaHit;
}

// ===== v52：内置规则包——按 BundleID 自动挂载 =====
// 老大要求「可以使用所有 app，根据页面上的元素点击隐藏内容，所以不能按一个 app 的框架写死」。
// 做法：丰巢的词表/类名、淘宝的 DX 模板身份，各自挂在对应的包里；
//        没匹配到包（其它任意 App）→ 三张内置表全部返回空，只走「点选 + 通用识别」。
// 这样专有规则不会跑到别的 App 里误伤，通用能力仍然是全 App 可用。
typedef NS_ENUM(NSInteger, FCPackID) {
    FCPackNone = 0,
    FCPackFengchao,     // 丰巢 HiveConsumer：券包类运营文案 + 省钱卡列表项
    FCPackTaobao,       // 淘宝/天猫：DX 动态化运营楼层模板身份
};

static FCPackID FCPackForCurrentApp(void) {
    static FCPackID pid = FCPackNone;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *bid = [[[NSBundle mainBundle] bundleIdentifier] lowercaseString];
        if (!bid) bid = @"";
        if ([bid containsString:@"taobao"] || [bid containsString:@"tmall"]) {
            pid = FCPackTaobao;
        } else if ([bid containsString:@"fengchao"] || [bid containsString:@"hiveconsumer"] ||
                   [bid containsString:@"sfexpress"]) {
            pid = FCPackFengchao;
        } else {
            pid = FCPackNone;
        }
        FCLog(@"v52 规则包判定 Bundle=%@ → 包=%ld(0通用/1丰巢/2淘宝)", bid, (long)pid);
    });
    return pid;
}

// v52：当前 App 有专属包吗（菜单/诊断里显示用）
static BOOL FCPackIsSpecific(void) { return FCPackForCurrentApp() != FCPackNone; }

// v11：内置运营广告文案——真机反馈的 banner 实拍文案，必须真正参与隐藏，不能只做诊断计数
// v52：全部属于丰巢（寄件券包/洗衣券），按包门控。
static NSArray<NSString *> *FCBuiltinAdKeys(void) {
    static NSArray *keys = nil; static dispatch_once_t once;
    dispatch_once(&once, ^{ keys = @[
        @"百元券包", @"100元寄件券包", @"寄件券包", @"限量1折",
        @"限量2折", @"限量7折", @"寄件省钱卡", @"查价领返现",
        @"换季洗羽绒", @"换季洗", @"洗护券", @"5元立减券",
        @"69.9元", @"马上抢", @"立即抢购", @"9.9洗衣",
        @"领福利", @"立省30", @"顺丰专享券包",
        // v60：真机反馈的底部浮层 banner「免费领立减金，最高可领6.40元」
        @"立减金", @"最高可领", @"立减可抵扣",
        // v60：真机首页「生活服务」促销卡（双旦狂欢季 / 44.9元洗3双）
        @"狂欢季", @"洗3双", @"衣鞋焕新",
    ]; });
    if (FCPackForCurrentApp() != FCPackFengchao) return @[];
    return keys;
}

// v15：诊断实证的宿主运营组件类——原生卡片文字是「¥20/洗衣」等价格，文字词表永远匹配不上，
// 只能按类名隐藏。这些类来自真机诊断输出（HiveConsumer.PersonaMoreCouponItemView 等）。
// v52：丰巢专有类，按包门控。
static NSArray<NSString *> *FCBuiltinAdClasses(void) {
    static NSArray *keys = nil; static dispatch_once_t once;
    dispatch_once(&once, ^{ keys = @[
        @"PersonaMoreCouponItemView",    // 我的页-更多省钱卡列表项（¥20/洗衣）
    ]; });
    if (FCPackForCurrentApp() != FCPackFengchao) return @[];
    return keys;
}

static BOOL FCIsBuiltinAdKey(NSString *s) {
    if (!s.length) return NO;
    for (NSString *k in FCBuiltinAdKeys()) if ([k isEqualToString:s]) return YES;
    return NO;
}

// v11：内置规则总开关，误伤时可在菜单关闭（默认开）
static NSString * const FCBuiltinOffKey = @"FCAdBlockBuiltinOff_v1";
// v73：风控安全模式——默认关闭 WKWebView JS 注入、网络协议接管和深度 hook。
static NSString * const FCInjectionEnabledKey = @"FCAdBlockInjectionEnabled_v1";
static BOOL FCBuiltinEnabled(void) {
    // v73：拼多多等通用 App 默认关闭内置词表，避免误杀；丰巢/淘宝仍默认开启。
    if ([[NSUserDefaults standardUserDefaults] objectForKey:FCBuiltinOffKey])
        return ![[NSUserDefaults standardUserDefaults] boolForKey:FCBuiltinOffKey];
    return FCPackForCurrentApp() != 0;
}

static BOOL FCNetInjectionEnabled(void) {
    return [[NSUserDefaults standardUserDefaults] boolForKey:FCInjectionEnabledKey];
}

static void FCNetSetInjectionEnabled(BOOL on) {
    [[NSUserDefaults standardUserDefaults] setBool:on forKey:FCInjectionEnabledKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

// v11：用户规则 + 内置运营广告规则 = 真正用于隐藏的有效规则表
static NSArray<NSString *> *FCEffectiveRules(void) {
    NSMutableArray *a = [NSMutableArray array];
    for (NSString *r in FCUserRules()) if (![r hasPrefix:@"@@"]) [a addObject:r];
    if (FCBuiltinEnabled()) [a addObjectsFromArray:FCBuiltinAdKeys()];
    return a;
}

// v73：uBlock 式 @@ 例外——按规则串/类名/指纹/文字匹配，命中即保留元素。
static BOOL FCViewMatchesException(UIView *v, NSString *rule, NSArray<NSString *> *texts,
                                   CGRect rect, NSString *cls) {
    if (!rule || ![rule hasPrefix:@"@@"] || rule.length < 3 || !v) return NO;
    NSString *body = [rule substringFromIndex:2];
    if (!body.length) return NO;
    if ([body hasPrefix:@"pos:"]) {
        CGFloat sw = [UIScreen mainScreen].bounds.size.width;
        CGFloat sh = [UIScreen mainScreen].bounds.size.height;
        return FCRuleMatchesFingerprint(body, cls, rect, sw, sh);
    }
    if ([body hasPrefix:@"cls:"]) return FCRuleMatchesFingerprint(body, cls, rect, 1, 1);
    if ([body hasPrefix:@"path:"]) return FCViewMatchesPathRule(v, body);
    if ([body isEqualToString:cls]) return YES;
    for (NSString *s in texts) if (FCRuleMatchesText(body, s)) return YES;
    return NO;
}

static BOOL FCHasException(UIView *v, NSArray<NSString *> *texts, CGRect rect, NSString *cls) {
    for (NSString *rule in FCUserRules())
        if (FCViewMatchesException(v, rule, texts, rect, cls)) return YES;
    return NO;
}

static BOOL FCTextsAreOperationAd(NSArray<NSString *> *texts) {
    for (NSString *s in texts) for (NSString *k in FCBuiltinAdKeys())
        if ([s rangeOfString:k].location != NSNotFound) return YES;
    return NO;
}

#pragma mark - 视图树（v5：读 attributedText）

static void FCCollectText(UIView *v, NSMutableArray<NSString *> *out, int depth, int *budget) {
    if (!v || depth > 10 || out.count > 320 || *budget <= 0) return;
    *budget -= 1;
    if (v.hidden || v.alpha < 0.05 || v.tag == 9527 || v.tag == 9528) return;
    NSString *s = nil;
    if ([v isKindOfClass:[UILabel class]]) {
        s = ((UILabel *)v).text;
        if (!s.length) s = ((UILabel *)v).attributedText.string;   // v5：富文本兜底
    } else if ([v isKindOfClass:[UIButton class]]) {
        s = ((UIButton *)v).currentTitle;
        if (!s.length) s = ((UIButton *)v).titleLabel.attributedText.string;
    } else if ([v isKindOfClass:[UITextField class]]) s = ((UITextField *)v).text;
    if (s.length && s.length < 120) [out addObject:s];
    NSString *a = v.accessibilityLabel;
    if (a.length && a.length < 60) [out addObject:a];
    for (UIView *sub in v.subviews) FCCollectText(sub, out, depth + 1, budget);
}

static NSArray<NSString *> *FCTextsOf(UIView *root) {
    NSMutableArray *out = [NSMutableArray array]; int budget = 800;   // v5：放宽预算
    FCCollectText(root, out, 0, &budget);
    return out;
}

// v21：只取 view「自身」的文字（不递归子树）——诊断专用。
// FCTextsOf 对每个 view 都收集整棵子树，导致父容器/子label 反复输出同一段文字
// （老大反馈日志几千字发不出去）。诊断改用本函数，每个元素只报自己的文字。
static NSString *FCOwnTextOf(UIView *v) {
    if (!v || v.hidden || v.alpha < 0.05 || v.tag == 9527 || v.tag == 9528) return nil;
    NSString *s = nil;
    if ([v isKindOfClass:[UILabel class]]) {
        s = ((UILabel *)v).text;
        if (!s.length) s = ((UILabel *)v).attributedText.string;
    } else if ([v isKindOfClass:[UIButton class]]) {
        s = ((UIButton *)v).currentTitle;
        if (!s.length) s = ((UIButton *)v).titleLabel.attributedText.string;
    } else if ([v isKindOfClass:[UITextField class]]) {
        s = ((UITextField *)v).text;
    } else if ([v isKindOfClass:[UITextView class]]) {
        s = ((UITextView *)v).text;
    }
    if (!s.length) s = v.accessibilityLabel;
    return (s.length && s.length < 80) ? s : nil;
}

static NSString *FCPickRuleText(UIView *root) {
    NSArray *texts = FCTextsOf(root);
    NSString *bestCN = nil, *bestASCII = nil;
    for (NSString *s in texts) {
        if (s.length < 2) continue;
        BOOL hasCN = NO;
        for (NSUInteger i = 0; i < s.length; i++) {
            unichar c = [s characterAtIndex:i];
            if (c >= 0x4e00 && c <= 0x9fff) { hasCN = YES; break; }
        }
        if (hasCN) {
            if (!bestCN || s.length > bestCN.length) bestCN = s;
        } else {
            // v6：无中文时收 ASCII 长串（≥4，且非纯数字/纯符号），覆盖英文/图标型广告
            if (s.length < 4) continue;
            BOOL hasLetter = NO, hasDigit = NO;
            for (NSUInteger i = 0; i < s.length; i++) {
                unichar c = [s characterAtIndex:i];
                if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')) hasLetter = YES;
                else if (c >= '0' && c <= '9') hasDigit = YES;
            }
            if (hasLetter || hasDigit) {
                if (!bestASCII || s.length > bestASCII.length) bestASCII = s;
            }
        }
    }
    return bestCN ?: bestASCII;
}

static NSMapTable<UIViewController *, NSNumber *> *gFCAttempts = nil;

// v73：自动关窗只允许「明确标注关闭/跳过」的控件，禁止按右上角坐标盲点。
// 促销弹窗右上角常是「进入会场 / 立即领取 / 去逛逛」等跳转按钮，
// 按坐标替用户触发会让 App 进入其他页面；坐标兜底仅用于开屏场景。
static UIControl *FCFindCloseControl(UIView *root, CGFloat screenW, BOOL allowGeometry) {
    if (!root) return nil;
    NSMutableArray *queue = [NSMutableArray arrayWithObject:root];
    UIControl *topRight = nil; NSUInteger idx = 0;
    while (idx < queue.count && idx < 420) {
        UIView *v = queue[idx++];
        if (v.tag == 9527 || v.tag == 9528) continue;
        NSString *cls = NSStringFromClass([v class]);
        BOOL inBar = ([cls rangeOfString:@"NavigationBar"].location != NSNotFound ||
                      [cls rangeOfString:@"TabBar"].location != NSNotFound);
        NSString *t = @"";
        if ([v isKindOfClass:[UIButton class]]) t = ((UIButton *)v).currentTitle ?: @"";
        else if ([v isKindOfClass:[UILabel class]]) t = ((UILabel *)v).text ?: @"";
        NSString *both = [NSString stringWithFormat:@"%@ %@", t, v.accessibilityLabel ?: @""];
        NSString *low = both.lowercaseString;
        BOOL named = !inBar && ([low containsString:@"关闭"] || [low containsString:@"跳过"] ||
                                [low containsString:@"close"] || [low containsString:@"skip"] ||
                                [both containsString:@"×"] || [both containsString:@"✕"] ||
                                [both containsString:@"✖"]);
        if (named) {
            // v60：关闭/跳过可能是「UILabel + 点击手势」，向上找 5 层内的 UIControl
            UIView *a = v; int g = 0;
            while (a && g++ < 5) {
                if ([a isKindOfClass:[UIControl class]]) {
                    UIControl *ac = (UIControl *)a;
                    if (ac.enabled && !ac.hidden) return ac;
                    break;
                }
                a = a.superview;
            }
        }
        if (allowGeometry && [v isKindOfClass:[UIControl class]]) {
            UIControl *c = (UIControl *)v;
            if (allowGeometry && !topRight && c.enabled && !c.hidden && !inBar) {
                CGRect r = [c convertRect:c.bounds toView:nil];
                if (r.origin.x > screenW - 170 && r.origin.y > 20 && r.origin.y < 220 &&
                    r.size.width >= 12 && r.size.width <= 110 &&
                    r.size.height >= 12 && r.size.height <= 110) topRight = c;
            }
        }
        for (UIView *s in v.subviews) [queue addObject:s];
    }
    return topRight;
}

// v60：没有可点关闭控件时的兜底——找到包含开屏/弹窗文案的大浮层并隐藏（可逆）
static UIView *FCFindSplashOverlay(UIView *root, CGFloat sw) {
    if (!root) return nil;
    CGFloat sh = [UIScreen mainScreen].bounds.size.height;
    UIView *best = nil;
    NSMutableArray *q = [NSMutableArray arrayWithObject:root];
    NSUInteger idx = 0;
    while (idx < q.count && idx < 400) {
        UIView *v = q[idx++];
        if (v.hidden || v.alpha < 0.05 || v.tag == 9527 || v.tag == 9528) continue;
        NSString *cls = NSStringFromClass([v class]);
        if ([cls rangeOfString:@"NavigationBar"].location != NSNotFound ||
            [cls rangeOfString:@"TabBar"].location != NSNotFound) continue;
        CGRect r = [v convertRect:v.bounds toView:nil];
        if (r.size.width >= sw * 0.55 && r.size.height >= sh * 0.40) {
            NSArray *t = FCTextsOf(v);
            if (t.count <= 60 && (FCTextsAreSplash(t) || FCTextsArePromoPopup(t))) best = v;
        }
        for (UIView *s in v.subviews) [q addObject:s];
    }
    return best;
}

static void FCCloseAd(UIViewController *vc, UIWindow *w, BOOL isSplash, BOOL allowGeometry) {
    CGFloat sw = [UIScreen mainScreen].bounds.size.width;
    UIView *root = vc.view ?: w;
    UIControl *c = FCFindCloseControl(root, sw, allowGeometry);
    if (c && c.enabled && !c.hidden) {
        [c sendActionsForControlEvents:UIControlEventTouchUpInside];
        if (isSplash) gFCSplashHits++;
        return;
    }
    if (vc.presentingViewController) {
        [vc dismissViewControllerAnimated:NO completion:nil];
        if (isSplash) gFCSplashHits++;
        return;
    }
    UIWindow *key = [UIApplication sharedApplication].keyWindow;
    if (w && w != key && ![NSStringFromClass([w class]) hasPrefix:@"UI"]) {
        w.userInteractionEnabled = NO; w.hidden = YES;
        if (isSplash) gFCSplashHits++;
        return;
    }
    UIView *mainView = w.rootViewController.view;
    for (UIView *s in [w.subviews copy]) {
        if (s == mainView || s.tag == 9527 || s.tag == 9528) continue;
        NSString *sc = NSStringFromClass([s class]); NSArray *st = FCTextsOf(s);
        if (FCClassIsAd(sc) || FCTextsAreAd(st) || FCTextsAreSplash(st)) {
            [s removeFromSuperview]; if (isSplash) gFCSplashHits++;
        }
    }
    // v60：开屏仍然没关掉（关闭按钮是手势实现 / 浮层在 root 内）→ 直接隐藏大浮层
    if (isSplash) {
        UIView *ov = FCFindSplashOverlay(root, sw);
        if (ov) {
            ov.hidden = YES;
            if (!gFCOverlayHidden) gFCOverlayHidden = [NSHashTable weakObjectsHashTable];
            [gFCOverlayHidden addObject:ov];
            gFCSplashHits++;
            FCLog(@"v60 兜底隐藏浮层：%@", NSStringFromClass([ov class]));
        }
    }
}

static NSArray<UIWindow *> *FCAllWindows(void) {
    NSMutableArray<UIWindow *> *a = [NSMutableArray array];
    NSMutableDictionary<NSValue *, NSNumber *> *order = [NSMutableDictionary dictionary];
    __block NSUInteger idx = 0;
    void (^add)(UIWindow *) = ^(UIWindow *w) {
        if (!w) return;
        if (@available(iOS 13.0, *)) {
            UIWindowScene *ws = w.windowScene;
            if (ws && (ws.activationState == UISceneActivationStateBackground ||
                       ws.activationState == UISceneActivationStateUnattached)) return;
        }
        NSValue *k = [NSValue valueWithNonretainedObject:w];
        if (order[k]) return;
        order[k] = @(idx++);
        [a addObject:w];
    };
    UIApplication *app = [UIApplication sharedApplication];
    if ([app respondsToSelector:@selector(windows)])
        for (UIWindow *w in app.windows) add(w);
    if (@available(iOS 13.0, *))
        for (UIScene *sc in app.connectedScenes) {
            if (![sc isKindOfClass:[UIWindowScene class]]) continue;
            for (UIWindow *w in ((UIWindowScene *)sc).windows) add(w);
        }
    // v73：windowLevel 高的在前；同层级后加入的窗口在前（UIKit 的 windows 数组通常后 = 上）。
    [a sortUsingComparator:^NSComparisonResult(UIWindow *x, UIWindow *y) {
        if (x.windowLevel != y.windowLevel)
            return x.windowLevel > y.windowLevel ? NSOrderedAscending : NSOrderedDescending;
        NSNumber *ox = order[[NSValue valueWithNonretainedObject:x]];
        NSNumber *oy = order[[NSValue valueWithNonretainedObject:y]];
        if (!ox || !oy || [ox isEqualToNumber:oy]) return NSOrderedSame;
        return [oy compare:ox];
    }];
    return a;
}

#pragma mark - v23：进程内网络取证（只读旁听，不改请求、不 hook 系统方法）

// 原理：注册一个 NSURLProtocol 子类，在 canInitWithRequest: 里「旁听」到 App 发出的请求 URL，
// 记下后立即 return NO——不接管、不修改请求、不建立连接，完全不改变网络行为。默认关闭，
// 只有用户在菜单主动开启才 registerClass。对比电脑 Fiddler：不需要代理/证书，天然不受
// SSL Pinning 影响（我们不解密、只读 URL 字符串）。局限：若宿主自己注册了拦截型 protocol
// 且先处理，我们的旁听可能收不到部分请求——这是可接受的诊断边界，不影响网络本身。
static NSMutableArray<NSString *> *gFCNetLog = nil;
static BOOL gFCNetLogOn = NO;

@interface FCNetProbe : NSURLProtocol
@end
@implementation FCNetProbe
+ (BOOL)canInitWithRequest:(NSURLRequest *)request {
    if (gFCNetLogOn) {
        NSString *u = request.URL.absoluteString;
        if (u.length > 6 && u.length <= 300 &&
            ![u hasPrefix:@"data:"] && ![u hasPrefix:@"file:"] && ![u containsString:@"fcadblock"]) {
            if (!gFCNetLog) gFCNetLog = [NSMutableArray array];
            if (![gFCNetLog containsObject:u] && gFCNetLog.count < 200) [gFCNetLog addObject:u];
        }
    }
    return NO;   // 关键：只旁听，绝不接管
}
+ (NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)request { return request; }
- (void)startLoading {}
- (void)stopLoading {}
@end

static void FCNetProbeToggle(void) {
    gFCNetLogOn = !gFCNetLogOn;
    if (gFCNetLogOn) {
        [NSURLProtocol registerClass:[FCNetProbe class]];
        if (!gFCNetLog) gFCNetLog = [NSMutableArray array];
        [gFCNetLog removeAllObjects];
    } else {
        [NSURLProtocol unregisterClass:[FCNetProbe class]];
        if (gFCNetLog) [gFCNetLog removeAllObjects];
    }
}

static UIViewController *FCTopViewController(void) {
    return FCHostTopVC();
}

#pragma mark - 原生规则定时扫描（v5：双向匹配 + 强制重扫）

// v16：塌陷移除记录——把命中的运营位从视图树摘掉，让下方元素自动补齐；规则删除时可插回
// v32：新增「压0塌陷」模式——节点留在视图树里，只把 frame 压成 0 + alpha=0，
//      每轮扫描重新施加压制。DX 动态化引擎重设 frame 后下一轮立刻压回，不进入「删→重绘」拉锯。
@interface FCFlattenRecord : NSObject
@property (nonatomic, strong) UIView *view;
@property (nonatomic, weak) UIView *superview;
@property (nonatomic, assign) NSUInteger index;
@property (nonatomic, copy) NSString *rule;
@property (nonatomic, assign) CGRect originalFrame;     // v32：压0前的原始 frame
@property (nonatomic, assign) CGFloat originalAlpha;    // v32
@property (nonatomic, assign) BOOL originalClips;       // v32
@property (nonatomic, assign) BOOL zeroCollapsed;       // v32：YES=压0模式，NO=旧移除模式
@end
@implementation FCFlattenRecord
@end
static NSMutableArray<FCFlattenRecord *> *gFCFlattened = nil;
// v34：源头模板压0记录（second_pit 等），与用户点选记录分开存，复用自愈时互不干扰。
static NSMutableArray<FCFlattenRecord *> *gFCSourceZeroed = nil;
// v37：源头坑位外层空壳 cell 压0记录（AliIFDXCollectionViewCell）。
// 内容被源头拦/压0后，外层 cell 仍占满宽高度=白块；独立表、每轮重压、痕迹消失即还原。
static NSMutableArray<FCFlattenRecord *> *gFCShellZeroed = nil;
// v38：轮播空壳 cell 压0记录（搜索栏下 86pt 轮播位，内部只剩红点、无有效文字）。
// v37 只认源头痕迹够不着它（tpl:- 拦:否）；v38 改按几何+内容判据直接认领，独立表+专属自愈口径。
static NSMutableArray<FCFlattenRecord *> *gFRotorZeroed = nil;
static char kFCZeroRec;   // v32：view → FCFlattenRecord（压0标记，扫描时快速识别）
// v33：实例级标记——setTemplateItem 命中后，后续 setData 也不放行。
// v37：前移到全局区，扫描阶段据此判定「源头拦截过的 root」（原来定义在 hook 区，扫描够不着）。
static char kFCBlockedRoot;
// v40：高度规格已归零标记——每个 root 只做一次，避免每轮反复写属性触发重排抖动。
static char kFCHeightZeroed;
static char kFCHeightOrigSpec;
static NSUInteger gFCZeroApplied = 0;  // v32：累计压制次数（诊断可见）
// v40：高度归零结果计数（诊断可见：成功/非NSNumber跳过/无spec）
static NSUInteger gFCHeightZeroOK = 0;
static NSUInteger gFCHeightZeroSkip = 0;
// v41：setOriginalHeightSpec: 的 type encoding。闪退复盘的关键取证——
// 崩溃是 ARC 去 retain 传给 setter 的「第三个参数」时炸的（0x3fffffff 是寄存器残值，
// 不是对象），所以必须把真实签名打出来看它到底是不是对象参数。
static NSString *gFCHeightSetEnc = nil;
// v40：v39 几何空壳压0 的开关（停用：压子视图不减高度，且会误伤正常运营位；留代码便于回退）
static const BOOL gFCRotorEnabled = NO;
// v42：被挡计数去重——旧实现每次扫描遍历都把「命中却被闸门挡下」的同一节点再 +1，
// 于是浮标上的「挡」每 tick 往上涨（真机 978 看着像挡了上千个广告，实际只有几个）。
// 用弱表记录已计过的节点：同一节点只计一次，数字从此稳定；节点释放自动出表。
static NSHashTable *gFCBlockedSeen = nil;
static NSUInteger gFCBlockedUnique = 0;   // 去重后的被挡节点数（浮标/诊断显示这个）
// v49：顶部保护区跳过的节点（去重，诊断显示「保护区 N」）
static NSUInteger gFCTopProtectedSkips = 0;
static NSHashTable *gFCTopProtectedSeen = nil;
// v51：被「内容保护」拦下的节点（矩形内含输入控件）——诊断显示「输入保护 N」
static NSUInteger gFCSearchGuardSkips = 0;
static NSHashTable *gFCSearchGuardSeen = nil;
// v42：被源头拦截过的 DXRootView 弱表——实例级标记 kFCBlockedRoot 是关联对象，遍历不到；
// 「暂停拦截」时必须能逐个清标记，否则这些 root 会带着旧标记被 setData hook 继续 return。
static NSHashTable *gFCBlockedRoots = nil;
// v42：全局暂停开关——老大随时能「一键恢复原样」再点选广告。
// 暂停期间：不压0、不拦模板、不隐藏；已拦的还原并清标记。刷新页面后广告原样出现。
static BOOL gFCPaused = NO;
// v73：预览期间的临时隐藏目标——只用于「按住看效果」，不参与自动扫描规则。
static UIView *gFCPreviewTarget = nil;
static BOOL gFCPreviewHidden = NO;
static BOOL gFCPreviewActive = NO;
static BOOL gFCPickFreeze = NO;   // v42：点选冻结（移到这里，供 FCAutoBlockSuspended 使用）
// v43：大块免压——高度超过阈值（120pt）的运营位不压0。
// 存在意义：压0 只让内容消失、不减坑位高度，压一块 155pt 的运营位就等于留 155pt 白。
// 小广告（商品流推广卡 60~100pt）压了几乎不留白，大块（四宫格/活动卡）压了就一大片空。
// 默认关（保持原有行为），用户在菜单里按需打开。
static NSString * const FCBigBlockKey = @"FCAdBlockBigBlockPass_v1";   // 用户开关，持久化
static const CGFloat kFCBigBlockH = 120.0;

static BOOL FCBigBlockPassOn(void) {
    return [[NSUserDefaults standardUserDefaults] boolForKey:FCBigBlockKey];
}

// v73：预览期间所有自动拦截暂停，避免扫描器把预览改隐藏的节点当成规则命中。
static BOOL FCAutoBlockSuspended(void) {
    return gFCPaused || gFCPickFreeze || gFCPreviewActive;
}

// v49：系统 hook 总开关（默认关，实验性）。老大明确要求「先放宽硬性约束验证可行性」：
// 打开后允许对 UITableView / UICollectionViewLayout 这类系统类下手，把「被点名的行/项」
// 的高度真正改成 0。风险：系统方法签名或调用时机变化可能导致布局错乱，所以：
//   ①默认关；②只对登记过的 indexPath 生效，其它原样转发；③随时可在菜单里关掉。
static NSString * const FCSystemHookKey = @"FCAdBlockSystemHook_v1";
static BOOL FCSystemHookOn(void) {
    return [[NSUserDefaults standardUserDefaults] boolForKey:FCSystemHookKey];
}
#ifdef FC_DEEP_HOOKS
// v73：Deep 档默认启用系统布局归零，这样点选隐藏整块窗口时槽位高度也一起归零，不留白。
// 用户若在菜单手动关闭，尊重用户设置，不反复打开。
static BOOL FCSystemHookEnabledByDefault(void) {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if ([ud objectForKey:FCSystemHookKey]) return [ud boolForKey:FCSystemHookKey];
    [ud setBool:YES forKey:FCSystemHookKey];
    [ud synchronize];
    return YES;
}
static void FCEnableSystemHookIfNeeded(void) { (void)FCSystemHookEnabledByDefault(); }
#else
static void FCEnableSystemHookIfNeeded(void) { }
#endif

// v51：本轮的「真·输入控件」屏幕矩形（每轮扫描开头刷新一次，见 FCRefreshSearchRects）。
// 为什么要它：光靠几何永远分不开「搜索框」和「运营条」——真机 v50 里
// 「关注/推荐/超级88/穿搭」频道栏 430x86 和「本月已省5.0元/会员中心/88VIP」会员卡 430x184
// 都是满宽、都靠上、都够矮，全被判成导航栏保护掉了，老大点都点不掉。
// 唯一可靠的硬区别是**里面有没有输入控件**：导航/搜索条有，运营条没有。
// v74：同时收集搜索条容器外框，解决「外层容器包住 UITextField、但只有外层命中规则」；
// 保护判定由「任意相交」变为「候选矩形包含搜索框中心」，避免误保护相邻运营位。
static NSMutableArray<NSValue *> *gFCSearchRects = nil;
static NSUInteger gFCSearchRectCount = 0;   // 诊断显示用

static BOOL FCClassIsSearchChrome(NSString *cls) {
    if (!cls.length) return NO;
    NSString *u = cls.uppercaseString;
    return [u rangeOfString:@"SEARCH"].location != NSNotFound ||
           [u rangeOfString:@"INPUTBAR"].location != NSNotFound ||
           [u rangeOfString:@"SEARCHBAR"].location != NSNotFound ||
           [u isEqualToString:@"TBSEARCHBOXVIEW"] ||
           [u isEqualToString:@"TBSEARCHINPUTVIEW"] ||
           [u isEqualToString:@"TBSEARCHFRAMEVIEW"];
}

// v75：单个 view 是否属于搜索栏 / 搜索输入框（含 DX / 淘宝自绘，不依赖系统 UITextField）。
static BOOL FCViewIsSearchChrome(UIView *v) {
    if (!v) return NO;
    if ([v isKindOfClass:[UISearchBar class]] ||
        [v isKindOfClass:NSClassFromString(@"UISearchTextField")]) return YES;
    return FCClassIsSearchChrome(NSStringFromClass([v class]));
}

// v75：触点/视图矩形是否为顶部搜索栏区域（只在顶部 30% 屏内生效）。
static BOOL FCRectIsSearchBarZone(CGRect r) {
    CGFloat sh = [UIScreen mainScreen].bounds.size.height;
    CGFloat sw = [UIScreen mainScreen].bounds.size.width;
    return r.origin.y >= 0 && r.origin.y < sh * 0.30 &&
           r.size.width >= sw * 0.60 && r.size.height >= 28 && r.size.height <= 120;
}

// v75：节点自身或任意祖先是搜索栏控件 → 整枝保护，禁止隐藏/压0/源头拦截。
static BOOL FCViewInSearchBar(UIView *v) {
    UIView *cur = v;
    for (int d = 0; cur && d < 12; d++) {
        if (FCViewIsSearchChrome(cur)) return YES;
        cur = cur.superview;
    }
    return NO;
}

static void FCRefreshSearchRects(void) {
    if (!gFCSearchRects) gFCSearchRects = [NSMutableArray array];
    [gFCSearchRects removeAllObjects];
    Class searchTF = NSClassFromString(@"UISearchTextField");
    Class searchBar = NSClassFromString(@"UISearchBar");
    for (UIWindow *w in FCAllWindows()) {
        NSString *wc = NSStringFromClass([w class]);
        if ([wc hasPrefix:@"FCBadge"] || [wc hasPrefix:@"FCPanel"] || [wc hasPrefix:@"FCDiag"]) continue;
        if (w.hidden || w.alpha < 0.01) continue;
        NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:w];
        NSUInteger idx = 0;
        while (idx < q.count && idx < 900 && gFCSearchRects.count < 40) {
            UIView *v = q[idx++];
            BOOL isField = [v isKindOfClass:[UITextField class]] ||
                           (searchTF && [v isKindOfClass:searchTF]) ||
                           (searchBar && [v isKindOfClass:searchBar]);
            BOOL isChrome = FCViewIsSearchChrome(v);
            if (isField && !v.hidden && v.alpha > 0.01) {
                CGRect r = [v convertRect:v.bounds toView:nil];
                // 只收屏幕上部 30% 的——搜索框保护只关心这一带，少收点省遍历
                if (r.size.width >= 20 && r.size.height >= 8 &&
                    r.origin.y >= 0 && r.origin.y < [UIScreen mainScreen].bounds.size.height * 0.30)
                    [gFCSearchRects addObject:[NSValue valueWithCGRect:r]];
            }
            if (isChrome && !v.hidden && v.alpha > 0.01 && !FCViewInSearchBar(v.superview)) {
                CGRect cr = [v convertRect:v.bounds toView:nil];
                if (FCRectIsSearchBarZone(cr))
                    [gFCSearchRects addObject:[NSValue valueWithCGRect:cr]];
            }
            for (UIView *s in v.subviews) [q addObject:s];
        }
    }
    gFCSearchRectCount = gFCSearchRects.count;
    // 日志限次：每轮扫描都会刷，NSLog 会淹掉别的证据
    static NSUInteger sRefLogs = 0;
    if (sRefLogs < 3) { sRefLogs++; FCLog(@"输入控件取证：本轮 %lu 个", (unsigned long)gFCSearchRectCount); }
}
// 这个屏幕矩形里是否含真·输入控件（搜索框内层 / 搜索框本体）
static BOOL FCRectContainsSearchField(CGRect r) {
    if (!gFCSearchRects.count) return NO;
    if (r.size.width < 1 || r.size.height < 1) return NO;
    for (NSValue *v in gFCSearchRects) {
        CGRect f = v.CGRectValue;
        CGPoint center = CGPointMake(CGRectGetMidX(f), CGRectGetMidY(f));
        if (CGRectContainsPoint(r, center)) return YES;
    }
    return NO;
}

// v75：搜索栏走 FCViewInSearchBar 硬保护，不靠几何猜测；普通顶部运营条仍可点选。

// v45：向上找「所在表格行」——我的淘宝/丰巢这类列表页，每个板块 = 一个 UITableViewCell
// （真机坐标反查：目标外层是 UITableViewCellContentView → MTDinamicXCell，430x142）。
// 命中文字的往往比 cell 深 2~4 层，只压文字 → 文字没了、142pt 行高还在 = 一片白。
static UITableViewCell *FCEnclosingRowCell(UIView *v) {
    UIView *cur = v;
    int guard = 0;
    while (cur && guard++ < 7) {
        if ([cur isKindOfClass:[UITableViewCell class]]) return (UITableViewCell *)cur;
        cur = cur.superview;
    }
    return nil;
}

// v50：向上找「所在的行/项 cell」——表格行与集合项统一。
// 首页板块（AliIFCollectionView 里的双列卡片）只有走这条才能拿到真正占高度的那一层。
static UIView *FCEnclosingRowItemCell(UIView *v) {
    UIView *cur = v;
    int guard = 0;
    while (cur && guard++ < 7) {
        if ([cur isKindOfClass:[UITableViewCell class]] ||
            [cur isKindOfClass:[UICollectionViewCell class]]) return cur;
        cur = cur.superview;
    }
    return nil;
}

// v45：这个 view 压0 之后，能不能把「占的位置」也一起还回来？
// 表格行可以（把行高改成 0），其它容器不行（只能留白）。这个判断决定「大块免压」要不要跳过它：
// 免压的本意是「别制造大留白」，而能归零的行压了不会留白，就不该被跳过。
static BOOL FCRowZeroCapable(UIView *v) {
#ifdef FC_DEEP_HOOKS
    if (!v) return NO;
    // v50 关键修复：v45 只认 UITableViewCell，而**首页板块全在 AliIFCollectionView 里**
    // （真机 v49 诊断：`[高度] DXRootView | 201x265 @y613 | 宿主=AliIFCollectionView`）。
    // 于是集合里的 265/333pt 卡片一律被判「不能归零」→ 大块免压（阈值 120pt）永远挡住 →
    // 压0 从来没发生过，点选当场 hidden 有效、刷新就恢复。这就是老大说的
    // 「部分元素刷新还是会恢复」的真身。集合 item 和表格行一样能归零，一并认。
    UIView *cell = nil;
    UIView *cur = v; int g = 0;
    while (cur && g++ < 8) {
        if ([cur isKindOfClass:[UITableViewCell class]] ||
            [cur isKindOfClass:[UICollectionViewCell class]]) { cell = cur; break; }
        cur = cur.superview;
    }
    if (!cell) return NO;
    UIView *host = nil;
    cur = cell.superview; g = 0;
    while (cur && g++ < 8) {
        if ([cur isKindOfClass:[UITableView class]] ||
            [cur isKindOfClass:[UICollectionView class]]) { host = cur; break; }
        cur = cur.superview;
    }
    return host != nil;
#else
    (void)v;
    return NO;
#endif
}

// v43：判断某个屏幕矩形是否该被「大块免压」跳过
// v45：多一个 target 参数——能归零的表格行不跳过（见 FCRowZeroCapable）。
static BOOL FCIsUserSelectedRule(NSString *rule) {
    if (!rule.length || [rule hasPrefix:@"@@"]) return NO;
    for (NSString *r in FCUserRules()) {
        if ([r isEqualToString:rule]) return YES;
    }
    return NO;
}

static BOOL FCShouldSkipBigBlockFor(CGRect screenRect, UIView *target, NSString *rule) {
    if (!FCBigBlockPassOn()) return NO;
    // v74：大块免压是为了避免「自动词表」误压正常大板块；用户亲手写下的点选规则必须生效，
    // 否则点选了红框窗口也压不下去（淘宝双列 201x265、满宽 430x142 都超过 120pt）。
    if (FCIsUserSelectedRule(rule)) return NO;
    if (screenRect.size.height <= kFCBigBlockH) return NO;
    if (FCRowZeroCapable(target)) return NO;
    return YES;
}
static BOOL FCShouldSkipBigBlock(CGRect screenRect) {
    return FCShouldSkipBigBlockFor(screenRect, nil, nil);
}
// v42：点选当场 hidden=YES 的卡片。点选时扫描是冻结的，这些 view 进不了 gFCFlattened，
// 规则清掉后没人会把它恢复 → 退出点选统一 hidden=NO，交给扫描按规则重新接管。
static NSHashTable *gFCPickHidden = nil;
// v42：点选冻结——进点选先把自己所有的拦截临时还原，页面回到原始状态。
// 不冻结的话「想选的广告早被自己压成0了」，那一片是空白，怎么点都只能点到外层容器。
// ===== v60：全屏开屏 / 促销弹窗自动关闭（不限 App）=====
// 真机反馈：拼多多「冬至优惠券会场 / 开心进入」弹窗、丰巢闲鱼开屏都没拦住。
// 做法：只在右上角区域 hitTest 找「关闭/跳过/×/close」或小按钮，再确认它属于一个
// 覆盖 ≥55% 屏、且不在 rootView 内的浮层；浮层文案命中开屏或促销弹窗特征才动手。
// 这样不会把首页右上角的搜索/相机按钮误当成关闭键。
static NSMapTable *gFCOverlayTries = nil;

static BOOL FCCloseCandidateView(UIView *v) {
    if (!v || v.hidden || v.alpha < 0.05) return NO;
    NSString *cls = NSStringFromClass([v class]);
    if ([cls rangeOfString:@"NavigationBar"].location != NSNotFound ||
        [cls rangeOfString:@"TabBar"].location != NSNotFound) return NO;
    // v73：右上角任意 UIControl 也可能是促销入口，不能当作关闭按钮触发。
    // 无文案的图形关闭按钮走 FCTriggerOverlayClose 直接隐藏浮层。
    NSString *txt = @"";
    if ([v isKindOfClass:[UIButton class]]) txt = ((UIButton *)v).currentTitle ?: @"";
    else if ([v isKindOfClass:[UILabel class]]) txt = ((UILabel *)v).text ?: @"";
    NSString *all = [NSString stringWithFormat:@"%@ %@", txt, v.accessibilityLabel ?: @""];
    if ([all rangeOfString:@"关闭"].location != NSNotFound ||
        [all rangeOfString:@"跳过"].location != NSNotFound ||
        [all rangeOfString:@"×"].location != NSNotFound ||
        [all rangeOfString:@"✕"].location != NSNotFound ||
        [all rangeOfString:@"✖"].location != NSNotFound ||
        [all.lowercaseString rangeOfString:@"close"].location != NSNotFound ||
        [all.lowercaseString rangeOfString:@"skip"].location != NSNotFound) return YES;
    return NO;
}

static void FCTriggerOverlayClose(UIView *closeView, UIView *overlay) {
    UIView *cur = closeView; int g = 0;
    while (cur && g++ < 5) {
        if ([cur isKindOfClass:[UIControl class]]) {
            UIControl *c = (UIControl *)cur;
            if (c.enabled && !c.hidden) {
                [c sendActionsForControlEvents:UIControlEventTouchUpInside];
                return;
            }
        }
        cur = cur.superview;
    }
    // v73：accessibilityActivate 可能被自定义控件映射成业务跳转，别再盲调；
    // 已确认文案是关闭/跳过才触发 UIControl，其余一律直接隐藏浮层。
    // 手势关闭按钮：无法安全触发时直接隐藏浮层（暂停/点选时恢复）
    overlay.hidden = YES;
    if (!gFCOverlayHidden) gFCOverlayHidden = [NSHashTable weakObjectsHashTable];
    [gFCOverlayHidden addObject:overlay];
}

static void FCTryCloseOverlay(UIWindow *w) {
    if (!w || w.hidden || w.alpha < 0.01) return;
    if (FCAutoBlockSuspended()) return;
    CGFloat sw = [UIScreen mainScreen].bounds.size.width;
    CGFloat sh = w.bounds.size.height;
    UIView *rootView = w.rootViewController.view;
    NSMutableArray<UIView *> *seen = [NSMutableArray array];
    for (CGFloat y = 48; y <= 340; y += 26) {
        for (CGFloat x = sw - 20; x >= MAX(20, sw - 200); x -= 26) {
            UIView *h = [w hitTest:CGPointMake(x, y) withEvent:nil];
            if (!h || [seen containsObject:h]) continue;
            [seen addObject:h];
            UIView *closeView = nil, *cur = h;
            int g = 0;
            while (cur && cur != w && g++ < 7) {
                if (FCCloseCandidateView(cur)) { closeView = cur; break; }
                cur = cur.superview;
            }
            if (!closeView) continue;
            UIView *ov = nil, *c2 = closeView;
            g = 0;
            while (c2 && c2 != w && g++ < 12) {
                if (c2 != rootView && !(rootView && [rootView isDescendantOfView:c2])) {
                    CGRect r = [c2 convertRect:c2.bounds toView:nil];
                    if (r.size.width >= sw * 0.55 && r.size.height >= sh * 0.45) ov = c2;
                }
                c2 = c2.superview;
            }
            if (!ov) continue;
            if (!gFCOverlayTries) gFCOverlayTries = [NSMapTable weakToStrongObjectsMapTable];
            NSInteger tries = [[gFCOverlayTries objectForKey:ov] integerValue];
            if (tries >= 2) continue;
            NSArray *texts = FCTextsOf(ov);
            if (texts.count > 60) continue;
            BOOL splash = FCTextsAreSplash(texts);
            BOOL popup = !splash && FCTextsArePromoPopup(texts);
            if (!splash && !popup) continue;
            [gFCOverlayTries setObject:@(tries + 1) forKey:ov];
            FCTriggerOverlayClose(closeView, ov);
            if (splash) gFCSplashHits++; else gFCPopupHits++;
            CGRect or = [ov convertRect:ov.bounds toView:nil];
            FCLog(@"v60 自动关闭%@：%@ %.0fx%.0f (文案%lu)",
                  splash ? @"开屏" : @"弹窗", NSStringFromClass([ov class]),
                  or.size.width, or.size.height, (unsigned long)texts.count);
            return;
        }
    }
}

#pragma mark - v40/v41：DX 高度规格归零（唯一能真正减高度的入口）
// 注意：这几个函数必须放在 #ifdef FC_DEEP_HOOKS 之外——扫描阶段在 A/Pure 档也会调用，
// 定义若留在 Deep 段内，A 档会报 "function has internal linkage but is not defined"(DL4 坑)。

// v41：重排从「同步执行」改成「弱引用入队 + 扫描 tick 统一执行」。
// v40 真机崩溃根因（.ips 铁证：objc_retain + 8 崩在 0x3fffffff，栈为
// cellForItemAtIndexPath → initializeRootView → 本插件）：
// 在 diffable update 的 cell 配置链上同步调 invalidateLayout，UIKit 正在做 insert
// 动画/预取 cell，重入布局把「正在初始化的 root」提前释放；随后 initializeRootView
// 继续用野指针调 setOriginalHeightSpec:，hook 第一行读关联对象就 retain 到垃圾指针。
// 现在 hook 里只入队，真正 invalidateLayout 挪到 0.12s 扫描 tick（runloop 边界、
// 不在任何 UIKit update 事务里）。弱引用表还自带「view 已释放即消失」的兜底。
static NSHashTable *gFCRelayoutViews = nil;   // 弱引用：view 被释放自动从表里消失，不会野指针

static void FCEnqueueRelayout(UIView *v) {
    if (!v || !v.superview) return;           // 已离树的没必要重排
    if (!gFCRelayoutViews) gFCRelayoutViews = [NSHashTable weakObjectsHashTable];
    if (gFCRelayoutViews.count > 32) [gFCRelayoutViews removeAllObjects];  // 上限，防长会话堆积
    [gFCRelayoutViews addObject:v];
}

// v41：真正的重排。只在扫描 tick 里调用——主线程、runloop 边界、绝不在 cell 配置期。
static void FCPerformPendingRelayout(void) {
    if (!gFCRelayoutViews.count) return;
    NSArray *snap = gFCRelayoutViews.allObjects;   // 已释放的 view 不会出现在这里
    [gFCRelayoutViews removeAllObjects];
    for (UIView *v in snap) {
        UIView *p = v.superview;
        int guard = 0;
        while (p && guard++ < 10) {
            if ([p isKindOfClass:[UICollectionView class]]) {
                @try {
                    UICollectionView *cv = (UICollectionView *)p;
                    if (cv.collectionViewLayout) [cv.collectionViewLayout invalidateLayout];
                    [cv setNeedsLayout];
                } @catch (NSException *e) { }
                break;
            }
            if ([p isKindOfClass:[UITableView class]]) {
                @try {
                    UITableView *tv = (UITableView *)p;
                    [tv beginUpdates];
                    [tv endUpdates];
                } @catch (NSException *e) { }
                break;
            }
            p = p.superview;
        }
    }
}

#pragma mark - v45：表格行高归零（Deep）——压0 只能藏内容，行高还在就是白块，这一层才真把位置还回来

// 真机证据（v44 诊断）：我的淘宝页「超级88领券中心」= MTDinamicXCell 0,501 430x142，
// 外层是 UITableViewCellContentView → 它是 UITableView 的一行。压0 只把内容藏了，
// 行高 142pt 由 tableView 的行高决定，所以「去掉了还是一片白」。
// 唯一合法的改法：让这个表的 delegate 对「被我们点名的行」返回高度 0。
// 约束：只碰 App 自己的 delegate 类（系统类一律跳过），且必须先验方法签名再替换实现
// （DM2 教训：setter/hook 拿错签名去调，ARC 会去 retain 寄存器残值 → 100% 崩）。
// 整段包在 FC_DEEP_HOOKS 里：Pure 档要保证 nm -u 看不到 method_setImplementation。
#ifdef FC_DEEP_HOOKS
static NSMapTable *gFCRowMarks = nil;               // UITableView(弱) → NSMutableSet<"sec,row">
static NSHashTable *gFCRowZeroCells = nil;          // 被点名归零的 cell（弱引用，释放自动消失）
static NSMutableDictionary *gFCRowOrigIMPs = nil;   // Method 指针 → NSValue(原 IMP)
static NSMutableSet *gFCRowHookedKeys = nil;        // 已接管的 "cls|sel"（只用于诊断计数）
static NSString *gFCRowProbe = nil;                 // v46：最近一次登记时的代理探针（诊断可见）

static CGFloat FCRowHeightTrampoline(id self, SEL _cmd, UITableView *tv, NSIndexPath *ip);

static BOOL FCRowIsMarked(UIView *tv, NSIndexPath *ip) {
    if (!tv || !ip || !gFCRowMarks) return NO;
    NSMutableSet *s = [gFCRowMarks objectForKey:tv];
    if (!s.count) return NO;
    return [s containsObject:[NSString stringWithFormat:@"%ld,%ld",
                              (long)ip.section, (long)ip.row]];
}

// 【关键】原 IMP 必须按 **Method 指针**存，不能按类名存。
// 若 heightForRow 定义在 delegate 的父类里，method_setImplementation 改的是父类那份实现；
// 此时若按「子类名」存原 IMP，父类的其它实例进 trampoline 就查不到 → 回退成默认值 → 别的表全乱。
// 按 Method 指针存：任何实例都能用它自己类链上解析出的同一个 Method 指针查到原实现。
static IMP FCOrigRowIMPFor(id self, SEL sel) {
    if (!gFCRowOrigIMPs) return NULL;
    Method m = class_getInstanceMethod(object_getClass(self), sel);
    if (!m) return NULL;
    NSValue *v = [gFCRowOrigIMPs objectForKey:[NSValue valueWithPointer:(void *)m]];
    return v ? (IMP)v.pointerValue : NULL;
}

// 替换实现：只有「这个表 + 这个 indexPath」被点名过才返回 0，其它一律交还原实现。
// 这样即使多个页面共用同一个 delegate 类也不会被误伤。
static CGFloat FCRowHeightTrampoline(id self, SEL _cmd, UITableView *tv, NSIndexPath *ip) {
    if (FCSystemHookOn() && FCRowIsMarked(tv, ip)) return 0.0;
    IMP orig = FCOrigRowIMPFor(self, _cmd);
    if (!orig) return UITableViewAutomaticDimension;
    return ((CGFloat (*)(id, SEL, UITableView *, NSIndexPath *))orig)(self, _cmd, tv, ip);
}

// v46：找到「真正定义了这个方法」的类——用于判断能不能碰。
// 系统类（UIKit）里的实现绝对不能改：那会影响全 App 所有表格。
static Class FCDefiningClassOf(Class cls, SEL sel) {
    Class c = cls;
    int guard = 0;
    while (c && guard++ < 16) {
        unsigned int n = 0;
        Method *list = class_copyMethodList(c, &n);
        BOOL found = NO;
        if (list) {
            for (unsigned int i = 0; i < n; i++)
                if (method_getName(list[i]) == sel) { found = YES; break; }
            free(list);
        }
        if (found) return c;
        c = class_getSuperclass(c);
    }
    return Nil;
}

static BOOL FCIsSystemClassName(NSString *n) {
    return [n hasPrefix:@"UI"] || [n hasPrefix:@"NS"] || [n hasPrefix:@"_UI"] ||
           [n hasPrefix:@"WK"] || [n hasPrefix:@"CA"] || [n hasPrefix:@"__"];
}

// v46：自动行高表格的兜底——self-sizing 的行高由 cell 的
// systemLayoutSizeFittingSize:withHorizontalFittingPriority:verticalFittingPriority: 算出来。
// 被我们点名的 cell 直接返回高度 0，行就塌了（不依赖 delegate 实现 heightForRow）。
static CGSize FCRowSizeTrampoline(id self, SEL _cmd, CGSize size, float hp, float vp) {
    if (FCSystemHookOn() && gFCRowZeroCells && [gFCRowZeroCells containsObject:self]) {
        return CGSizeMake(size.width, 0);   // 被点名的行：高度算成 0，行自然塌掉
    }
    IMP orig = FCOrigRowIMPFor(self, _cmd);
    if (!orig) {
        // v47：本方法是用 class_addMethod 加在 App 类上的，没有「原 IMP」可查——
        // 直接用父类（系统 UITableViewCell）的实现，注意只是**调用**它，没有改它。
        Class sup = class_getSuperclass(object_getClass(self));
        if (sup) orig = class_getMethodImplementation(sup, _cmd);
    }
    if (!orig) return size;
    return ((CGSize (*)(id, SEL, CGSize, float, float))orig)(self, _cmd, size, hp, vp);
}

// v47：真机 v46 的取证——代理 MTTableViewHolder 没有 heightForRow、rowH=-1(automatic)，
// 而 MTDinamicXCell 自己**没有**重写 systemLayoutSizeFittingSize（定义在 UITableViewCell）。
// 于是「改 delegate 行高」和「改已有实现」两条路都走不通，行高永远塌不了，压完就留一块白。
// v49：通用「换实现」安装器——验过参数个数与返回类型才动手（DM2 教训）。
static BOOL FCHookGeneric(Class cls, SEL sel, IMP tramp, NSUInteger argc, char retFirst);
static CGFloat FCUITableHeightTrampoline(id self, SEL _cmd, NSIndexPath *ip);
static id FCLayoutAttrTrampoline(id self, SEL _cmd, NSIndexPath *ip);
static NSArray *FCLayoutAttrsInRectTrampoline(id self, SEL _cmd, CGRect rect);
static CGSize FCCollectionSizeTrampoline(id self, SEL _cmd, UICollectionView *cv,
                                         UICollectionViewLayout *lay, NSIndexPath *ip);

static void FCHookRowSizeSel(Class cls, SEL sel);   // v47：前向声明（下面是新增方法，定义在它之后）

// 解法：给 App 自己的 cell 类**新增**一个同名方法（class_addMethod），此时父类（系统）
// 的实现一个字都没动，只是子类有了自己的版本：被点名的实例返回 0 高，其它实例原样转给父类。
static void FCEnsureCellSizeHook(Class cellCls) {
    if (!cellCls) return;
    if (FCIsSystemClassName(NSStringFromClass(cellCls))) return;
    SEL sel = @selector(systemLayoutSizeFittingSize:withHorizontalFittingPriority:verticalFittingPriority:);
    if (!gFCRowHookedKeys) gFCRowHookedKeys = [NSMutableSet set];
    NSString *key = [NSString stringWithFormat:@"%s|%s",
                     class_getName(cellCls), sel_getName(sel)];
    if ([gFCRowHookedKeys containsObject:key]) return;
    // ① 该类自己已有实现（App 自定义）→ 直接换实现（原来的 IMP 会被存下来）
    Class defCls = FCDefiningClassOf(cellCls, sel);
    if (defCls == cellCls) {
        FCHookRowSizeSel(cellCls, sel);
        return;
    }
    // ② 只有父类（系统）有 → 给子类新增一份，不动系统实现
    Method base = class_getInstanceMethod([UITableViewCell class], sel);
    if (!base) return;
    const char *types = method_getTypeEncoding(base);
    if (!types) return;
    if (class_addMethod(cellCls, sel, (IMP)FCRowSizeTrampoline, types)) {
        [gFCRowHookedKeys addObject:key];
        FCLog(@"行高归零：已给 %@ 新增尺寸方法（父类实现未改动）", NSStringFromClass(cellCls));
    }
}

static void FCHookRowSizeSel(Class cls, SEL sel) {
    if (!cls) return;
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    if (!gFCRowOrigIMPs) gFCRowOrigIMPs = [NSMutableDictionary dictionary];
    NSValue *mkey = [NSValue valueWithPointer:(void *)m];
    if ([gFCRowOrigIMPs objectForKey:mkey]) return;
    const char *enc = method_getTypeEncoding(m);
    if (!enc) return;
    @try {
        NSMethodSignature *sig = [NSMethodSignature signatureWithObjCTypes:enc];
        if (!sig || sig.numberOfArguments != 5) return;
        if ([sig methodReturnType][0] != '{') return;           // 返回结构体(CGSize)
        if ([sig getArgumentTypeAtIndex:2][0] != '{') return;   // CGSize
    } @catch (NSException *e) { return; }
    IMP orig = method_getImplementation(m);
    [gFCRowOrigIMPs setObject:[NSValue valueWithPointer:orig] forKey:mkey];
    method_setImplementation(m, (IMP)FCRowSizeTrampoline);
    if (!gFCRowHookedKeys) gFCRowHookedKeys = [NSMutableSet set];
    [gFCRowHookedKeys addObject:[NSString stringWithFormat:@"%s|%s",
                                 class_getName(cls), sel_getName(sel)]];
    FCLog(@"行高归零：已接管 %@ 的 %@", NSStringFromClass(cls), NSStringFromSelector(sel));
}

static void FCHookRowHeightSel(Class cls, SEL sel) {
    if (!cls) return;
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    if (!gFCRowOrigIMPs) gFCRowOrigIMPs = [NSMutableDictionary dictionary];
    NSValue *mkey = [NSValue valueWithPointer:(void *)m];
    if ([gFCRowOrigIMPs objectForKey:mkey]) return;   // 这份实现已经接管过（含“父类已接管”）
    const char *enc = method_getTypeEncoding(m);
    if (!enc) return;
    @try {
        NSMethodSignature *sig = [NSMethodSignature signatureWithObjCTypes:enc];
        if (!sig || sig.numberOfArguments != 4) return;
        char ret = [sig methodReturnType][0];
        if (ret != 'd' && ret != 'f') return;                       // 必须返回 CGFloat
        if ([sig getArgumentTypeAtIndex:2][0] != '@') return;        // UITableView *
        if ([sig getArgumentTypeAtIndex:3][0] != '@') return;        // NSIndexPath *
    } @catch (NSException *e) { return; }
    IMP orig = method_getImplementation(m);
    [gFCRowOrigIMPs setObject:[NSValue valueWithPointer:orig] forKey:mkey];
    method_setImplementation(m, (IMP)FCRowHeightTrampoline);
    if (!gFCRowHookedKeys) gFCRowHookedKeys = [NSMutableSet set];
    [gFCRowHookedKeys addObject:[NSString stringWithFormat:@"%s|%s",
                                 class_getName(cls), sel_getName(sel)]];
    FCLog(@"行高归零：已接管 %@ 的 %@", NSStringFromClass(cls), NSStringFromSelector(sel));
}

// 把一个 cell 的所在行登记为「高度 0」，并装上代理钩子 + 触发一次重排。
static void FCMarkRowZero(UIView *cell) {
    // v57：系统 hook 关闭时不登记，避免开关关闭后仍改行高；下次开启需重新点选。
    if (!FCSystemHookOn()) return;
    if (!cell) return;
    // v73：只有「整行/整项」才允许归零行高；只压内部卡片/文字时保留正常行高，
    // 避免整屏商品流塌陷成空白。
    if (![cell isKindOfClass:[UITableViewCell class]] &&
        ![cell isKindOfClass:[UICollectionViewCell class]]) return;
    UITableViewCell *rc = [cell isKindOfClass:[UITableViewCell class]]
        ? (UITableViewCell *)cell : FCEnclosingRowCell(cell);
    if (!rc) { FCMarkCollectionItem(cell); return; }   // v49：不在表格里 → 试集合视图
    UITableView *tv = nil;
    UIView *p = rc.superview;
    int g = 0;
    while (p && g++ < 8) {
        if ([p isKindOfClass:[UITableView class]]) { tv = (UITableView *)p; break; }
        p = p.superview;
    }
    if (!tv) { FCMarkCollectionItem(cell); return; }
    NSIndexPath *ip = [tv indexPathForCell:rc];
    if (!ip) return;   // 还不在可见区，别登记（indexPath 会错位）
    if (!gFCRowMarks) gFCRowMarks = [NSMapTable weakToStrongObjectsMapTable];
    if (!gFCRowZeroCells) gFCRowZeroCells = [NSHashTable weakObjectsHashTable];
    NSMutableSet *s = [gFCRowMarks objectForKey:tv];
    if (!s) { s = [NSMutableSet set]; [gFCRowMarks setObject:s forKey:tv]; }
    [s addObject:[NSString stringWithFormat:@"%ld,%ld", (long)ip.section, (long)ip.row]];
    [gFCRowZeroCells addObject:rc];
    id d = tv.delegate;
    NSString *dn = d ? NSStringFromClass(object_getClass(d)) : @"nil";
    SEL hSel = @selector(tableView:heightForRowAtIndexPath:);
    SEL eSel = @selector(tableView:estimatedHeightForRowAtIndexPath:);
    BOOL hasH = d && [d respondsToSelector:hSel];
    BOOL hasE = d && [d respondsToSelector:eSel];
    if (d) {
        Class dc = object_getClass(d);
        if (FCIsSystemClassName(dn)) {
            FCLog(@"行高归零：表格代理是系统类 %@，跳过", dn);
        } else {
            if (hasH) FCHookRowHeightSel(dc, hSel);
            if (hasE) FCHookRowHeightSel(dc, eSel);
        }
    }
    // v46 兜底：代理没实现 heightForRow（表格是 self-sizing）时，改 cell 自己的
    // systemLayoutSizeFittingSize: 让这一行算出 0 高。只碰「App 自己定义」的实现，系统类不碰。
    Class cellCls = object_getClass(rc);
    SEL sSel = @selector(systemLayoutSizeFittingSize:withHorizontalFittingPriority:verticalFittingPriority:);
    Class defCls = FCDefiningClassOf(cellCls, sSel);
    FCEnsureCellSizeHook(cellCls);
    BOOL sizeHooked = [gFCRowHookedKeys containsObject:
        [NSString stringWithFormat:@"%s|%s", class_getName(cellCls), sel_getName(sSel)]];
    // v49：开关打开时，直接对 UITableView 自己的行高方法下手（公开 + 私有各试一次）
    if (FCSystemHookOn()) {
        BOOL h1 = FCHookGeneric([UITableView class], @selector(heightForRowAtIndexPath:),
                                (IMP)FCUITableHeightTrampoline, 3, 'd');
        BOOL h2 = FCHookGeneric([UITableView class], @selector(_heightForRowAtIndexPath:),
                                (IMP)FCUITableHeightTrampoline, 3, 'd');
        // 日志限次：登记会随滚动反复发生，NSLog 刷屏没意义，前 3 次足够判断装没装上
        static NSUInteger sFCSysHookLogs = 0;
        if (sFCSysHookLogs < 3) {
            sFCSysHookLogs++;
            FCLog(@"系统hook：表格行高 公开=%@ 私有=%@",
                  h1 ? @"装" : @"无", h2 ? @"装" : @"无");
        }
        (void)h1; (void)h2;
    }
    gFCRowProbe = [NSString stringWithFormat:
        @"代理=%@ h=%@ e=%@ rowH=%.0f | cell=%@ 尺寸钩子=%@%@",
        dn, hasH ? @"有" : @"无", hasE ? @"有" : @"无", tv.rowHeight,
        NSStringFromClass(cellCls), sizeHooked ? @"装" : @"无",
        defCls ? [NSString stringWithFormat:@"(定义=%@)", NSStringFromClass(defCls)] : @"(未定义)"];
    FCLog(@"行高归零登记 %ld,%ld %@", (long)ip.section, (long)ip.row, gFCRowProbe);
    FCEnqueueRelayout(rc);
}

// ---------- v49：系统 hook（实验，默认关） ----------

static BOOL FCHookGeneric(Class cls, SEL sel, IMP tramp, NSUInteger argc, char retFirst) {
    if (!cls || !tramp) return NO;
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return NO;
    if (!gFCRowOrigIMPs) gFCRowOrigIMPs = [NSMutableDictionary dictionary];
    NSValue *mkey = [NSValue valueWithPointer:(void *)m];
    if ([gFCRowOrigIMPs objectForKey:mkey]) return YES;   // 已接管
    const char *enc = method_getTypeEncoding(m);
    if (!enc) return NO;
    @try {
        NSMethodSignature *sig = [NSMethodSignature signatureWithObjCTypes:enc];
        if (!sig || sig.numberOfArguments != argc) return NO;
        if ([sig methodReturnType][0] != retFirst) return NO;
    } @catch (NSException *e) { return NO; }
    IMP orig = method_getImplementation(m);
    [gFCRowOrigIMPs setObject:[NSValue valueWithPointer:orig] forKey:mkey];
    method_setImplementation(m, tramp);
    if (!gFCRowHookedKeys) gFCRowHookedKeys = [NSMutableSet set];
    [gFCRowHookedKeys addObject:[NSString stringWithFormat:@"%s|%s",
                                 class_getName(cls), sel_getName(sel)]];
    FCLog(@"系统hook：已接管 %@ 的 %@", NSStringFromClass(cls), NSStringFromSelector(sel));
    return YES;
}

// UITableView 行高（公开 heightForRowAtIndexPath: 与私有 _heightForRowAtIndexPath: 共用）
// v49：装了 hook 也要**每次查开关**——老大的要求是「开关兜底」，关掉必须立刻恢复，
// 不能等到重启。开关关着就完全原样转发，和没装 hook 一样。
static CGFloat FCUITableHeightTrampoline(id self, SEL _cmd, NSIndexPath *ip) {
    IMP orig = FCOrigRowIMPFor(self, _cmd);
    if (FCSystemHookOn() && FCRowIsMarked((UIView *)self, ip)) return 0.0;
    if (!orig) return UITableViewAutomaticDimension;
    return ((CGFloat (*)(id, SEL, NSIndexPath *))orig)(self, _cmd, ip);
}

// UICollectionViewLayout 的 item 属性——把被登记项的尺寸高度改成 0
static id FCLayoutAttrTrampoline(id self, SEL _cmd, NSIndexPath *ip) {    IMP orig = FCOrigRowIMPFor(self, _cmd);
    if (!orig) return nil;
    id a = ((id (*)(id, SEL, NSIndexPath *))orig)(self, _cmd, ip);
    if (!FCSystemHookOn()) return a;   // v49：开关关掉 → 原样返回
    if (!a || ![a isKindOfClass:[UICollectionViewLayoutAttributes class]]) return a;
    UICollectionView *cv = nil;
    if ([self isKindOfClass:[UICollectionViewLayout class]])
        cv = ((UICollectionViewLayout *)self).collectionView;
    if (!cv || !FCRowIsMarked((UIView *)cv, ip)) return a;
    UICollectionViewLayoutAttributes *at = (UICollectionViewLayoutAttributes *)a;
    CGRect f = at.frame; f.size.height = 0; at.frame = f;
    CGSize sz = at.size; sz.height = 0; at.size = sz;
    return a;
}

// v49：**真正管用的入口**。UICollectionView 摆放 cell 用的是
// layoutAttributesForElementsInRect: 返回的数组，只改单个 item 的属性不影响实际布局
// （v49 第一版就只挂了这个，等于白挂）。这里批量把被登记项的高度抹成 0 并标记隐藏。
static NSArray *FCLayoutAttrsInRectTrampoline(id self, SEL _cmd, CGRect rect) {
    IMP orig = FCOrigRowIMPFor(self, _cmd);
    if (!orig) return @[];
    NSArray *arr = ((NSArray *(*)(id, SEL, CGRect))orig)(self, _cmd, rect);
    if (!FCSystemHookOn() || ![arr isKindOfClass:[NSArray class]]) return arr;
    UICollectionView *cv = nil;
    if ([self isKindOfClass:[UICollectionViewLayout class]])
        cv = ((UICollectionViewLayout *)self).collectionView;
    if (!cv || !gFCRowMarks) return arr;
    NSMutableSet *marks = [gFCRowMarks objectForKey:cv];
    if (!marks.count) return arr;
    for (UICollectionViewLayoutAttributes *at in arr) {
        if (![at isKindOfClass:[UICollectionViewLayoutAttributes class]]) continue;
        NSIndexPath *ip = at.indexPath;
        if (!ip) continue;
        NSString *k = [NSString stringWithFormat:@"%ld,%ld", (long)ip.section, (long)ip.row];
        if (![marks containsObject:k]) continue;
        CGRect f = at.frame; f.size.height = 0; at.frame = f;
        CGSize sz = at.size; sz.height = 0; at.size = sz;
        at.hidden = YES;   // 双保险：高度压不下去时至少不显示
    }
    return arr;
}

// v49：第二条路——代理给的 item 尺寸。直接把被登记项算成 (0,0)：
// 单列满宽布局里等价于这一行不存在，后面的内容自动上移；多列网格里该格消失、后续补位。
static CGSize FCCollectionSizeTrampoline(id self, SEL _cmd, UICollectionView *cv,
                                         UICollectionViewLayout *lay, NSIndexPath *ip) {
    IMP orig = FCOrigRowIMPFor(self, _cmd);
    if (FCSystemHookOn() && FCRowIsMarked((UIView *)cv, ip)) return CGSizeMake(0, 0);
    if (!orig) return CGSizeZero;
    return ((CGSize (*)(id, SEL, id, id, NSIndexPath *))orig)(self, _cmd, cv, lay, ip);
}

// 集合视图里的 cell：登记 + （开关打开时）接管布局类的 item 属性方法
static void FCMarkCollectionItem(UIView *cell) {
    UICollectionViewCell *cc = nil;
    UIView *cur = cell; int g = 0;
    while (cur && g++ < 7) {
        if ([cur isKindOfClass:[UICollectionViewCell class]]) { cc = (UICollectionViewCell *)cur; break; }
        cur = cur.superview;
    }
    if (!cc) return;
    UICollectionView *cv = nil;
    UIView *p = cc.superview; g = 0;
    while (p && g++ < 8) {
        if ([p isKindOfClass:[UICollectionView class]]) { cv = (UICollectionView *)p; break; }
        p = p.superview;
    }
    if (!cv) return;
    NSIndexPath *ip = [cv indexPathForCell:cc];
    if (!ip) return;
    if (!gFCRowMarks) gFCRowMarks = [NSMapTable weakToStrongObjectsMapTable];
    if (!gFCRowZeroCells) gFCRowZeroCells = [NSHashTable weakObjectsHashTable];
    NSMutableSet *set = [gFCRowMarks objectForKey:cv];
    if (!set) { set = [NSMutableSet set]; [gFCRowMarks setObject:set forKey:cv]; }
    [set addObject:[NSString stringWithFormat:@"%ld,%ld", (long)ip.section, (long)ip.row]];
    [gFCRowZeroCells addObject:cc];
    NSString *layName = cv.collectionViewLayout
        ? NSStringFromClass([cv.collectionViewLayout class]) : @"nil";
    if (FCSystemHookOn() && cv.collectionViewLayout) {
        // v49：三条路一起挂，命中最广的那条就够用——
        // ①layoutAttributesForElementsInRect:（真正决定摆放，最可靠）
        // ②layoutAttributesForItemAtIndexPath:（单个查询入口）
        // ③代理的 sizeForItemAtIndexPath:（尺寸源头）
        BOOL ok1 = FCHookGeneric([cv.collectionViewLayout class],
                                 @selector(layoutAttributesForElementsInRect:),
                                 (IMP)FCLayoutAttrsInRectTrampoline, 3, '@');
        BOOL ok2 = FCHookGeneric([cv.collectionViewLayout class],
                                 @selector(layoutAttributesForItemAtIndexPath:),
                                 (IMP)FCLayoutAttrTrampoline, 3, '@');
        BOOL ok3 = NO;
        id dg = cv.delegate;
        NSString *dn = dg ? NSStringFromClass(object_getClass(dg)) : @"nil";
        SEL sizeSel = @selector(collectionView:layout:sizeForItemAtIndexPath:);
        if (dg && [dg respondsToSelector:sizeSel] && !FCIsSystemClassName(dn)) {
            ok3 = FCHookGeneric(object_getClass(dg), sizeSel,
                                (IMP)FCCollectionSizeTrampoline, 5, '{');
        }
        gFCRowProbe = [NSString stringWithFormat:
            @"集合=%@ 布局=%@ 系统hook=元素%@/单项%@/代理%@(代理=%@)",
            NSStringFromClass([cv class]), layName,
            ok1 ? @"装" : @"无", ok2 ? @"装" : @"无", ok3 ? @"装" : @"无", dn];
    } else {
        gFCRowProbe = [NSString stringWithFormat:@"集合=%@ 布局=%@ 系统hook=%@",
                       NSStringFromClass([cv class]), layName,
                       FCSystemHookOn() ? @"无布局" : @"关"];
    }
    FCEnqueueRelayout(cc);
}

// v46：撤销一行的归零登记（规则被删 / 记录还原时调用），并让表格重算行高。
// v49：同时支持集合视图（首页板块在 UICollectionView 里）。
static void FCUnmarkRowZero(UIView *cell) {
    if (!cell || !gFCRowMarks || !gFCRowMarks.count) return;
    UIView *rc = nil;
    UIView *cur = cell; int g = 0;
    while (cur && g++ < 8) {
        if ([cur isKindOfClass:[UITableViewCell class]] ||
            [cur isKindOfClass:[UICollectionViewCell class]]) { rc = cur; break; }
        cur = cur.superview;
    }
    if (!rc) return;
    UIView *host = nil;
    cur = rc.superview; g = 0;
    while (cur && g++ < 8) {
        if ([cur isKindOfClass:[UITableView class]] ||
            [cur isKindOfClass:[UICollectionView class]]) { host = cur; break; }
        cur = cur.superview;
    }
    if (!host) return;
    NSMutableSet *s = [gFCRowMarks objectForKey:host];
    if (!s) return;
    NSIndexPath *ip = nil;
    if ([host isKindOfClass:[UICollectionView class]])
        ip = [(UICollectionView *)host indexPathForCell:(UICollectionViewCell *)rc];
    else
        ip = [(UITableView *)host indexPathForCell:(UITableViewCell *)rc];
    if (ip) [s removeObject:[NSString stringWithFormat:@"%ld,%ld", (long)ip.section, (long)ip.row]];
    [gFCRowZeroCells removeObject:rc];
    if (!s.count) [gFCRowMarks removeObjectForKey:host];
    FCEnqueueRelayout(rc);
}

// 每轮校验：行号对应的 cell 换人了（数据刷新/复用）就撤销登记，防止把正常行压成 0。
static void FCPruneRowMarks(void) {
    if (!FCSystemHookOn()) {
        if (gFCRowMarks.count) [gFCRowMarks removeAllObjects];
        if (gFCRowZeroCells.count) [gFCRowZeroCells removeAllObjects];
        return;
    }
    if (!gFCRowMarks || !gFCRowMarks.count) return;
    NSMutableArray *deadTables = [NSMutableArray array];
    // v49：key 可能是 UITableView，也可能是 UICollectionView（首页板块在集合里）。
    // 旧写法一律发 cellForRowAtIndexPath:，集合类没有这个方法 → @catch 吞掉 → c=nil →
    // 登记**永远不会被撤销**，cell 一复用就把正常内容压成 0。必须按类型分开取。
    for (UIView *tv in gFCRowMarks.keyEnumerator) {
        if (!tv || !tv.superview) { [deadTables addObject:tv]; continue; }
        NSMutableSet *s = [gFCRowMarks objectForKey:tv];
        NSMutableSet *gone = [NSMutableSet set];
        for (NSString *k in [s copy]) {
            NSArray *p = [k componentsSeparatedByString:@","];
            if (p.count != 2) { [gone addObject:k]; continue; }
            NSIndexPath *ip = [NSIndexPath indexPathForRow:[p[1] integerValue]
                                                 inSection:[p[0] integerValue]];
            UIView *c = nil;
            @try {
                if ([tv isKindOfClass:[UICollectionView class]])
                    c = [(UICollectionView *)tv cellForItemAtIndexPath:ip];
                else if ([tv isKindOfClass:[UITableView class]])
                    c = [(UITableView *)tv cellForRowAtIndexPath:ip];
            } @catch (NSException *e) { c = nil; }
            if (!c) continue;                                   // 不在可见区，先留着
            if (![gFCRowZeroCells containsObject:c]) [gone addObject:k];   // 换人了 → 撤销
        }
        // v57：清理被复用到其它行/已离屏的 cell，避免旧 cell 继续按 0 高布局。
        if (gFCRowZeroCells.count) {
            NSMutableArray *stale = [NSMutableArray array];
            for (UIView *cell in [gFCRowZeroCells allObjects]) {
                if (![cell isDescendantOfView:tv]) continue;
                CGRect cr = [cell convertRect:cell.bounds toView:tv];
                if (!CGRectIntersectsRect(cr, tv.bounds)) continue;   // 离屏先留着
                NSIndexPath *cip = nil;
                @try {
                    if ([tv isKindOfClass:[UICollectionView class]] &&
                        [cell isKindOfClass:[UICollectionViewCell class]])
                        cip = [(UICollectionView *)tv indexPathForCell:(UICollectionViewCell *)cell];
                    else if ([tv isKindOfClass:[UITableView class]] &&
                             [cell isKindOfClass:[UITableViewCell class]])
                        cip = [(UITableView *)tv indexPathForCell:(UITableViewCell *)cell];
                } @catch (NSException *e) { cip = nil; }
                NSString *ck = cip ? [NSString stringWithFormat:@"%ld,%ld",
                                      (long)cip.section, (long)cip.row] : nil;
                if (!ck || ![s containsObject:ck]) [stale addObject:cell];
            }
            for (UIView *cell in stale) [gFCRowZeroCells removeObject:cell];
        }
        if (gone.count) [s minusSet:gone];
        if (!s.count) [deadTables addObject:tv];
    }
    for (UIView *tv in deadTables) [gFCRowMarks removeObjectForKey:tv];
}

// v76：一键恢复/暂停时清空所有行高与集合项归零登记，并让宿主列表重新取高度。
static void FCResetAllRowMarks(void) {
    if (gFCRowMarks.count) {
        for (UIView *host in [gFCRowMarks.keyEnumerator allObjects]) {
            @try {
                if ([host isKindOfClass:[UITableView class]])
                    [(UITableView *)host reloadData];
                else if ([host isKindOfClass:[UICollectionView class]])
                    [(UICollectionView *)host reloadData];
                [host setNeedsLayout];
            } @catch (NSException *e) { }
        }
        [gFCRowMarks removeAllObjects];
    }
    if (gFCRowZeroCells.count) [gFCRowZeroCells removeAllObjects];
}
#else
// Pure 档：零 hook，没有行高归零能力（FCRowZeroCapable 恒 NO），清理也就是空操作。
// v45：FCMarkRowZero 也必须有定义——只在前向声明区出现、定义落在 #ifdef 内，
// 是 v40 编译失败（-Wundefined-internal）的老坑（DL4），Pure 档必须有桩。
static void FCPruneRowMarks(void) { }
static void FCMarkRowZero(UIView *cell) { (void)cell; }
static void FCUnmarkRowZero(UIView *cell) { (void)cell; }
static void FCMarkCollectionItem(UIView *cell) { (void)cell; }
static void FCResetAllRowMarks(void) { }
#endif

// v40/v76：把被拦 DXRootView 的高度规格（originalHeightSpec）置 0，并安全保存旧规格。
// v76：只通过方法签名校验后的 getter 读取旧值，不用 KVC；没有 getter 时记录 NSNull，
// 恢复阶段用 nil 清除高度覆盖，避免一键恢复后仍留下 0 高度白框。
static void FCZeroDXHeightSpec(UIView *root) {
    if (!root) return;
    if (objc_getAssociatedObject(root, &kFCHeightZeroed)) return;   // 每个 root 只做一次
    SEL setter = @selector(setOriginalHeightSpec:);
    if (![root respondsToSelector:setter]) { gFCHeightZeroSkip++; return; }
    // v41：签名校验——参数必须是对象(@)，否则别拿 id 去调（结构体传值会毁栈）。
    NSMethodSignature *sig = [root methodSignatureForSelector:setter];
    if (!sig || sig.numberOfArguments < 3 || [sig getArgumentTypeAtIndex:2][0] != '@') {
        gFCHeightZeroSkip++;
        return;
    }
    id origSpec = [NSNull null];
    SEL getter = @selector(originalHeightSpec);
    if (root.window && [root respondsToSelector:getter]) {
        NSMethodSignature *gsig = [root methodSignatureForSelector:getter];
        if (gsig && gsig.numberOfArguments == 2 && [gsig methodReturnType][0] == '@') {
            @try {
                id v = ((id (*)(id, SEL))objc_msgSend)(root, getter);
                if (v) origSpec = v;
            } @catch (NSException *e) { }
        }
    }
    objc_setAssociatedObject(root, &kFCHeightOrigSpec, origSpec, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(root, &kFCHeightZeroed, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    @try {
        ((void (*)(id, SEL, id))objc_msgSend)(root, setter, @0);
        gFCHeightZeroOK++;
    } @catch (NSException *e) {
        gFCHeightZeroSkip++;
        FCLog(@"v41 高度规格置0失败: %@", e.reason);
        return;
    }
    FCEnqueueRelayout(root);
}

// v76：恢复被 FCZeroDXHeightSpec 置 0 的 DX 高度规格（规则删除/一键恢复/暂停时调用）。
static void FCRestoreDXHeightSpec(UIView *root) {
    if (!root) return;
    BOOL hadZero = objc_getAssociatedObject(root, &kFCHeightZeroed) != nil;
    id origSpec = objc_getAssociatedObject(root, &kFCHeightOrigSpec);
    SEL setter = @selector(setOriginalHeightSpec:);
    if (hadZero && [root respondsToSelector:setter]) {
        NSMethodSignature *sig = [root methodSignatureForSelector:setter];
        if (sig && sig.numberOfArguments >= 3 && [sig getArgumentTypeAtIndex:2][0] == '@') {
            id restore = (origSpec == (id)[NSNull null]) ? nil : origSpec;
            @try {
                ((void (*)(id, SEL, id))objc_msgSend)(root, setter, restore);
            } @catch (NSException *e) { }
        }
    }
    objc_setAssociatedObject(root, &kFCHeightZeroed, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(root, &kFCHeightOrigSpec, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (hadZero) FCEnqueueRelayout(root);
}

// v32：规则是否仍匹配这条记录（与 FCRestoreFlattenedIfNeeded 同口径）
static BOOL FCRecordRuleStillValid(FCFlattenRecord *rec, NSArray<NSString *> *rules) {
    NSString *rule = rec.rule;
    if (rule.length == 0) return NO;
    BOOL fingerprint = [rule hasPrefix:@"pos:"] || [rule hasPrefix:@"cls:"] ||
                       [rule hasPrefix:@"path:"] || [rule hasPrefix:@"sel:"] ||
                       [rule hasPrefix:@"tpl:"] || [rule hasPrefix:@"img:"] ||
                       [rule hasPrefix:@"#"] || [rule hasPrefix:@"."];
    for (NSString *r in rules) {
        if ([r isEqualToString:rule]) return YES;
        if (!fingerprint && ([r rangeOfString:rule].location != NSNotFound ||
                             [rule rangeOfString:r].location != NSNotFound)) return YES;
    }
    return NO;
}

// v32：强制把 view 压成 0 尺寸——frame.size=0 + alpha=0 + clipsToBounds=YES（防子视图溢出）。
// 只在 DX/布局引擎把 frame 改回非0时才重设，避免每轮无谓赋值触发 DX 内部 KVO。
static void FCForceZeroFrame(UIView *v) {
    if (!v) return;
    if (!v.hidden) {
        @try { v.hidden = YES; } @catch (NSException *e) { }
    }
    CGRect f = v.frame;
    if (f.size.width > 0.5 || f.size.height > 0.5)
        v.frame = CGRectMake(f.origin.x, f.origin.y, 0, 0);
    if (!v.clipsToBounds) v.clipsToBounds = YES;
    if (v.alpha > 0.01) v.alpha = 0;
}

// v73：只维持 hidden 抑制，不再每 0.12s 反复写 frame/alpha 触发 DX KVO 与重排卡顿。
static void FCMaintainZeroHidden(UIView *v) {
    if (!v) return;
    if (!v.hidden) {
        @try { v.hidden = YES; } @catch (NSException *e) { }
    }
}

// v32：还原一条压0记录到原始尺寸
static void FCRestoreZeroRecord(FCFlattenRecord *rec) {
    UIView *v = rec.view;
    if (!v) return;
    // v46：还原的同时撤销「行高归零」登记——否则规则删了、内容回来了，那一行还是 0 高度。
    FCUnmarkRowZero(v);
    if (v.hidden) {
        @try { v.hidden = NO; } @catch (NSException *e) { }
    }
    v.frame = rec.originalFrame;
    v.alpha = rec.originalAlpha;
    v.clipsToBounds = rec.originalClips;
    objc_setAssociatedObject(v, &kFCZeroRec, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(v, &kFCBlockedRoot, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    FCRestoreDXHeightSpec(v);
}

// v42/v74：点选/暂停专用——把自动拦截临时全部还原；
// v74：保留用户已点选规则压住的大块，不再让已确认隐藏的广告复现。
// 四张表一起清：用户规则塌陷(gFCFlattened) / 源头模板压0(gFCSourceZeroed) /
// 源头坑位外壳(gFCShellZeroed) / 几何空壳(gFRotorZeroed)。
// 存在意义（老大反馈「无法选择广告元素」的直接修法）：元素已经被自己挡掉了，
// 视觉上是空白、hitTest 也够不着，点选必然只能点到外层容器 → 永远选不中。
static void FCRestoreAllBlockedForPicking(BOOL includeUserRules) {
    NSMutableArray *tables = [NSMutableArray array];
    if (gFCFlattened) [tables addObject:gFCFlattened];
    if (gFCSourceZeroed) [tables addObject:gFCSourceZeroed];
    if (gFCShellZeroed) [tables addObject:gFCShellZeroed];
    if (gFRotorZeroed) [tables addObject:gFRotorZeroed];
    NSUInteger n = 0;
    for (NSMutableArray *tb in tables) {
        NSMutableArray *gone = [NSMutableArray array];
        for (FCFlattenRecord *rec in [tb copy]) {
            if (!includeUserRules && FCIsUserSelectedRule(rec.rule)) continue;
            @try {
                FCRestoreZeroRecord(rec);
                if (rec.view) rec.view.hidden = NO;   // 旧移除模式可能留了 hidden
                n++;
            } @catch (NSException *e) { }
            [gone addObject:rec];
        }
        [tb removeObjectsInArray:gone];
    }
    // v76：真正恢复页面（暂停/清规则/关内置）时，行高与集合项归零登记也必须一起撤销，
    // 否则 cell 仍被 trampoline 算成 0 高或保留空白槽位。
    if (includeUserRules) FCResetAllRowMarks();
    if (gFCBlockedSeen) [gFCBlockedSeen removeAllObjects];
    gFCBlockedUnique = 0;
    // v60：恢复自动关闭时隐藏的开屏/弹窗浮层
    if (gFCOverlayHidden) {
        for (UIView *ov in [gFCOverlayHidden allObjects]) {
            @try { ov.hidden = NO; } @catch (NSException *e) { }
        }
        [gFCOverlayHidden removeAllObjects];
    }
    // v42：同时清实例级「源头拦截」标记，否则还原了 frame 也还是空的：
    // setData/setTemplateItem hook 看到 kFCBlockedRoot 就直接 return，数据永远不灌进去。
    NSUInteger cleared = 0;
    if (gFCBlockedRoots) {
        for (UIView *r in [gFCBlockedRoots allObjects]) {
            @try {
                objc_setAssociatedObject(r, &kFCBlockedRoot, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                objc_setAssociatedObject(r, &kFCHeightZeroed, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                cleared++;
            } @catch (NSException *e) { }
        }
        [gFCBlockedRoots removeAllObjects];
    }
    FCLog(@"还原全部拦截：%lu 处视图 + %lu 个源头标记（gFCPaused=%d）",
          (unsigned long)n, (unsigned long)cleared, (int)gFCPaused);
}

// v75：一键恢复页面——清空规则、关内置、清所有压0/源头标记与隐藏视图，
// 再开拦截时从干净状态开始，解决旧实例残留标记导致「没规则仍隐藏搜索栏」。
static void FCResetAllBlocking(void) {
    FCSetUserRules(@[]);
    FCPruneRuleMeta(@[]);
    [[NSUserDefaults standardUserDefaults] setBool:YES forKey:FCBuiltinOffKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
    FCRestoreAllBlockedForPicking(YES);
    FCResetAllRowMarks();
    for (UIWindow *w in FCAllWindows()) {
        NSString *wc = NSStringFromClass([w class]);
        if ([wc isEqualToString:@"FCBadgeWindow"] || [wc isEqualToString:@"FCPanelWindow"] ||
            [wc isEqualToString:@"FCDiagWindow"]) continue;
        NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:w];
        NSUInteger idx = 0;
        while (idx < q.count && idx < 1600) {
            UIView *v = q[idx++];
            if (v.tag == 9527 || v.tag == 9528 || v.tag == 9529 || v.tag == 9530) continue;
            if (objc_getAssociatedObject(v, &kFCZeroRec) ||
                objc_getAssociatedObject(v, &kFCBlockedRoot) ||
                objc_getAssociatedObject(v, &kFCHeightZeroed)) {
                @try {
                    v.hidden = NO;
                    objc_setAssociatedObject(v, &kFCZeroRec, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    objc_setAssociatedObject(v, &kFCBlockedRoot, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    FCRestoreDXHeightSpec(v);
                } @catch (NSException *e) { }
            }
            for (UIView *sub in v.subviews) [q addObject:sub];
        }
    }
    if (gFCSourceZeroed) [gFCSourceZeroed removeAllObjects];
    if (gFCShellZeroed) [gFCShellZeroed removeAllObjects];
    if (gFRotorZeroed) [gFRotorZeroed removeAllObjects];
    if (gFCFlattened) [gFCFlattened removeAllObjects];
    if (gFCBlockedRoots) [gFCBlockedRoots removeAllObjects];
    FCInjectWebViews(YES);
    FCShowBadgeMsg(@"页面已恢复·规则已清空");
}

// v43：估算「被压掉的坑位高度合计」= 当前页面上留下了多少空白。
// 用途：老大一眼看到代价。压一个 155pt 的运营位就是 155pt 白，规则越多白越大。
// 去重口径：只累加「祖先没有压0记录」的节点，否则「源头容器 + 外层外壳」会算两遍。
static BOOL FCViewHasZeroedAncestor(UIView *v) {
    UIView *p = v.superview;
    int guard = 0;
    while (p && guard++ < 10) {
        if (objc_getAssociatedObject(p, &kFCZeroRec)) return YES;
        p = p.superview;
    }
    return NO;
}

static CGFloat FCWhiteSpaceEstimate(void) {
    CGFloat h = 0;
    NSMutableArray *tables = [NSMutableArray array];
    if (gFCFlattened) [tables addObject:gFCFlattened];
    if (gFCSourceZeroed) [tables addObject:gFCSourceZeroed];
    if (gFCShellZeroed) [tables addObject:gFCShellZeroed];
    if (gFRotorZeroed) [tables addObject:gFRotorZeroed];
    for (NSArray *tb in tables) {
        for (FCFlattenRecord *rec in tb) {
            if (!rec.zeroCollapsed || !rec.view) continue;
            if (!rec.view.window) continue;   // v47：已离树的不算留白（否则数字虚高）
            if (FCViewHasZeroedAncestor(rec.view)) continue;
            h += rec.originalFrame.size.height;
        }
    }
    return h;
}

// v32：每轮扫描开头重新施加所有压0压制——DX 引擎下一帧重设 frame 后由这里压回。
// 这是压0模式能对抗「重绘复现」的核心：节点一直在树里，扫描器每轮都能找到它。
static void FCReapplyAllZeroFrames(void) {
    // v73：预览/暂停期间让被压节点显形，松手/退出后再统一压制。
    BOOL suppressed = FCAutoBlockSuspended();
    // v73：频繁写 frame/alpha 会触发 DX/UIKit 每轮重排并造成界面卡顿；
    // 已压0的节点平时只维持 hidden，仅当宿主把 frame 改回非0（闪现）时才重压一次。
    BOOL rezeroAll = NO;
    static NSUInteger sFCHeavyTick = 0;
    if ((++sFCHeavyTick % 8) == 1) rezeroAll = YES;
    // v74：大块免压开启时，每轮统一把四张表中的「自动命中大块」还原 + 移除；
    // 用户点选规则对应的大块保留压制，避免已选广告复现或退出点选后又闪出来。
    BOOL bigBlockOn = FCBigBlockPassOn();
    if (bigBlockOn) {
        NSMutableArray *tables = [NSMutableArray array];
        if (gFCFlattened) [tables addObject:gFCFlattened];
        if (gFCSourceZeroed) [tables addObject:gFCSourceZeroed];
        if (gFCShellZeroed) [tables addObject:gFCShellZeroed];
        if (gFRotorZeroed) [tables addObject:gFRotorZeroed];
        NSUInteger restored = 0;
        for (NSMutableArray *tb in tables) {
            NSMutableArray *gone = [NSMutableArray array];
            for (FCFlattenRecord *rec in [tb copy]) {
                if (rec.originalFrame.size.height <= kFCBigBlockH) continue;
                if (FCIsUserSelectedRule(rec.rule)) continue;
                @try {
                    FCRestoreZeroRecord(rec);
                    if (rec.view) rec.view.hidden = NO;
                } @catch (NSException *e) { }
                [gone addObject:rec];
                restored++;
            }
            [tb removeObjectsInArray:gone];
        }
        if (restored) FCLog(@"大块免压：还原 %lu 处已压大位", (unsigned long)restored);
    }
    for (FCFlattenRecord *rec in gFCFlattened) {
        if (rec.zeroCollapsed && rec.view) {
            CGRect f = rec.view.frame;
            if (suppressed) {
                if (rec.view.hidden) { @try { rec.view.hidden = NO; } @catch (NSException *e) { } }
            } else if (rezeroAll && (f.size.width > 0.5 || f.size.height > 0.5 || rec.view.alpha > 0.01)) {
                FCForceZeroFrame(rec.view);
                gFCZeroApplied++;
            } else if (!suppressed) {
                FCMaintainZeroHidden(rec.view);
            }
        }
    }
    // v34：源头命中模板的 DXRootView 容器也每轮重压——对抗 DX 重设 frame。
    for (FCFlattenRecord *rec in gFCSourceZeroed) {
        if (rec.view) {
            CGRect f = rec.view.frame;
            if (suppressed) {
                if (rec.view.hidden) { @try { rec.view.hidden = NO; } @catch (NSException *e) { } }
            } else if (rezeroAll && (f.size.width > 0.5 || f.size.height > 0.5 || rec.view.alpha > 0.01)) {
                FCForceZeroFrame(rec.view);
                gFCZeroApplied++;
            } else if (!suppressed) {
                FCMaintainZeroHidden(rec.view);
            }
        }
    }
    // v37：源头坑位外层空壳 cell 每轮重压——UICollectionView 复用会重设 cell 的 frame/alpha。
    for (FCFlattenRecord *rec in gFCShellZeroed) {
        if (rec.view) {
            CGRect f = rec.view.frame;
            if (suppressed) {
                if (rec.view.hidden) { @try { rec.view.hidden = NO; } @catch (NSException *e) { } }
            } else if (rezeroAll && (f.size.width > 0.5 || f.size.height > 0.5 || rec.view.alpha > 0.01)) {
                FCForceZeroFrame(rec.view);
                gFCZeroApplied++;
            } else if (!suppressed) {
                FCMaintainZeroHidden(rec.view);
            }
        }
    }
    // v38：轮播空壳 cell 每轮重压——同样对抗 UICollectionView 复用重设 frame。
    for (FCFlattenRecord *rec in gFRotorZeroed) {
        if (rec.view) {
            CGRect f = rec.view.frame;
            if (suppressed) {
                if (rec.view.hidden) { @try { rec.view.hidden = NO; } @catch (NSException *e) { } }
            } else if (rezeroAll && (f.size.width > 0.5 || f.size.height > 0.5 || rec.view.alpha > 0.01)) {
                FCForceZeroFrame(rec.view);
                gFCZeroApplied++;
            } else if (!suppressed) {
                FCMaintainZeroHidden(rec.view);
            }
        }
    }
}

// v16：检查已塌陷的 view——规则还在就保持移除，规则删了就插回原位（可逆）
// v32：压0模式规则失效时用 FCRestoreZeroRecord 还原 frame，旧移除模式仍走插回。
static void FCRestoreFlattenedIfNeeded(NSArray<NSString *> *rules) {
    if (!gFCFlattened.count) return;
    NSMutableArray *gone = [NSMutableArray array];
    for (FCFlattenRecord *rec in gFCFlattened) {
        BOOL still = FCRecordRuleStillValid(rec, rules);
        if (rec.zeroCollapsed) {
            // 压0模式：规则还在则保持；失效则还原（view 已从树里被移除也还原）
            if (!still || !rec.view) [gone addObject:rec];
            continue;
        }
        if (!still || !rec.superview) [gone addObject:rec];
    }
    for (FCFlattenRecord *rec in gone) {
        if (rec.zeroCollapsed) {
            FCRestoreZeroRecord(rec);
        } else if (rec.superview) {
            NSUInteger i = MIN(rec.index, rec.superview.subviews.count);
            [rec.superview insertSubview:rec.view atIndex:i];
            rec.view.hidden = NO;
            if ([rec.superview isKindOfClass:NSClassFromString(@"UIStackView")])
                [rec.superview setNeedsLayout];
        }
        [gFCFlattened removeObject:rec];
    }
}

// v50：把「几何认领」自动升级成「模板认领」。
// 老大 v49 原话「部分元素刷新还是会恢复，页面会显示下再消失」——这两个症状是同一件事：
//   · 只有 pos 规则时，只能靠扫描 tick 压 → DX 每次重建都先渲染出内容、0.12s 后才被压掉 → 闪
//   · pos 靠几何匹配（容差 ±7/±14/±20pt）→ 布局一移位（某板块消失导致整体上移）就失配 → 恢复
// 拿到模板名追加 tpl: 规则后，`setTemplateItem:` hook 在**渲染前**就 return，新实例同样被拦，
// 于是既不闪也不恢复。v73：此函数已停用，禁止自动追加 tpl: 模板规则。
static void FCMaybeUpgradeRuleToTpl(UIView *target, NSString *hitRule) {
    (void)target; (void)hitRule;
    // v73：禁止自动追加 tpl:——一次点选/一次命中只对应一条用户规则，杜绝规则暴涨与大面积误杀。
}

static void FCApplyNativeRules(void) {
    NSArray *rules = FCEffectiveRules();   // v11：用户规则 + 内置运营广告关键词
    if (!gFCFlattened) gFCFlattened = [NSMutableArray array];
    FCRestoreFlattenedIfNeeded(rules);     // v16：规则删了的塌陷元素插回原位
    FCPruneSourceZeros();                  // v34：源头压0复用自愈——模板变了就还原，防误伤正常卡片
    FCPruneBlockedCellShells();            // v37：外壳 cell 复用自愈——坑位内容恢复正常就还原外壳
    FCPruneRotorCells();                   // v38：轮播空壳自愈——内部冒出正常文字就还原（独立口径）
    FCReapplyAllZeroFrames();              // v32：每轮重新压制——对抗 DX 重设 frame
    FCRefreshSearchRects();                // v51：刷新本轮「输入控件」矩形，供搜索框保护用
    CGFloat sh = [UIScreen mainScreen].bounds.size.height;
    static char kHiddenByFC;
    for (UIWindow *w in FCAllWindows()) {
        NSString *wc = NSStringFromClass([w class]);
        if ([wc isEqualToString:@"FCBadgeWindow"] || [wc isEqualToString:@"FCPanelWindow"] || [wc isEqualToString:@"FCDiagWindow"]) continue;
        if (w.hidden || w.alpha < 0.01) continue;
        // v7：绝不扫描系统弹窗/键盘/文字特效 window，否则把 UIAlertController 内容也隐藏
        if ([wc hasPrefix:@"UIStatusBar"] || [wc hasPrefix:@"UITextEffects"] ||
            [wc hasPrefix:@"UIRemoteKeyboard"] ||
            [wc hasPrefix:@"UIAlert"] || [wc hasPrefix:@"_UI"]) continue;
        UIViewController *wr = w.rootViewController;
        if ([wr isKindOfClass:[UIAlertController class]]) continue;
        NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:w];
        NSUInteger idx = 0;
        while (idx < q.count && idx < 1400) {
            UIView *v = q[idx++];
            if (v.tag == 9527 || v.tag == 9528 || v.tag == 9529 || v.tag == 9530) continue;
            // v75：搜索栏/输入框整枝硬保护——即使规则/内置残留，也绝不隐藏搜索栏。
            if (FCViewInSearchBar(v)) {
                for (UIView *sub in v.subviews) [q addObject:sub];
                continue;
            }
            NSString *vcls = NSStringFromClass([v class]);
            // v34：源头模板压0——hook 触发时容器可能还没布局，故在扫描阶段「有尺寸、在树里」时补压。
            // 判定逻辑封装在 FCZeroSourceRootIfBlocked（定义在 bridge/tpl 判定之后），内部幂等。
            if ([v isKindOfClass:NSClassFromString(@"DXRootView")]) {
                FCZeroSourceRootIfBlocked(v);
                // v37：源头拦截(kFCBlockedRoot)或源头压0(kFCZeroRec)命中的 root → 向上塌陷承载它的
                // AliIFDXCollectionViewCell 空壳（内容没了但 cell 仍占满宽高度=白块）。
                // 只认 DXRootView 级标记：商品流 recommend_* 无此痕迹，绝不误伤。
                if (objc_getAssociatedObject(v, &kFCBlockedRoot) ||
                    objc_getAssociatedObject(v, &kFCZeroRec)) {
                    FCZeroBlockedCellShell(v);
                    // v40：压子视图只删内容不减高度（v35/v39 两版商品流起点都在 y≈590 铁证），
                    // 真正的 480pt 高度由 DX 高度规格/宿主 item 决定。这里从布局源头归零：
                    // 高度规格置 0 + 通知宿主 collection 重排，让容器自己塌下去。
                    FCZeroDXHeightSpec(v);
                }
            }
            // v40：v39 的「几何空壳」压0 已证实无效（压子视图不减高度）且会误伤正常运营位，
            // 用常量开关停用（代码与自愈保留，便于回退）。白块改由 FCZeroDXHeightSpec 从布局层解决。
            if (gFCRotorEnabled) FCZeroRotorCellIfEmpty(v);
            // v32：已被本插件压0的元素——每轮重新压制已由 FCReapplyAllZeroFrames 统一处理，
            // 这里直接跳过命中判定，避免 alpha=0/frame=0 的元素反复计数或误判，但仍下钻子视图。
            if (objc_getAssociatedObject(v, &kFCZeroRec)) {
                for (UIView *sub in v.subviews) [q addObject:sub];
                continue;
            }
            // v7：遇到系统弹窗视图整枝跳过（不隐藏、不下钻）
            if ([v isKindOfClass:[UIAlertController class]] ||
                [vcls hasPrefix:@"UIAlert"] || [vcls hasPrefix:@"_UIAlert"]) continue;

            // v9：被本插件隐藏过的 view——只有「当初命中的规则已被删除」才恢复显示。
            // v7 旧做法(FCTextsOf重判)有致命 bug：hidden view 的文字根本读不到 → 每轮都误判失效→立刻恢复。
            id stored = objc_getAssociatedObject(v, &kHiddenByFC);
            if (stored && v.hidden) {
                NSString *ruleUsed = [stored isKindOfClass:[NSString class]] ? stored : nil;
                BOOL stillValid = NO;
                if (ruleUsed.length) {
                    for (NSString *r in rules) {
                        if ([r isEqualToString:ruleUsed] ||
                            [r rangeOfString:ruleUsed].location != NSNotFound ||
                            [ruleUsed rangeOfString:r].location != NSNotFound) { stillValid = YES; break; }
                    }
                }
                if (!stillValid) {
                    v.hidden = NO;
                    objc_setAssociatedObject(v, &kHiddenByFC, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                }
                // 命中规则仍在 → 保持隐藏，但继续下钻子视图
                for (UIView *sub in v.subviews) [q addObject:sub];
                continue;
            }

            CGRect r = [v convertRect:v.bounds toView:nil];
            if (v.hidden) { for (UIView *sub in v.subviews) [q addObject:sub]; continue; }
            // v23 紧急修黑屏：v22 让「用户硬命中」绕过全部闸门（含 height>50%屏），
            // 结果点选存的 cls: 祖先链规则命中页面根容器 → 整块塌陷 → 整页黑屏（真机原17）。
            // 大容器闸门必须无条件生效——这是防黑屏底线，任何规则都不得移除半屏以上的 view。
            // v46：但 v23 的写法是「高>50%屏 **或** 宽>95%屏」，宽度单独一条就跳 →
            // **所有满宽容器（我的淘宝每个板块都是 430pt 满宽，如 430x142 的领券中心）
            // 任何规则都命中不了**，表现为「点选时藏起来了、退出点选又原样回来」（真机 v45）。
            // 改成「超高，或又宽又高」才跳：单满宽但矮（<35%屏）不可能是页面根，也不会造成黑屏。
            {
                CGFloat sw0 = [UIScreen mainScreen].bounds.size.width;
                BOOL tooWide = r.size.width > sw0 * 0.95;
                if (r.size.height > sh * 0.5 || (tooWide && r.size.height > sh * 0.35)) {
                    for (UIView *sub in v.subviews) [q addObject:sub];
                    continue;
                }
            }
            // v22：小元素（height<18 / width<40）若被用户明确点选的规则硬命中，仍允许隐藏，
            // 解决真机 130x17 的「领券中心」被跳过的问题。内置词不算硬命中。
            BOOL userHardHit = NO;
            for (NSString *rule in rules) {
                if (FCIsBuiltinAdKey(rule)) continue;
                if (rule.length >= 5 && [rule isEqualToString:vcls]) { userHardHit = YES; break; }
                if (FCRuleMatchesFingerprint(rule, vcls, r, [UIScreen mainScreen].bounds.size.width, sh)) {
                    userHardHit = YES; break;
                }
                if (FCViewMatchesPathRule(v, rule)) { userHardHit = YES; break; }   // v52
            }
            if (!userHardHit && (r.size.width < 40 || r.size.height < 18)) {
                for (UIView *sub in v.subviews) [q addObject:sub];
                continue;
            }
            if ([vcls rangeOfString:@"TabBar"].location != NSNotFound ||
                [vcls rangeOfString:@"NavigationBar"].location != NSNotFound) {
                for (UIView *sub in v.subviews) [q addObject:sub];
                continue;
            }
            NSArray *texts = FCTextsOf(v);
            // v73：@@ 例外白名单——命中例外就保留元素（含祖先保护）。
            if (FCHasException(v, texts, r, vcls)) {
                for (UIView *sub in v.subviews) [q addObject:sub];
                continue;
            }
            BOOL hit = NO;
            NSString *hitRule = nil;
            BOOL builtinHit = NO;
            BOOL classHardHit = NO;   // v15：类名硬证据命中，跳过文案闸门
            // v7：class 名改为「精确相等」匹配（子串匹配会让 Cell/Label 命中整页同类）
            for (NSString *rule in rules) {
                if (rule.length >= 5 && [rule isEqualToString:vcls]) { hit = YES; hitRule = rule; break; }
                // v13：元素指纹 cls:/pos:——图片型运营位（无文字）靠类名+屏幕位置命中
                if (FCRuleMatchesFingerprint(rule, vcls, r, [UIScreen mainScreen].bounds.size.width, sh)) {
                    hit = YES; hitRule = rule; break;
                }
                // v52：结构指纹 path:容器类>目标类——跨版本/跨 App 最稳的一维
                if (FCViewMatchesPathRule(v, rule)) { hit = YES; hitRule = rule; break; }
            }
            // v15：内置运营组件类（诊断实证）——按类名精确命中，不受文案/闸门影响
            if (!hit && FCBuiltinEnabled()) {
                for (NSString *bc in FCBuiltinAdClasses()) {
                    if ([vcls rangeOfString:bc].location != NSNotFound) {
                        hit = YES; hitRule = bc; builtinHit = YES; classHardHit = YES; break;
                    }
                }
            }
            if (!hit) for (NSString *s in texts) {
                for (NSString *rule in rules) {
                    if (FCRuleMatchesText(rule, s)) {
                        hit = YES; hitRule = rule;
                        builtinHit = FCIsBuiltinAdKey(rule);
                        break;
                    }
                }
                if (hit) break;
            }
            if (hit) {
                // v51：内容保护——命中矩形里含真·输入控件就绝不压。
                // 这是「搜索框被误压」的最后一道硬闸门：哪怕规则矩形把搜索框整条包进去了
                // （真机那条 pos:0.000,0.115,1.000,0.197 高 184pt 就是这种），也一律不动。
                // 与几何保护区互补：几何拦「点选时误存」，内容拦「已存的规则命中」。
                if (FCRectContainsSearchField(r)) {
                    gFCSearchGuardSkips++;
                    if (!gFCSearchGuardSeen) gFCSearchGuardSeen = [NSHashTable weakObjectsHashTable];
                    if (![gFCSearchGuardSeen containsObject:v]) {
                        [gFCSearchGuardSeen addObject:v];
                        FCLog(@"输入控件保护：跳过 %@ %.0fx%.0f @y%.0f（规则 %@）",
                              vcls, r.size.width, r.size.height, r.origin.y,
                              hitRule.length ? hitRule : @"-");
                    }
                    for (UIView *sub in v.subviews) [q addObject:sub];
                    continue;
                }
                // v73：顶部保护区已取消——顶部运营条/导航区一律按用户点选规则处理。
                (void)r;
                // v11：内置关键词命中时加严格尺寸闸门——绝不让「包含 banner 的大卡片」整块消失
                if (builtinHit && !classHardHit && (r.size.height > sh * 0.30 || r.size.width < 90 || texts.count > 16)) {
                    // v42：计数去重——同一节点每轮都会走到这里，旧写法让「挡」每 tick 上涨。
                    // 弱表按节点记一次，数字才代表「被闸门挡下的节点数」而非「挡了多少轮」。
                    gFCBuiltinBlocked++;
                    if (!gFCBlockedSeen) gFCBlockedSeen = [NSHashTable weakObjectsHashTable];
                    if (![gFCBlockedSeen containsObject:v]) {
                        [gFCBlockedSeen addObject:v];
                        gFCBlockedUnique++;
                    }
                    for (UIView *sub in v.subviews) [q addObject:sub];
                    continue;
                }
                gFCNativeHits++;
                if (builtinHit) gFCBuiltinHits++;
                // v25：塌陷移除整块卡片外壳——真机命中文字 label 后只删 label，外层带背景
                // 的卡片容器还在 → 留白方块。改为移除 FCCardShellForHide 找到的整块卡片。
                // 用记录表保住 view（否则释放），规则删除时 FCRestoreFlattenedIfNeeded 插回。
                UIView *target = FCCardShellForHide(v);
                // v60：内置文案命中 → 尽量隐藏整块小卡片（底部浮层 banner 等），
                // 只压掉文字 label 的话背景和按钮还在。
                if (builtinHit && !classHardHit) {
                    UIView *box = FCCardContainerFrom(v, YES);
                    if (box && box != v) {
                        CGRect br = [box convertRect:box.bounds toView:nil];
                        CGFloat sw0 = [UIScreen mainScreen].bounds.size.width;
                        if (br.size.height <= sh * 0.30 && br.size.width <= sw0 + 1) target = box;
                    }
                }
                // v45：命中点若是落在表格行里，升级成「整行」再压——只压那行文字的话，
                // 文字没了、行高 142pt 还在，浮标显示「规则命中 1」但页面上一片白
                // （老大连着几版反馈「去不掉」的真身）。守卫：行不能太高、不能塞满正常内容。
                // v50：集合项同样要升级——首页双列卡片（201x265 / 201x333）在
                // AliIFCollectionView 里，只压内部子视图的话 item 尺寸不动，一样留白。
                // 集合项阈值放到 40% 屏（真机 333pt/932=35.7%，30% 会漏掉）。
                // v73：扫描阶段不再升级整行/整项——命中哪块就压哪块，避免整行商品/导航被连带压掉留白。
                (void)FCEnclosingRowIsOverreach;
                (void)FCEnclosingRowItemCell;
                // v43：大块免压——超过阈值就不压，整枝也不再往下扫（否则压一堆小的同样留白）
                {
                    CGRect tr = target ? [target convertRect:target.bounds toView:nil] : CGRectZero;
                    if (FCShouldSkipBigBlockFor(tr, target, hitRule)) {
                        FCLog(@"大块免压(规则): %@ %.0fpt > %.0f",
                              NSStringFromClass([target class]), tr.size.height, kFCBigBlockH);
                        continue;
                    }
                }
                UIView *targetParent = target.superview;   // v26：移除后用于空壳父容器判定
                BOOL alreadyFlattened = NO;
                for (FCFlattenRecord *rec in gFCFlattened) if (rec.view == target) { alreadyFlattened = YES; break; }
                if (target.superview && !alreadyFlattened) {
                    FCFlattenRecord *rec = [FCFlattenRecord new];
                    rec.view = target;
                    rec.superview = target.superview;
                    rec.index = [target.superview.subviews indexOfObject:target];
                    rec.rule = hitRule ?: @"";
                    // v32：压0塌陷——节点留在视图树，只把尺寸压成0，DX 重绘由每轮 FCReapplyAllZeroFrames 压回。
                    // 关键：不再 removeFromSuperview（那会让扫描器找不到节点、且 DX 重建复现）。
                    rec.zeroCollapsed = YES;
                    rec.originalFrame = target.frame;
                    rec.originalAlpha = target.alpha;
                    rec.originalClips = target.clipsToBounds;
                    [gFCFlattened addObject:rec];
                    objc_setAssociatedObject(target, &kFCZeroRec, rec, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    FCForceZeroFrame(target);
                    gFCZeroApplied++;
                    // v45：压的是整行就登记行高归零——否则内容没了、行高还在 = 白块
                    FCMarkRowZero(target);
                    // v50：顺手把这枚节点背后的模板名抓出来存成 tpl 规则——下一次重建
                    // 就由 setTemplateItem: 在渲染前拦掉，不再「显示下再消失 / 刷新又恢复」
                    FCMaybeUpgradeRuleToTpl(target, hitRule);
                    // v26：若父容器被删空（只剩背景无文字），连同空壳一起移除，消除留白框
                    FCRemoveEmptyShellIfNeeded(targetParent, hitRule);
                    // 父视图是 stack/collection 时触发布局重算，下方元素自动补齐
                    if ([targetParent isKindOfClass:NSClassFromString(@"UIStackView")] ||
                        [targetParent isKindOfClass:[UIScrollView class]]) [targetParent setNeedsLayout];
                } else {
                    // v32：无父视图时兜底——仍用压0（不 remove），保持与压0模式一致的可逆性
                    FCFlattenRecord *rec = [FCFlattenRecord new];
                    rec.view = target; rec.rule = hitRule ?: @""; rec.zeroCollapsed = YES;
                    rec.originalFrame = target.frame; rec.originalAlpha = target.alpha;
                    rec.originalClips = target.clipsToBounds;
                    [gFCFlattened addObject:rec];
                    objc_setAssociatedObject(target, &kFCZeroRec, rec, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    FCForceZeroFrame(target);
                    gFCZeroApplied++;
                }
            }
            for (UIView *sub in v.subviews) [q addObject:sub];
        }
    }
}

// v47：清掉「视图已经不在窗口里」的压0记录。
// 为什么必须清：rec.view 是强引用 → 被压过的 DX cell 被复用完离树后，记录仍攥着它，
// 越积越多（真机 v46 诊断里 311 条），于是浮标「压」一直涨、留白估算也虚高。
// 只按「是否还在窗口里」判断，合理：真需要的节点下一轮扫描会重新压并重建记录。
static void FCPruneDeadFlattenRecords(void) {
    if (!gFCFlattened.count) return;
    NSMutableArray *dead = [NSMutableArray array];
    for (FCFlattenRecord *rec in gFCFlattened) {
        UIView *v = rec.view;
        if (!v || !v.window) { [dead addObject:rec]; continue; }
        // v48：离屏幕超过一屏的也清掉——滚动列表里会被一直压、记录只增不减
        // （真机 v47：1428 条记录，远超一屏能显示的节点数）。滚回来时扫描会重新压。
        CGRect wr = v.window.bounds;
        CGRect r = [v convertRect:v.bounds toView:nil];
        if (r.origin.y > CGRectGetMaxY(wr) + wr.size.height ||
            CGRectGetMaxY(r) < -wr.size.height) [dead addObject:rec];
    }
    // v73：硬上限，防止复杂页面峰值内存无限增长
    if (gFCFlattened.count > 160) {
        NSUInteger excess = gFCFlattened.count - 160;
        for (NSUInteger i = 0; i < excess && i < gFCFlattened.count; i++)
            [dead addObject:gFCFlattened[i]];
    }
    if (dead.count) {
        for (FCFlattenRecord *rec in dead) {
            if (rec.view && objc_getAssociatedObject(rec.view, &kFCZeroRec) == rec)
                objc_setAssociatedObject(rec.view, &kFCZeroRec, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        [gFCFlattened removeObjectsInArray:dead];
    }
}

static void FCScanOnce(void) {
    // v42：暂停拦截 / 点选冻结期间完全不扫——不压0、不隐藏、不拦模板。
    // 这是「无法选择广告元素」的根治：不扫就不会把用户想点的那块压掉。
    if (FCAutoBlockSuspended()) { gFCWindows = FCAllWindows().count; return; }
    NSArray *windows = FCAllWindows(); gFCWindows = windows.count;
    static NSUInteger sFCOverlayTick = 0;
    BOOL overlayTick = (++sFCOverlayTick % 2) == 0;   // v60：约 0.25s 检查一次全屏浮层
    for (UIWindow *w in windows) {
        if (!w || w.hidden || w.alpha < 0.01) continue;
        NSString *wc = NSStringFromClass([w class]);
        if ([wc isEqualToString:@"FCBadgeWindow"] || [wc isEqualToString:@"FCPanelWindow"] || [wc isEqualToString:@"FCDiagWindow"]) continue;
        if ([wc hasPrefix:@"UIStatusBar"] || [wc hasPrefix:@"UITextEffects"] ||
            [wc hasPrefix:@"UIRemoteKeyboard"] ||
            [wc hasPrefix:@"_UI"] || [wc isEqualToString:@"_UITouchEffectWindow"]) continue;
        // v57：窗口级文本只在没有根 VC 或丰巢（内置词表诊断）时才递归收集，
        // 避免每个窗口/每个 tick 对整棵视图树重复 FCTextsOf（复杂页面接近 O(N²)）。
        UIViewController *rootVC = w.rootViewController;
        NSArray *wtexts = nil;
        if (!rootVC || FCPackForCurrentApp() == FCPackFengchao) {
            wtexts = FCTextsOf(w);
            if (FCTextsAreOperationAd(wtexts)) gFCOpEvidence++;
        }
        BOOL splash = wtexts ? FCTextsAreSplash(wtexts) : NO;
        UIViewController *vc = rootVC; int guard = 0;
        while (vc && guard++ < 12) {
            NSString *cls = NSStringFromClass([vc class]);
            NSInteger tried = [[gFCAttempts objectForKey:vc] integerValue];
            if (!FCIsExcludedClass(cls) && tried < 4) {
                NSArray *vtexts = FCTextsOf(vc.view);
                BOOL splashVC = FCTextsAreSplash(vtexts);
                BOOL adScene = FCClassIsAd(cls) || FCTextsAreAd(vtexts) || splashVC || splash;
                if (adScene) {
                    gFCEvidences++;
                    [gFCAttempts setObject:@(tried + 1) forKey:vc];
                // v73：仅为真实开屏（跳过广告/倒计时）允许坐标兜底；
                // 促销弹窗/普通运营页绝不允许按坐标点右上角，避免误触「进入会场」等跳转。
                FCCloseAd(vc, w, splash || splashVC, splash || splashVC);
                    break;
                }
            }
            vc = vc.presentedViewController;
        }
        if (w.subviews.count > 1) {
            UIView *mainView = w.rootViewController.view;
            for (UIView *s in [w.subviews copy]) {
                if (s == mainView || s.tag == 9527 || s.tag == 9528) continue;
                NSString *sc = NSStringFromClass([s class]); NSArray *st = FCTextsOf(s);
                if (FCClassIsAd(sc) || FCTextsAreAd(st) || FCTextsAreSplash(st)) {
                    [s removeFromSuperview]; if (FCTextsAreSplash(st)) gFCSplashHits++;
                }
            }
        }
        if (overlayTick) FCTryCloseOverlay(w);
    }
    FCApplyNativeRules();
    // v45：行高归零登记的自愈——行号对应的 cell 换人了（数据刷新/复用）就撤销，避免压掉正常行
    FCPruneRowMarks();
    // v47：清掉失效压0记录——否则「压」的数字只涨不跌（记录攥着已离树的 DX cell）
    FCPruneDeadFlattenRecords();
    // v48：每 40 轮（约 5 秒）做一次规则自愈——把旧版本攒下的「满宽且>1/3屏」的 pos 规则清掉，
    // 这类规则一条就能压掉几十个节点（真机 v47：13 条规则、1428 条压0记录）
    static NSUInteger sFCSanitizeTick = 0;
    if ((++sFCSanitizeTick % 40) == 1) FCSanitizeUserRules();
    // v41：把本 tick 里入队的宿主重排放到扫描末尾统一做——定时器回调里执行，
    // 不在任何 UIKit update 事务中，避免 v40 那种「cell 配置期重入布局 → 野指针」闪退。
    FCPerformPendingRelayout();
}

#pragma mark - 找触点下最底层 view / 原生容器

// v73：iOS 窗口与视图层级说明（点选必须按这个顺序，否则会「选中整个屏幕」）：
//   1. UIWindow 由 windowLevel 决定前后；同层级由 UIApplication.windows / scene.windows 顺序决定；
//      FCAllWindows() 已完成「高 windowLevel 在前、同层级后加入在前」的排序。
//   2. 窗口内部 subviews 数组是「后→前」，hitTest 必须逆序（index 大到小）先命中上层兄弟；
//      命中后还要继续检查该兄弟的子视图，直到叶子——这等价于系统 -[UIView hitTest:withEvent:]。
//   3. 真正可点选的广告窗口：主 Window 内的 DXRootView / 运营卡片 / 弹窗浮层；
//      最外层 UILayoutContainerView / 根 VC.view 尺寸接近整屏，绝不是广告目标。
//   4. 空壳 WKWebView（满屏、DOM 空）会盖住 DX 内容，需要穿透到同坐标下的真实业务 view。
static BOOL FCWindowIsPickable(UIWindow *w) {
    if (!w || w.hidden || w.alpha < 0.01 || !w.isUserInteractionEnabled) return NO;
    NSString *wc = NSStringFromClass([w class]);
    if ([wc isEqualToString:@"FCBadgeWindow"] || [wc isEqualToString:@"FCPanelWindow"] ||
        [wc isEqualToString:@"FCDiagWindow"]) return NO;
    if ([wc hasPrefix:@"UIStatusBar"] || [wc hasPrefix:@"UITextEffects"] ||
        [wc hasPrefix:@"UIRemoteKeyboard"] || [wc hasPrefix:@"_UI"] ||
        [wc rangeOfString:@"Input"].location != NSNotFound ||
        [wc rangeOfString:@"Keyboard"].location != NSNotFound) return NO;
    if (@available(iOS 13.0, *)) {
        if (w.windowScene && w.windowScene.screen != [UIScreen mainScreen]) return NO;
    } else if (w.screen && w.screen != [UIScreen mainScreen]) {
        return NO;
    }
    return YES;
}

static UIView *FCHitViewInWindow(UIWindow *w, CGPoint screenP) {
    CGPoint wp = [w convertPoint:screenP fromWindow:nil];
    if (!CGRectContainsPoint(w.bounds, wp)) return nil;
    // v73：严格按 UIKit -[UIView hitTest:withEvent:] 的递归顺序：
    // subviews 逆序（前→后）先查最上层兄弟，命中后再下钻它的子视图，直到叶子才返回。
    // v71 用栈遍历且一进循环就 return，在根容器就提前退出 → 报「未命中元素」。
    return FCHitRecursive(w, w, wp, 0);
}

static UIView *FCHitRecursive(UIView *v, UIWindow *window, CGPoint windowPoint, NSUInteger depth) {
    if (!v || depth > 80) return nil;
    if (v.hidden || v.alpha < 0.05 ||
        v.tag == 9527 || v.tag == 9528 || v.tag == 9529 || v.tag == 9530) return nil;
    NSString *vc = NSStringFromClass([v class]);
    // v76：系统容器只禁止「返回自身」，绝不能剪掉子树——丰巢根视图就是 UILayoutContainerView，
    // 旧代码整枝剪掉会直接报「未命中元素」。
    BOOL skipSelf = ([vc isEqualToString:@"UILayoutContainerView"] ||
                     [vc rangeOfString:@"UITransitionView"].location != NSNotFound);
    CGPoint lp = [v convertPoint:windowPoint fromView:window];
    if (!CGRectContainsPoint(v.bounds, lp)) return nil;
    for (UIView *sub in [v.subviews reverseObjectEnumerator]) {
        UIView *hit = FCHitRecursive(sub, window, windowPoint, depth + 1);
        if (hit) return hit;
    }
    if (skipSelf) return nil;
    // 文字/图片虽然 userInteractionEnabled=NO，但它们是广告的真实叶节点，允许命中。
    if (v != window && !v.userInteractionEnabled &&
        !([v isKindOfClass:[UILabel class]] || [v isKindOfClass:[UIImageView class]])) {
        // 宿主自定义视图即使关闭交互也可能是广告内容（DX/Flutter/RN 常用），
        // 只有系统私有容器才拒绝作为叶节点返回。
        if ([vc hasPrefix:@"UI"] || [vc hasPrefix:@"_UI"] || [vc hasPrefix:@"NS"]) return nil;
    }
    return v;
}

static UIWindow *FCPickWindowAtPoint(CGPoint screenP) {
    for (UIWindow *w in FCAllWindows()) {
        if (!FCWindowIsPickable(w)) continue;
        CGPoint wp = [w convertPoint:screenP fromWindow:nil];
        if (!CGRectContainsPoint(w.bounds, wp)) continue;
        return w;
    }
    return nil;
}

static UIView *FCHitViewAtPoint(CGPoint p) {
    // v76：逐窗口向下尝试，空壳/透明高层窗口没有命中时继续找下面的业务窗口，
    // 不再因为最上层窗口 hitTest 返回 nil 就报「未命中元素」。
    UIWindow *topWindow = nil;
    UIView *found = nil;
    for (UIWindow *w in FCAllWindows()) {
        if (!FCWindowIsPickable(w)) continue;
        CGPoint wp = [w convertPoint:p fromWindow:nil];
        if (!CGRectContainsPoint(w.bounds, wp)) continue;
        UIView *f = FCHitViewInWindow(w, p);
        if (f && f != w) { topWindow = w; found = f; break; }
    }
    if (!found) return nil;
    // v24：穿透空壳 WKWebView——真机淘宝满屏 WKWebView(frame 0,0 430x932, DOM空)的内部
    // WKScrollView 会盖住真正的 DX 运营位，导致点选判成 H5、JS 拾取失败、降级又被 webInternal
    // 拦死。若 hit 在 WK 内部，收集同坐标下所有深层 view，优先取引擎为 DX/RN/Flutter 的宿主
    // view 替换 hit；找不到则保持原样（真 H5 页面下面没有 DX view，不受影响）。
    NSString *hitCls = found ? NSStringFromClass([found class]) : @"";
    BOOL hitIsWK = [hitCls hasPrefix:@"WK"] || [hitCls rangeOfString:@"WebView"].location != NSNotFound;
    if (hitIsWK) {
        // v42：穿透放宽。旧逻辑只认 DX/RN/Flutter/小程序四种引擎的宿主，淘宝首页
        // 满屏空壳 WKWebView（frame 0,0 430x932，DOM 空）下面若没有这四种 view、
        // 或者它们已被压成 0 尺寸，就退不出去 → 走网页通道 → 报「网页拾取失败」，
        // 表现为「无法选择广告元素」。现在分两档：
        //   ①优先：引擎是动态化的宿主（最准，规则存得对）；
        //   ②兜底：任意非 WK、非系统私有、尺寸正常的业务 view，取层级最深的一个。
        UIView *bestEngine = nil; NSUInteger bestEngineDepth = 0;
        UIView *bestAny = nil;    NSUInteger bestAnyDepth = 0;
        CGFloat scrArea = [UIScreen mainScreen].bounds.size.width *
                          [UIScreen mainScreen].bounds.size.height;
        NSMutableArray<UIView *> *st = [NSMutableArray arrayWithObject:topWindow];
        NSMutableArray<NSNumber *> *dps = [NSMutableArray arrayWithObject:@0];
        while (st.count) {
            UIView *v = st.lastObject; [st removeLastObject];
            NSUInteger d = dps.lastObject.unsignedIntegerValue; [dps removeLastObject];
            if (v.hidden || v.alpha < 0.05 ||
                v.tag == 9527 || v.tag == 9528 || v.tag == 9529 || v.tag == 9530) continue;
            CGRect vr = [v convertRect:v.bounds toView:nil];
            CGPoint vlp = [v convertPoint:p fromView:nil];
            if (!CGRectContainsPoint(v.bounds, vlp)) continue;
            NSString *vc = NSStringFromClass([v class]);
            BOOL vIsWK = [vc hasPrefix:@"WK"] || [vc rangeOfString:@"WebView"].location != NSNotFound;
            BOOL priv = [vc hasPrefix:@"_UI"] || [vc hasPrefix:@"UIInput"] || [vc hasPrefix:@"UIKeyboard"] ||
                        [vc isEqualToString:@"UILayoutContainerView"];
            if (!vIsWK) {
                FCEngine e = FCEngineOfClass(vc);
                if (e == FCEngineDX || e == FCEngineRN || e == FCEngineFlutter || e == FCEngineMiniApp) {
                    if (d >= bestEngineDepth) { bestEngine = v; bestEngineDepth = d; }
                }
                // 兜底候选：尺寸真实存在、不占满屏（占满屏基本是页面根容器）、非系统私有
                BOOL realSize = vr.size.width >= 8 && vr.size.height >= 8;
                BOOL notRoot = vr.size.width < [UIScreen mainScreen].bounds.size.width * 0.92 ||
                               vr.size.height < [UIScreen mainScreen].bounds.size.height * 0.92;
                if (!priv && realSize && notRoot && vr.size.width * vr.size.height < scrArea * 0.85 &&
                    d >= bestAnyDepth) { bestAny = v; bestAnyDepth = d; }
            }
            for (UIView *sv in v.subviews) { [st addObject:sv]; [dps addObject:@(d + 1)]; }
        }
        if (bestEngine) found = bestEngine;
        else if (bestAny) found = bestAny;
    }
    return found;
}

// v73：从触点叶节点向上逐级找「最小完整广告窗口/卡片」。
// 原则：优先停在真正承载广告的容器（DXRootView / cell / 自定义卡片），
// 不许一路爬到整屏根容器；宽度可以满宽（淘宝运营位都满宽），但高度必须是卡片级。
static UIView *FCCardContainerFrom(UIView *hit, BOOL allowWideMatch) {
    (void)allowWideMatch;
    if (!hit) return nil;
    CGFloat sw = [UIScreen mainScreen].bounds.size.width;
    CGFloat sh = [UIScreen mainScreen].bounds.size.height;
    UIView *best = hit;
    UIView *cur = hit;
    for (int depth = 0; cur && cur.superview && depth < 10; depth++) {
        UIView *sup = cur.superview;
        NSString *cls = NSStringFromClass([sup class]);
        if ([sup isKindOfClass:[UIWindow class]] ||
            [cls isEqualToString:@"UILayoutContainerView"] ||
            [cls rangeOfString:@"UITransitionView"].location != NSNotFound ||
            [cls rangeOfString:@"TabBar"].location != NSNotFound ||
            [cls rangeOfString:@"NavigationBar"].location != NSNotFound ||
            [cls hasPrefix:@"UIInput"] || [cls hasPrefix:@"UIKeyboard"] ||
            [cls hasPrefix:@"_UI"]) break;
        CGRect sr = [sup convertRect:sup.bounds toView:nil];
        // 整屏根容器 / 接近整屏的页面底板：绝不能作为广告窗口
        if (sr.size.width >= sw * 0.92 && sr.size.height >= sh * 0.50) break;
        if (sr.size.width < 60 || sr.size.height < 20) break;
        if (sr.size.height > sh * 0.45) break;
        if (FCRectContainsSearchField(sr)) break;
        // 只要这个祖先仍像一块独立广告卡片（高度合理、没有塞入整个页面），就取更外一层
        NSUInteger texts = FCTextsOf(sup).count;
        if (texts > 20) break;
        best = sup;
        // 命中明确的广告/动态化容器就停，避免继续向上合并多块卡片
        if ([sup isKindOfClass:NSClassFromString(@"DXRootView")] ||
            [sup isKindOfClass:[UITableViewCell class]] ||
            [sup isKindOfClass:[UICollectionViewCell class]]) break;
        cur = sup;
    }
    return best;
}

// v26：删除目标——只删「命中内容自身」，不再猜外层大容器。
// 真机教训（v25/v26 猜容器整块删）：诊断显示命中✓的元素仍在树里可见 → 我们删的是猜出来的
// DX 外层容器，而阿里 DX 动态化引擎下一帧就重绘恢复，进入「删→重绘→再删」打架状态，
// 表现为留白框/时有时无。正解：删命中元素自身（粒度精确、不碰 DX 管理的容器）。
// 仅当命中元素很小（高<40，通常是个文字 label）时，连同它的直接父容器一起删——
// 直接父容器粒度适中，既吃掉小 label 的外壳，又不会猜到会被重绘的大卡片。
static UIView *FCCardShellForHide(UIView *hit) {
    return hit;   // 默认：删命中自身。空壳父容器清理交给下方的 FCRemoveEmptyShellIfNeeded。
}

// v73：手动点选范围内是否含正常业务内容。
// 以点选红框为基准：面积比点选卡片大 40% 以上、或子视图文字明显更多，
// 说明再往上是页面板块/整行容器，按它写规则会造成大面积误杀。
static BOOL FCEnclosingRowIsOverreach(UIView *card, UIView *rowItem) {
    if (!card || !rowItem || card == rowItem) return NO;
    CGRect cr = [card convertRect:card.bounds toView:nil];
    CGRect rr = [rowItem convertRect:rowItem.bounds toView:nil];
    if (cr.size.width <= 0 || cr.size.height <= 0) return NO;
    CGFloat areaRatio = (rr.size.width * rr.size.height) / (cr.size.width * cr.size.height);
    if (areaRatio > 1.4) return YES;
    NSUInteger cardTexts = FCTextsOf(card).count;
    NSUInteger rowTexts = FCTextsOf(rowItem).count;
    if (rowTexts > cardTexts + 3) return YES;
    return NO;
}

// v33：删掉命中元素后，压掉它上方变成「空壳」的坑位容器——专治 secondfloor 大白块。
// 【v32 漏判根因】v32 只查直接父一层、且高度上限 30%屏；真机大白块约 35%屏(325pt)、
// 且命中文字往往隔了 2~3 层容器才到撑高度的坑位 → 两个条件都把它挡在外面，于是
// 「文字压0了、坑位容器还占着一大块高度」= 截图里搜索栏下方的纯白空白。
// 【v33 改法】从 removedFrom 向上最多 3 层逐层判空壳，高度上限放宽到 45%屏；
// 但黑屏底线不破：①仍远低于 50%屏硬闸门；②必须真·空壳（自身无文字 + 可见子 view≤1
// 且子 view 有实际尺寸）；③遇 TabBar/NavigationBar/UIWindow/非空壳容器立即停，
// 绝不猜到页面根容器。满足则压0（节点留树、每轮重压），下方内容自然补齐。
static void FCRemoveEmptyShellIfNeeded(UIView *removedFrom, NSString *rule) {
    // v73：彻底停用空壳父容器猜压——它是「点小块、生效后拦大片」和留白块的直接来源。
    (void)removedFrom; (void)rule;
    return;
#if 0
    UIView *p = removedFrom;
    CGFloat sh = [UIScreen mainScreen].bounds.size.height;
    CGFloat sw = [UIScreen mainScreen].bounds.size.width;
    for (int up = 0; p && up < 3; up++) {
        if ([p isKindOfClass:[UIWindow class]]) break;
        NSString *pcls = NSStringFromClass([p class]);
        if ([pcls rangeOfString:@"TabBar"].location != NSNotFound ||
            [pcls rangeOfString:@"NavigationBar"].location != NSNotFound) break;
        CGRect pr = [p convertRect:p.bounds toView:nil];
        // 黑屏底线：超过 45%屏的容器绝不碰（50%屏是扫描器硬闸门，这里留 5%缓冲）
        if (pr.size.height > sh * 0.45 || pr.size.width > sw * 0.95) break;
        // 空壳判定：自身无文字 + 可见且有尺寸的子 view≤1 + 尺寸像块卡片
        NSString *ownText = FCOwnTextOf(p);
        NSUInteger visibleSubs = 0;
        for (UIView *s in p.subviews)
            if (!s.hidden && s.alpha >= 0.05 && s.frame.size.width > 0.5 && s.frame.size.height > 0.5) visibleSubs++;
        if (ownText.length != 0 || visibleSubs > 1 || pr.size.width < 100 || pr.size.height < 30) break;
        BOOL already = NO;
        for (FCFlattenRecord *rec in gFCFlattened) if (rec.view == p) { already = YES; break; }
        if (p.superview && !already) {
            FCFlattenRecord *rec = [FCFlattenRecord new];
            rec.view = p; rec.superview = p.superview;
            rec.index = [p.superview.subviews indexOfObject:p];
            rec.rule = rule ?: @"";
            // 节点留树里压0，DX 重绘由每轮 FCReapplyAllZeroFrames 压回；规则删除时可逆还原。
            rec.zeroCollapsed = YES;
            rec.originalFrame = p.frame;
            rec.originalAlpha = p.alpha;
            rec.originalClips = p.clipsToBounds;
            [gFCFlattened addObject:rec];
            objc_setAssociatedObject(p, &kFCZeroRec, rec, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            FCForceZeroFrame(p);
            gFCZeroApplied++;
            FCLog(@"空壳压0(上%d层)：%@ %.0fx%.0f", up, pcls, pr.size.width, pr.size.height);
        }
        p = p.superview;   // 继续向上一层，直到非空壳/过大/到顶
    }
#endif
}

#pragma mark - 点选拾取

// v18：原生拾取——从触点 hit 往上找运营卡片，存「文案 + cls:宿主类 + pos:位置」指纹。
// 抽成函数供两条路径复用：①无 webview 直接走；②网页 JS 失败(MISS/TOOBIG/err)降级走。
// v29：从 DXRootView.setData: 的参数字典取模板名——真机证据 data.template.name/version
// 兼容两种结构：①参数本身含 template 键；②参数外层 data.template（实际取证是后者）
static NSString *FCTplNameFromData(id raw) {
    if (![raw isKindOfClass:[NSDictionary class]]) return nil;
    NSDictionary *d = (NSDictionary *)raw;
    NSDictionary *t = d[@"template"];
    // v30：真机取证——多数卡片模板名在 data.style.template（22键那批），不是顶层 template
    if (![t isKindOfClass:[NSDictionary class]]) {
        NSDictionary *style = d[@"style"];
        if ([style isKindOfClass:[NSDictionary class]]) t = style[@"template"];
    }
    if (![t isKindOfClass:[NSDictionary class]]) {
        NSDictionary *inner = d[@"data"];
        if ([inner isKindOfClass:[NSDictionary class]]) {
            t = inner[@"template"];
            if (![t isKindOfClass:[NSDictionary class]]) {
                NSDictionary *is = inner[@"style"];
                if ([is isKindOfClass:[NSDictionary class]]) t = is[@"template"];
            }
        }
    }
    if (![t isKindOfClass:[NSDictionary class]]) return nil;
    NSString *name = t[@"name"];
    if (![name isKindOfClass:[NSString class]] || !name.length || name.length > 120) return nil;
    id verRaw = t[@"version"];
    NSString *ver = nil;
    if ([verRaw isKindOfClass:[NSNumber class]]) ver = [(NSNumber *)verRaw stringValue];
    else if ([verRaw isKindOfClass:[NSString class]]) ver = (NSString *)verRaw;
    if (ver.length > 12) ver = nil;
    // 完整名 = name_version（与 setTemplateItem 对象名一致，如 secondfloor_10）
    return ver.length ? [NSString stringWithFormat:@"%@_%@", name, ver] : name;
}

// v29：从 DXTemplateItem 的 description 抠完整模板名（<0x.. DXTemplateItem:xxx>）
static NSString *FCTplNameFromItem(id item) {
    if (!item) return nil;
    NSString *d = [item description];
    NSRange r = [d rangeOfString:@"DXTemplateItem:"];
    if (r.location == NSNotFound) return nil;
    NSString *rest = [d substringFromIndex:NSMaxRange(r)];
    NSRange e = [rest rangeOfString:@">"];
    if (e.location != NSNotFound) rest = [rest substringToIndex:e.location];
    rest = [rest stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    return (rest.length && rest.length <= 160) ? rest : nil;
}

// v30：bridge 映射——Deep 档 hook 在 setTemplateItem:/setData: 时把「DXRootView 实例 → 模板名」
// 记下来。点选时直接查表，不再依赖 KVC 读 Swift/ObjC 混合的 data 属性（很可能读不到）。
static NSMapTable<UIView *, NSString *> *gFCTplBridge = nil;

static void FCTplBridgePut(UIView *view, NSString *name) {
    if (!view || !name.length) return;
    if (!gFCTplBridge) gFCTplBridge = [NSMapTable weakToStrongObjectsMapTable];
    [gFCTplBridge setObject:name forKey:view];
}

// v49：从某个 DXRootView 实例取模板名（bridge 优先，其次 data，最后 templateItem 描述）
static NSString *FCTplFromRoot(UIView *root) {
    if (!root) return nil;
    NSString *n = gFCTplBridge ? [gFCTplBridge objectForKey:root] : nil;
    if (n.length) return n;
    @try { n = FCTplNameFromData([root valueForKey:@"data"]); } @catch (NSException *e) { }
    if (n.length) return n;
    @try { n = FCTplNameFromItem([root valueForKey:@"templateItem"]); } @catch (NSException *e) { }
    return n.length ? n : nil;
}

// v29/v30：点选命中元素向上找承载它的 DXRootView，取该卡片正在渲染的模板名
// v50 关键修复：**加一条向下查找**。目标一旦被升级成整行/整项 cell，DXRootView 就在它
// 内部而不是祖先链上，向上找永远返回 nil——这就是真机 v49 里 27 条规则只有 4 条是 tpl、
// 其余全是 pos 的真身。而只有 pos 规则时：DX 每次重建必须先渲染出来、等下一个扫描 tick
// 才压掉（老大说的「页面会显示下再消失」）；布局一移位 pos 匹配不上就恢复显示
// （「部分元素刷新还是会恢复」）。拿到模板名就能升级成 tpl 规则，setTemplateItem: 在
// 渲染前就拦掉，两个症状一起消失。
static NSString *FCTemplateNameOfView(UIView *v) {
    Class dxRoot = NSClassFromString(@"DXRootView");
    if (!dxRoot || !v) return nil;
    UIView *cur = v;
    for (int depth = 0; cur && depth < 30; depth++) {
        if ([cur isKindOfClass:dxRoot]) {
            NSString *n = FCTplFromRoot(cur);
            if (n.length) return n;
        }
        cur = cur.superview;
    }
    // 向下 BFS（限 160 个节点，防止在大树上炸开）
    NSMutableArray *q = [NSMutableArray arrayWithObject:v];
    NSUInteger idx = 0;
    while (idx < q.count && idx < 160) {
        UIView *x = q[idx++];
        if ([x isKindOfClass:dxRoot]) {
            NSString *n = FCTplFromRoot(x);
            if (n.length) return n;
        }
        for (UIView *s in x.subviews) [q addObject:s];
    }
    return nil;
}

// v30：内置身份型广告模板——真机取证铁证，服务端改文案不改模板身份。
// 用「核心身份子串」而非完整名，避开版本号（67/72 会随服务端升级变化）。
// v52：这四条全是淘宝 DX 动态化的模板身份，只对淘宝/天猫生效；
//      其它 App 的 DX 模板名完全不同，硬拦只会误伤，一律走通用逻辑。
static BOOL FCTplBuiltinBlocked(NSString *tpl) {
    if (!FCBuiltinEnabled() || !tpl.length) return NO;   // 尊重「内置规则开关」
    if (FCPackForCurrentApp() != FCPackTaobao) return NO; // v52：按包门控
    static NSArray *ids = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ ids = @[
        @"88_campaign",           // 超级88 领券中心（老大反复要去掉的）
        @"campaign_bottom_bar",   // 首页底部活动条
        // v34：搜索栏下方运营坑位（轮播+天猫入口），真机取证 second_pit_searchbar_slim。
        @"second_pit",            // 搜索栏下方小坑位（v34 拦了但白块没塌）
        // v35：白块真凶修正——撑高度的是 secondfloor（secondfloor_10 / secondfloor.zip），
        // 不是 second_pit。v34 误把 secondfloor 当「首页信息流容器」故没拦，白块纹丝不动。
        // 真机取证：商品信息流是 recommend_* 系列（recommend_m_home_*/recommend_newface_*），
        // 与 secondfloor 是两个独立模板；拦 secondfloor 不会动商品流。老大已授权「拦+压」。
        @"secondfloor",           // 搜索栏下方运营楼层（白块主体，约470pt）
    ]; });
    for (NSString *key in ids)
        if ([tpl rangeOfString:key].location != NSNotFound) return YES;
    return NO;
}

// v29：tpl: 规则判定——支持「完整名」与「name_version」两种存法互相兼容
static BOOL FCTplIsBlocked(NSString *tpl) {
    if (!tpl.length) return NO;
    if (FCTplBuiltinBlocked(tpl)) return YES;            // v30：内置身份模板
    for (NSString *r in FCUserRules()) {
        if (![r hasPrefix:@"tpl:"]) continue;
        NSString *want = [r substringFromIndex:4];
        if (!want.length) continue;
        if ([want isEqualToString:tpl]) return YES;
        // 点选存的若是 name、数据是 name_version（或反之），只在尾段为纯数字版本时兼容
        NSString *longer = want.length > tpl.length ? want : tpl;
        NSString *shorter = want.length > tpl.length ? tpl : want;
        if (longer.length > shorter.length && [longer hasPrefix:shorter]) {
            NSString *tail = [longer substringFromIndex:shorter.length];
            if (tail.length >= 2 && tail.length <= 5 && [tail hasPrefix:@"_"]) {
                NSString *num = [tail substringFromIndex:1];
                BOOL digit = num.length > 0;
                NSCharacterSet *digits = [NSCharacterSet decimalDigitCharacterSet];
                for (NSUInteger i = 0; i < num.length; i++)
                    if (![digits characterIsMember:[num characterAtIndex:i]]) { digit = NO; break; }
                if (digit) return YES;
            }
        }
    }
    return NO;
}

// v34：把命中的 DXRootView 容器压0（节点留树里，每轮 FCReapplyAllZeroFrames 重压）。
// 只在扫描阶段「有尺寸、在树里」时调用——hook 触发时容器可能还没布局。
static void FCZeroSourceRoot(UIView *root, NSString *tpl) {
    if (!root || !root.superview || !tpl.length) return;
    // v75：搜索栏容器绝不从源头压0（清空规则+关内置后仍被隐藏的兜底硬闸）。
    if (FCViewInSearchBar(root)) return;
    CGRect r = [root convertRect:root.bounds toView:nil];
    if (r.size.width < 1 || r.size.height < 1) return;   // 还没布局，交给下一轮
    if (FCRectContainsSearchField(r)) return;
    if (FCRectIsSearchBarZone(r) && FCClassIsSearchChrome(NSStringFromClass([root class]))) return;
    // v43：大块免压——源头容器往往就是 135/155pt 的活动卡，压了必留一大片白
    // v45：能归零的表格行不算留白（FCRowZeroCapable），放行
    if (FCShouldSkipBigBlockFor(r, root, nil)) {
        FCLog(@"大块免压(源头): %@ %.0fpt", tpl, r.size.height);
        return;
    }
    if (!gFCSourceZeroed) gFCSourceZeroed = [NSMutableArray array];
    for (FCFlattenRecord *rec in gFCSourceZeroed) if (rec.view == root) return;  // 已压，幂等
    FCFlattenRecord *rec = [FCFlattenRecord new];
    rec.view = root; rec.superview = root.superview;
    rec.index = [root.superview.subviews indexOfObject:root];
    rec.rule = [@"tpl:" stringByAppendingString:tpl];
    rec.zeroCollapsed = YES;
    rec.originalFrame = root.frame;
    rec.originalAlpha = root.alpha;
    rec.originalClips = root.clipsToBounds;
    [gFCSourceZeroed addObject:rec];
    objc_setAssociatedObject(root, &kFCZeroRec, rec, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    FCForceZeroFrame(root);
    gFCZeroApplied++;
    FCLog(@"源头压0容器: %@ %.0fx%.0f", tpl, r.size.width, r.size.height);
}

// v34：扫描阶段——从 bridge 取该 DXRootView 的模板名，命中 tpl:/内置身份模板就压0容器。
// 放在这里确保 gFCTplBridge / FCTplIsBlocked 已定义，避免隐式声明。
static void FCZeroSourceRootIfBlocked(UIView *v) {
    NSString *tpl = gFCTplBridge ? [gFCTplBridge objectForKey:v] : nil;
    if (tpl.length && FCTplIsBlocked(tpl)) FCZeroSourceRoot(v, tpl);
}

// v34：每轮开头清理失效的源头压0——容器离树、或 bridge 模板已不命中（复用渲染正常卡片）→还原。
// 只在「明确读到新模板名且不命中」时才还原，瞬时读不到则保持压制，避免误放。
static void FCPruneSourceZeros(void) {
    if (!gFCSourceZeroed.count) return;
    NSMutableArray *gone = [NSMutableArray array];
    for (FCFlattenRecord *rec in gFCSourceZeroed) {
        UIView *v = rec.view;
        if (!v || !v.superview) { [gone addObject:rec]; continue; }
        NSString *now = gFCTplBridge ? [gFCTplBridge objectForKey:v] : nil;
        if (now.length && !FCTplIsBlocked(now)) {
            FCRestoreZeroRecord(rec);
            [gone addObject:rec];
        }
    }
    [gFCSourceZeroed removeObjectsInArray:gone];
}

// ===== v37：源头坑位外层空壳 cell 塌陷 =====
// 真机铁证（v36 诊断交叉印证）：白块候选 AliIFDXCollectionViewCell 0,400 430x135（压:否 tpl:-），
// 与压0清单·源 DXRootView 原0,0 430x135→0x0（88_campaign）尺寸完全吻合——同一坑位内外两层。
// 源头拦/压0只作用于内部 DXRootView，外层 cell 仍占满宽高度=白块。
// 防误伤核心：只从「我们亲自拦/压过的 root」向上找 cell；商品流 recommend_* 无痕迹，绝不触发。
static BOOL FCCellStillHasBlockedTrace(UIView *cell, int depth) {
    if (!cell || depth > 10) return NO;
    for (UIView *s in cell.subviews) {
        // v52：不再限定 DXRootView——任何被我们拦过（kFCBlockedRoot）或记过被拦模板的节点
        // 都算「这里原来有广告」的痕迹。淘宝有 DXRootView、别的 App 没有，
        // 按类名判断等于把通用能力关在门外。
        if (objc_getAssociatedObject(s, &kFCBlockedRoot)) return YES;
        NSString *tpl = gFCTplBridge ? [gFCTplBridge objectForKey:s] : nil;
        if (tpl.length && FCTplIsBlocked(tpl)) return YES;
        if (FCCellStillHasBlockedTrace(s, depth + 1)) return YES;
    }
    return NO;
}

// cell 内「有效可见内容」文字条数——被本插件压0/拦截的节点整枝不算。
// 双保险：万一误触发，含正常内容的 cell（商品流）也不会被压。
static NSUInteger FCCellLiveTextCount(UIView *v, int depth) {
    if (!v || depth > 10) return 0;
    if (objc_getAssociatedObject(v, &kFCZeroRec) || objc_getAssociatedObject(v, &kFCBlockedRoot)) return 0;
    NSUInteger n = 0;
    if (!v.hidden && v.alpha >= 0.05 && v.frame.size.width > 1 && v.frame.size.height > 1 &&
        FCOwnTextOf(v).length) n++;
    for (UIView *s in v.subviews) n += FCCellLiveTextCount(s, depth + 1);
    return n;
}

static void FCZeroBlockedCellShell(UIView *root) {
    if (!root || !root.superview) return;
    // 再校验一次痕迹，防止误调用（源头拦截=kFCBlockedRoot / 源头压0=bridge模板命中）
    BOOL trace = objc_getAssociatedObject(root, &kFCBlockedRoot) != nil;
    NSString *tpl = gFCTplBridge ? [gFCTplBridge objectForKey:root] : nil;
    if (tpl.length && FCTplIsBlocked(tpl)) trace = YES;
    if (!trace) return;
    // 从 root 向上最多 4 层找外层容器。
    // v52 通用化：真机诊断实证淘宝的空壳类是 AliIFDXCollectionViewCell，但别的 App 可能是
    // 普通 UIView 外壳（v38/39 就遇到过类名漂移成 UIView/DXRootView 的情况）。
    // 于是改成三级认领：①淘宝已知空壳（优先，最准）→ ②任意表格行/集合项 → ③普通容器兜底。
    // 下面还有「满宽 ≥75% + 高 80~32%屏 + 有效文字 ≤2」三道闸门，兜底不会误伤商品流。
    UIView *cell = nil;
    UIView *cur = root.superview;
    Class shellCls = NSClassFromString(@"AliIFDXCollectionViewCell");
    UIView *fallback = nil;
    for (int up = 0; cur && up < 4; up++) {
        if (shellCls && [cur isKindOfClass:shellCls]) { cell = cur; break; }
        if ([cur isKindOfClass:[UITableViewCell class]] ||
            [cur isKindOfClass:[UICollectionViewCell class]]) { cell = cur; break; }
        if (!fallback && ![cur isKindOfClass:[UIScrollView class]]) fallback = cur;
        cur = cur.superview;
    }
    if (!cell) cell = fallback;   // v52：其它 App 的普通 UIView 外壳
    if (!cell || !cell.superview) return;
    // 尺寸闸门：满宽坑位、高度 80~32%屏（白块 135/155），远低于 50% 黑屏硬线
    CGRect r = [cell convertRect:cell.bounds toView:nil];
    CGFloat sh = [UIScreen mainScreen].bounds.size.height;
    CGFloat sw = [UIScreen mainScreen].bounds.size.width;
    if (r.size.width < sw * 0.75 || r.size.height < 80 || r.size.height > sh * 0.32) return;
    // v43：大块免压——外壳 cell 就是最终留白的那一层，压了直接换回等高的白
    if (FCShouldSkipBigBlockFor(r, cell, nil)) {
        FCLog(@"大块免压(外壳): %@ %.0fpt", NSStringFromClass([cell class]), r.size.height);
        return;
    }
    // 空壳判定：除被拦内容外若还有 >2 条有效文字，说明 cell 里有正常内容，不压（双保险）
    if (FCCellLiveTextCount(cell, 0) > 2) return;
    if (!gFCShellZeroed) gFCShellZeroed = [NSMutableArray array];
    for (FCFlattenRecord *rec in gFCShellZeroed) if (rec.view == cell) return;  // 幂等
    FCFlattenRecord *rec = [FCFlattenRecord new];
    rec.view = cell; rec.superview = cell.superview;
    rec.index = [cell.superview.subviews indexOfObject:cell];
    rec.rule = @"源头坑位外壳";
    rec.zeroCollapsed = YES;
    rec.originalFrame = cell.frame;
    rec.originalAlpha = cell.alpha;
    rec.originalClips = cell.clipsToBounds;
    [gFCShellZeroed addObject:rec];
    objc_setAssociatedObject(cell, &kFCZeroRec, rec, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    FCForceZeroFrame(cell);
    gFCZeroApplied++;
    FCLog(@"源头坑位外壳塌陷: %@ %.0fx%.0f", NSStringFromClass([cell class]), r.size.width, r.size.height);
}

// 每轮自愈：cell 离树、或内部源头痕迹消失（模板复用成正常卡片）→还原外壳，防误伤。
static void FCPruneBlockedCellShells(void) {
    if (!gFCShellZeroed.count) return;
    NSMutableArray *gone = [NSMutableArray array];
    for (FCFlattenRecord *rec in gFCShellZeroed) {
        UIView *cell = rec.view;
        if (!cell || !cell.superview) { [gone addObject:rec]; continue; }
        if (!FCCellStillHasBlockedTrace(cell, 0)) {
            FCRestoreZeroRecord(rec);
            [gone addObject:rec];
        }
    }
    [gFCShellZeroed removeObjectsInArray:gone];
}

// v38：专供自愈用——数 cell 子树的有效文字，但不因 cell 自身带 kFCZeroRec 而提前返回
// （FCCellLiveTextCount 首行会跳过带标记节点，轮播 cell 压0后自身带标记，用它自愈会永远数到0）。
// 子树里被压0/被拦的节点整枝跳过，只数真正可见的正常内容。
static NSUInteger FCCellSubtreeLiveText(UIView *root, int depth) {
    if (!root || depth > 10) return 0;
    NSUInteger n = 0;
    for (UIView *s in root.subviews) {
        if (objc_getAssociatedObject(s, &kFCZeroRec) || objc_getAssociatedObject(s, &kFCBlockedRoot)) continue;
        if (!s.hidden && s.alpha >= 0.05 && s.frame.size.width > 1 && s.frame.size.height > 1 &&
            FCOwnTextOf(s).length) n++;
        n += FCCellSubtreeLiveText(s, depth + 1);
    }
    return n;
}

// v38：轮播空壳 cell 判定 + 压0。
// v39 去类名闸门·纯几何判据。三次真机实证撑白块的外层容器类名一直在漂移：
//   v36/37 = AliIFDXCollectionViewCell；v38/39 = 普通 UIView / DXRootView。
// v38 把判据套在 AliIFDXCollectionViewCell 类名闸门后 → 这次一个都认不到（浮标压3全是老逻辑）。
// 本次诊断三层白块同页并存，全部满宽、有效文字0：
//   0,143 430x86（轮播位 UIView + DXRootView tpl:slider_icons）
//   0,236 430x155（gongge 外壳 UIView，内部 DXRootView 已被源头压0带 kFCZeroRec，"文3"是压0节点的假文字）
//   0,400 430x135（88_campaign 外壳 UIView，同上）
// 关键：FCCellLiveTextCount 遇 kFCZeroRec/kFCBlockedRoot 整枝跳过 → 上述外壳有效文字数成0，命中；
//       秒杀卡片(高155但文4~5真实可见) / 商品流(有正常文字) / 有内容卡片都因文字>1被挡。
// 判据（全满足才压）：满宽≥75%屏 / 高60~170（覆盖86/135/155，排除>170的正常大卡）
//   / 屏幕y100~450（搜索栏下运营区，排除y<100导航与y>450商品流/tabbar）
//   / 有效可见文字≤1 / 非系统容器 / 非已知商品流类。
static void FCZeroRotorCellIfEmpty(UIView *cell) {
    if (!cell || !cell.superview) return;
    if (cell.tag == 9527 || cell.tag == 9528) return;              // 插件自己的浮标/诊断窗
    // 已被别的压0逻辑认领（用户规则/v37源头外壳）——不重复处理，避免自愈互相打架
    if (objc_getAssociatedObject(cell, &kFCZeroRec)) return;
    // 系统容器与已知商品流类排除——白块外壳永远是满宽的普通 UIView/DXRootView/业务 cell，
    // 绝不能碰 UIScrollView 本体、tabbar、系统私有类、列表根容器（防整页空白/黑屏）。
    NSString *vcls = NSStringFromClass([cell class]);
    if ([cell isKindOfClass:[UIScrollView class]]) return;          // 含 UITableView/CollectionView 本体
    if ([cell isKindOfClass:[UITabBar class]] || [cell isKindOfClass:[UINavigationBar class]] ||
        [cell isKindOfClass:[UIToolbar class]]) return;
    if ([vcls hasPrefix:@"UI"] || [vcls hasPrefix:@"_UI"]) return; // 系统/私有类
    if (!gFRotorZeroed) gFRotorZeroed = [NSMutableArray array];
    for (FCFlattenRecord *rec in gFRotorZeroed) if (rec.view == cell) return;  // 幂等
    CGRect r = [cell convertRect:cell.bounds toView:nil];
    CGFloat sw = [UIScreen mainScreen].bounds.size.width;
    if (r.size.width < sw * 0.75) return;
    if (r.size.height < 60 || r.size.height > 170) return;
    if (r.origin.y < 100 || r.origin.y > 450) return;
    // 空壳判定：有效可见文字≤1。被压0/被拦的节点整枝不算——gongge/88 外壳里那 3 条文字
    // 全在被 kFCZeroRec 压0的内部 DXRootView 里，会被跳过 → 数成0 → 正确认领；
    // 秒杀卡片/商品卡片是真实可见文字 → >1 → 放行，绝不误伤。
    if (FCCellLiveTextCount(cell, 0) > 1) return;
    FCFlattenRecord *rec = [FCFlattenRecord new];
    rec.view = cell; rec.superview = cell.superview;
    rec.index = [cell.superview.subviews indexOfObject:cell];
    rec.rule = @"几何空壳";
    rec.zeroCollapsed = YES;
    rec.originalFrame = cell.frame;
    rec.originalAlpha = cell.alpha;
    rec.originalClips = cell.clipsToBounds;
    [gFRotorZeroed addObject:rec];
    objc_setAssociatedObject(cell, &kFCZeroRec, rec, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    FCForceZeroFrame(cell);
    gFCZeroApplied++;
    FCLog(@"几何空壳塌陷: %@ %.0fx%.0f @y%.0f", vcls, r.size.width, r.size.height, r.origin.y);
}

// v38：轮播空壳自愈——与 v37 口径刻意分开。
// v37 判「源头痕迹消失才还原」，但轮播位从无源头痕迹，套用会刚压就还原。
// v38 判据：cell 离树 → 移除；cell 内部冒出 >1 条有效文字（模板复用成正常卡片/秒杀位）
//   → 还原尺寸。这样白位压住、正常卡片恢复，两边都不误伤。
static void FCPruneRotorCells(void) {
    if (!gFRotorZeroed.count) return;
    NSMutableArray *gone = [NSMutableArray array];
    for (FCFlattenRecord *rec in gFRotorZeroed) {
        UIView *cell = rec.view;
        if (!cell || !cell.superview) { [gone addObject:rec]; continue; }
        // cell 自身带 kFCZeroRec，必须用专计数子树的 helper（FCCellLiveTextCount 会被自身标记挡成0）
        if (FCCellSubtreeLiveText(cell, 0) > 1) {
            FCRestoreZeroRecord(rec);
            [gone addObject:rec];
        }
    }
    [gFRotorZeroed removeObjectsInArray:gone];
}

static void FCPickNativeApply(UIView *hit, CGPoint screenP, NSString *fallbackHint) {
    if (!hit) { FCShowBadgeMsg(@"未命中元素"); return; }
#ifdef FC_DEEP_HOOKS
    FCEnableSystemHookIfNeeded();
#endif
    // v21：跳过系统输入控件——真机点搜索框会命中 UIInputSetContainerView 等键盘私有类，
    // 隐藏/记规则都无意义（老大截图「已选中:UIInputSetContainerView / 原生·已记0类」）。
    NSString *hitCls = NSStringFromClass([hit class]);
    // v25：输入拦截再收紧——真机点「领券中心」券仍报「这是输入控件」，根因是阿里 DX 的
    // DXTextView 内部可能继承 UITextField 渲染文字，isKindOfClass 把它们误判成输入框。
    // 改为：只有类名「精确等于」系统 UITextField/UITextView 或含点号的系统输入私有类才算
    // 输入控件；宿主自定义子类（DX* / 点号模块名）一律当业务 view，允许点选。
    // v31：只拦「键盘/输入容器」私有类，放行普通 UITextField/UITextView——
    // 真机证据：淘宝运营条（3张177元消费券/领券中心）里的按钮与文字正是系统 UITextField/
    // UITextView 渲染的，v21~v30 精确拦它们导致老大点广告一直报「这是输入控件」选不中。
    // 键盘容器不会是广告内容，仍拦；普通输入控件在点选模式下当普通业务 view 处理。
    BOOL keyboardChrome = [hitCls hasPrefix:@"UIInputSet"] || [hitCls hasPrefix:@"_UIInputSet"] ||
                          [hitCls hasPrefix:@"UIKeyboard"] || [hitCls hasPrefix:@"_UIKeyboard"] ||
                          [hitCls rangeOfString:@"Keyboard"].location != NSNotFound;
    if (keyboardChrome) {
        FCShowBadgeMsg([NSString stringWithFormat:@"是键盘容器(%@),请点广告内容区", hitCls]);
        return;
    }
    // v73：点选目标取完整窗口卡片（含满宽运营窗口），与确认红框一致；
    // 一次点选仍只写 1 条对应红框的 pos: 规则，不写宽泛文字/模板/类名规则。
    UIView *card = FCCardContainerFrom(hit, YES);
    BOOL escalatedToRow = NO;
    (void)FCEnclosingRowIsOverreach;
    (void)FCEnclosingRowItemCell;
    (void)FCCellLiveTextCount;
    CGRect pickRect = [card convertRect:card.bounds toView:nil];
    NSString *ruleText = FCPickRuleText(card);
    CGRect markRect = pickRect;
    NSString *cls = NSStringFromClass([hit class]);
    // v25：红框标签带上命中类名——老大反馈「部分元素无法选取」，截图带类名才能一次
    // 定位到底命中了什么（是 DXTextView 还是空壳 WK 还是别的），不再靠猜。
    NSString *engTag2 = FCEngineName(FCEngineOfClass(cls));
    // v29：取该元素所属 DX 模板名——红框显示，截图一次即可确认点中了哪个卡片模板
    NSString *tplName = FCTemplateNameOfView(hit);
    NSString *show = tplName.length
        ? [NSString stringWithFormat:@"%@·模板:%@", engTag2, tplName]
        : [NSString stringWithFormat:@"%@·%@", engTag2, ruleText.length ? ruleText : cls];
    FCShowPickMark(markRect, show);
    // v19：若降级来自网页通道（触点本在 H5 内），card/hit 多半在 webview 内部——
    // 隐藏它=隐藏整个网页、存 pos=全屏误伤规则。此时只记诊断，不隐藏、不存位置。
    BOOL fromWeb = [fallbackHint rangeOfString:@"网页"].location != NSNotFound;
    // v24：引擎判定——只有命中元素「自身引擎是 H5」才视为真 H5 内容、禁止降级隐藏。
    // v23 及之前用「祖先链有 WK」判断，被空壳 WKWebView 带偏：hit 已被 FCHitViewAtPoint
    // 穿透换成 DX view（引擎非 H5），但祖先链仍可能挂空壳 WK → 误拦死。改为看命中元素引擎。
    FCEngine hitEngine = FCEngineOfView(hit);
    BOOL trulyH5 = (hitEngine == FCEngineH5);
    // v44：真机「超级88领券中心」始终去不掉的根因就在这里——引擎把它判成 H5，
    // 旧逻辑直接 return，结果一条规则都没存，用户点多少次都白点。
    // 改为：真 H5 内容仍然不隐藏（隐藏=藏整个网页），但 cls:/pos: 指纹照存，
    // 由扫描阶段的几何匹配去认领它，不依赖引擎判定。
    BOOL h5Only = (fromWeb && trulyH5);
    if (h5Only) {
        FCLog(@"点选降级：引擎判 H5，只记指纹不隐藏（%@ %.0fx%.0f @y%.0f）",
              NSStringFromClass([card class]), markRect.size.width, markRect.size.height,
              markRect.origin.y);
    } else {
        card.hidden = YES;
        if (!gFCPickHidden) gFCPickHidden = [NSHashTable weakObjectsHashTable];
        [gFCPickHidden addObject:card];
        gFCNativeHits++;
#ifdef FC_DEEP_HOOKS
        // v73：整块窗口隐藏后从布局源头塌陷槽位——DX 高度规格、cell 行高/尺寸一起归零，
        // 下方商品流自然上移，不再留下等高白块。
        FCMarkRowZero(card);
        if ([card isKindOfClass:NSClassFromString(@"DXRootView")]) {
            FCZeroDXHeightSpec(card);
        } else {
            UIView *dx = nil;
            NSMutableArray *q = [NSMutableArray arrayWithObject:card];
            NSUInteger qi = 0;
            while (qi < q.count && qi < 64) {
                UIView *x = q[qi++];
                if ([x isKindOfClass:NSClassFromString(@"DXRootView")]) { dx = x; break; }
                for (UIView *sub in x.subviews) [q addObject:sub];
            }
            if (dx) FCZeroDXHeightSpec(dx);
        }
#endif
        // v73：不再写文字 / tpl: / cls: / path: 规则，也不归零行高；
        // 这些多通道指纹是「点几下攒出几十条宽泛规则 → 整页空白」的根因。
    }
    (void)ruleText; (void)tplName; (void)escalatedToRow;
    (void)FCIsUnsafeClassRule; (void)FCPathRuleForView;
    CGSize scr = [UIScreen mainScreen].bounds.size;
    CGRect nr = [card convertRect:card.bounds toView:nil];
    // v44：门槛与 FCIsUnsafeClassRule 对齐——旧条件要求「宽和高都 <90%屏」，
    // 而淘宝运营位几乎都满宽（430/430=100%），于是所有满宽卡片都存不了 pos 规则，
    // 点选永远无效（真机「超级88领券中心」430x142 就是这个死法）。
    // 根容器的特征是「宽 ≥90% 屏 **且** 高 ≥90% 屏」同时成立，只满足一个是正常卡片。
    // v73：满宽运营卡片允许存 pos:；只有接近整屏的根容器才拒绝
    BOOL screenSized = (nr.size.width >= scr.width * 0.92 &&
                        nr.size.height >= scr.height * 0.50);
    BOOL tooTallToStore = (nr.size.height > scr.height * 0.45 ||
                           nr.origin.y + nr.size.height > scr.height * 1.05);
    if (nr.size.width >= 40 && nr.size.height >= 18 && !tooTallToStore && !screenSized) {
        FCAddUserRule([NSString stringWithFormat:@"pos:%.3f,%.3f,%.3f,%.3f",
            nr.origin.x/scr.width, nr.origin.y/scr.height,
            nr.size.width/scr.width, nr.size.height/scr.height]);
    }
    NSString *prefix = fallbackHint.length ? fallbackHint : @"";
    // v20：网页降级提示(含"网页"/"H5")保持原样；引擎提示(如"DX动态·")不再重复"原生"二字
    BOOL enginePrefix = [prefix rangeOfString:@"网页"].location == NSNotFound &&
                        [prefix rangeOfString:@"H5"].location == NSNotFound && prefix.length > 0;
    NSString *msg = h5Only ? @"判定H5·已记录" : @"已隐藏";
    (void)enginePrefix; (void)prefix;
    FCShowBadgeMsg(msg);
}

// v73：点选先确认，避免误触直接隐藏/写规则。确认层挂在最高层浮标窗口内，
// 不受宿主 VC 或高层广告窗口影响。
static void FCPickNative(UIView *hit, CGPoint screenP, NSString *fallbackHint) {
    if (!hit) { FCShowBadgeMsg(@"未命中元素"); return; }
    NSString *hitCls = NSStringFromClass([hit class]);
    BOOL keyboardChrome = [hitCls hasPrefix:@"UIInputSet"] || [hitCls hasPrefix:@"_UIInputSet"] ||
                          [hitCls hasPrefix:@"UIKeyboard"] || [hitCls hasPrefix:@"_UIKeyboard"] ||
                          [hitCls rangeOfString:@"Keyboard"].location != NSNotFound;
    if (keyboardChrome) {
        FCShowBadgeMsg([NSString stringWithFormat:@"是键盘容器(%@),请点广告内容区", hitCls]);
        return;
    }
    UIView *previewCard = FCCardContainerFrom(hit, YES);
    if (!previewCard) previewCard = hit;
    CGRect pr = [previewCard convertRect:previewCard.bounds toView:nil];
    // v74：搜索框不做隐藏/预览，也不写入规则；普通顶部运营条仍可正常点选。
    FCRefreshSearchRects();
    if (FCRectContainsSearchField(pr)) {
        FCShowBadgeMsg(@"搜索框不可隐藏");
        return;
    }
    NSString *previewText = FCPickRuleText(previewCard);
    if (previewText.length > 36)
        previewText = [[previewText substringToIndex:36] stringByAppendingString:@"…"];
    NSString *eng = FCEngineName(FCEngineOfView(hit));
    NSString *tpl = FCTemplateNameOfView(hit);
    NSString *detail = [NSString stringWithFormat:@"区域：%.0f×%.0f @ (%.0f, %.0f)",
        pr.size.width, pr.size.height, pr.origin.x, pr.origin.y];
    (void)previewText; (void)eng; (void)tpl; (void)hitCls;
    FCShowPickMark(pr, nil);
    // v73：预览红框 = 实际点选范围 = 最终规则范围，不做整行扩张。
    FCPickConfirmShow(@"确认隐藏？", detail, previewCard, ^{
        if (!hit.window) {
            FCShowBadgeMsg(@"元素已消失，请重新选择");
            return;
        }
        FCPickNativeApply(hit, screenP, fallbackHint);
    });
}

static void FCPickAtPoint(CGPoint screenP) {
    Class wk = NSClassFromString(@"WKWebView");
    UIView *hit = FCHitViewAtPoint(screenP);
    if (!hit) { FCShowBadgeMsg(@"未命中元素"); return; }
    // v20：先识别触点板块的渲染引擎——这是判定走网页还是原生的根本依据。
    // 真机实证：淘宝「超级88领券中心」是 DXRootView（DX 原生动态化），而页面里
    // frame 0,0 满屏的 WKWebView DOM 为空（空壳容器），旧逻辑按祖先链见 webview
    // 就走网页，被空壳带偏。改为：引擎非 H5 → 直接原生通道。
    FCEngine eng = FCEngineOfView(hit);
    NSString *engTag = FCEngineName(eng);
    UIView *cur = hit, *web = nil;
    while (cur) {
        if (wk && [cur isKindOfClass:wk]) { web = cur; break; }
        cur = cur.superview;
    }
    // v20：只有「引擎判为 H5」且 web 可见够大覆盖触点，才走网页通道；
    // DX/RN/Flutter/原生引擎一律走原生（哪怕祖先链挂着空壳 webview）。
    CGRect webFrame = web ? [web convertRect:web.bounds toView:nil] : CGRectZero;
    BOOL webVisible = web && !web.hidden && web.alpha >= 0.05 &&
                      webFrame.size.width >= 160 && webFrame.size.height >= 160 &&
                      CGRectContainsPoint(webFrame, screenP);
    BOOL webReal = (eng == FCEngineH5) && webVisible;
    FCLog(@"点选引擎=%@ web实体=%d 命中类=%@", engTag, webReal, NSStringFromClass([hit class]));
    if (webReal) {
        SEL sel = NSSelectorFromString(@"evaluateJavaScript:completionHandler:");
        if (![web respondsToSelector:sel]) {
            FCPickNative(hit, screenP, @"网页不可用→"); return;  // v18：降级
        }
        IMP imp = [web methodForSelector:sel]; if (!imp) {
            FCPickNative(hit, screenP, @"网页不可用→"); return;  // v18：降级
        }
        CGPoint lp = [web convertPoint:screenP fromView:nil];
        NSString *js = [NSString stringWithFormat:FCPickJSFmt, lp.x, lp.y];
        UIView *capturedHit = hit;  // v18：block 里降级要用到触点 view
        ((void (*)(id, SEL, NSString *, void (^)(id, NSError *)))imp)
            (web, sel, js, ^(id result, NSError *err){
                NSString *txt0 = ([result isKindOfClass:[NSString class]]) ? (NSString *)result : @"";
                if (!err && [result isKindOfClass:[NSString class]]) {
                    NSString *txt = (NSString *)result;
                    if (txt.length >= 2 && ![txt hasPrefix:@"MISS"] && ![txt hasPrefix:@"TOOBIG"]) {
                        // v8：首段是元素位置 x,y,w,h（CSS 坐标），其后是特征；解析后画标记框
                        NSArray *parts = [txt componentsSeparatedByString:@"|"];
                        NSString *rectStr = parts.firstObject;
                        NSArray *xywh = [rectStr componentsSeparatedByString:@","];
                        CGRect finalRect = CGRectZero;
                        NSString *finalName = parts.count > 1 ? parts[1] : @"网页元素";
                        if (xywh.count == 4) {
                            CGRect wr = CGRectMake([xywh[0] doubleValue], [xywh[1] doubleValue],
                                                   [xywh[2] doubleValue], [xywh[3] doubleValue]);
                            CGRect wf = [web convertRect:web.bounds toView:nil];
                            finalRect = CGRectMake(wf.origin.x + wr.origin.x, wf.origin.y + wr.origin.y,
                                                   wr.size.width, wr.size.height);
                        }
                        // v6：其余段为多个特征（文案/alt/id/class/图片名）。
                        NSMutableArray<NSString *> *validRules = [NSMutableArray array];
                        for (NSUInteger i = 1; i < parts.count; i++) {
                            NSString *rule = [parts[i] stringByTrimmingCharactersInSet:
                                              [NSCharacterSet whitespaceAndNewlineCharacterSet]];
                            if (rule.length < 2) continue;
                            unichar h = [rule characterAtIndex:0];
                            if ((h == '#' || h == '.') && rule.length < 5) continue;
                            if ([rule hasPrefix:@"img:"] && rule.length < 8) continue;
                            if (![validRules containsObject:rule]) [validRules addObject:rule];
                        }
                        if (validRules.count) {
                            NSArray<NSString *> *rulesCopy = [validRules copy];
                            CGRect rectCopy = finalRect;
                            NSString *nameCopy = finalName ?: @"网页元素";
                            dispatch_async(dispatch_get_main_queue(), ^{
                                FCShowPickMark(rectCopy, nameCopy);
                                NSString *detail = [NSString stringWithFormat:
                                    @"网页元素：%@\n%@",
                                    nameCopy,
                                    [rulesCopy componentsJoinedByString:@"\n"]];
                                FCPickConfirmShow(@"确认隐藏？", detail, nil, ^{
                                    // v77：一次点选只写一条最具辨识度的规则，避免多个宽泛 #id/.class/img:
                                    // 同时入库造成误伤与 12 条上限静默淘汰旧规则。
                                    NSString *best = nil;
                                    NSArray<NSString *> *prio = @[@"sel:", @"img:", @"#", @"."];
                                    for (NSString *p in prio) {
                                        for (NSString *cand in rulesCopy) {
                                            if ([cand hasPrefix:p] && cand.length >= 5) { best = cand; break; }
                                        }
                                        if (best) break;
                                    }
                                    if (!best) {
                                        for (NSString *cand in rulesCopy) {
                                            if (cand.length >= 3 && ![cand hasPrefix:@"sel:"] &&
                                                ![cand hasPrefix:@"img:"] && cand.length <= 40) { best = cand; break; }
                                        }
                                    }
                                    BOOL added = best ? FCAddUserRule(best) : NO;
                                    FCInjectWebViews(NO);
                                    FCShowBadgeMsg(added ? @"网页·已隐藏并记住" : @"网页·未写入规则");
                                });
                            });
                            return;
                        }
                        // v18：JS 命中元素但没提取到任何有效特征 → 也降级原生
                        dispatch_async(dispatch_get_main_queue(), ^{
                            FCPickNative(capturedHit, screenP, @"网页无特征→");
                        });
                        return;
                    }
                }
                // v19：把 JS 具体返回码透传到浮标，截图一次即可定位失败类型
                NSString *why = @"网页未中→";
                if (err) {
                    why = @"网页报错→";
                } else if ([txt0 isEqualToString:@"TOOBIG"]) {
                    why = @"网页过大→";
                } else if ([txt0 hasPrefix:@"MISS"]) {
                    why = @"网页空点→";
                }
                // v18：网页 MISS/TOOBIG/err → 自动降级到原生拾取（核心修复）
                NSString *hint = why;
                dispatch_async(dispatch_get_main_queue(), ^{
                    FCPickNative(capturedHit, screenP, hint);
                });
            });
    } else {
        // v20：DX/RN/原生引擎 → 原生拾取，浮标前缀显示识别到的板块引擎类型
        FCPickNative(hit, screenP, [NSString stringWithFormat:@"%@·", engTag]);
    }
}

static void FCInjectWebViews(BOOL force) {
    if (!FCNetInjectionEnabled()) {
        gFCWebViewFound = 0;
        return;
    }
    Class wk = NSClassFromString(@"WKWebView"); if (!wk) return;
    SEL sel = NSSelectorFromString(@"evaluateJavaScript:completionHandler:");
    NSDate *now = [NSDate date]; static char kKey;
    gFCWebViewFound = 0;
    NSString *js = FCBuildInjectionJS();
    for (UIWindow *w in FCAllWindows()) {
        NSString *wc = NSStringFromClass([w class]);
        if ([wc isEqualToString:@"FCBadgeWindow"] || [wc isEqualToString:@"FCPanelWindow"] || [wc isEqualToString:@"FCDiagWindow"]) continue;
        NSMutableArray *q = [NSMutableArray arrayWithObject:w]; NSUInteger idx = 0;
        while (idx < q.count && idx < 500) {
            UIView *v = q[idx++];
            if ([v isKindOfClass:wk]) {
                gFCWebViewFound++;
                NSDate *last = objc_getAssociatedObject(v, &kKey);
                if (force || !last || [now timeIntervalSinceDate:last] > 1.5) {
                    objc_setAssociatedObject(v, &kKey, now, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    if ([v respondsToSelector:sel]) {
                        IMP imp = [v methodForSelector:sel];
                        if (imp) ((void (*)(id, SEL, NSString *, void (^)(id, NSError *)))imp)
                            (v, sel, js, ^(id result, NSError *err){
                                if (!err && result) {
                                    NSInteger h = [NSString stringWithFormat:@"%@", result].integerValue;
                                    if (h > (NSInteger)gFCH5Hits) gFCH5Hits = (NSUInteger)h;
                                }
                            });
                    }
                }
            }
            for (UIView *sub in v.subviews) [q addObject:sub];
        }
    }
}

#pragma mark - 规则管理面板（独立可成 key 的 window，支持键盘编辑）

// v9：规则类型判定（按前缀），用于在面板里给每条规则打标签
// v17：cls:类名 若能解析出广告类型则显示类型中文（开屏/激励/横幅…），便于识别规则用途
static NSString *FCRuleTypeText(NSString *r) {
    if ([r hasPrefix:@"#"]) return @"ID";
    if ([r hasPrefix:@"."]) return @"类";
    if ([r hasPrefix:@"img:"] || [r hasPrefix:@"IMG:"]) return @"图";
    if ([r hasPrefix:@"sel:"]) return @"选";   // v13：CSS 结构指纹
    if ([r hasPrefix:@"tpl:"]) return @"模";   // v29：DX 模板指纹
    if ([r hasPrefix:@"path:"]) return @"径";  // v52：结构指纹
    if ([r hasPrefix:@"cls:"]) {
        FCAdType at = FCAdTypeOfClass([r substringFromIndex:4]);
        return at != FCAdTypeUnknown ? FCAdTypeName(at) : @"位";
    }
    if ([r hasPrefix:@"pos:"]) return @"位";  // v13：原生位置指纹
    return @"文";
}
static UIColor *FCRuleTypeColor(NSString *r) {
    if ([r hasPrefix:@"#"]) return [UIColor colorWithRed:0.55 green:0.35 blue:0.85 alpha:1];
    if ([r hasPrefix:@"."]) return [UIColor colorWithRed:0.95 green:0.55 blue:0.15 alpha:1];
    if ([r hasPrefix:@"img:"] || [r hasPrefix:@"IMG:"]) return [UIColor colorWithRed:0.2 green:0.65 blue:0.35 alpha:1];
    if ([r hasPrefix:@"sel:"]) return [UIColor colorWithRed:0.85 green:0.25 blue:0.55 alpha:1];
    if ([r hasPrefix:@"tpl:"]) return [UIColor colorWithRed:0.95 green:0.30 blue:0.20 alpha:1];  // v29：模板=红橙
    if ([r hasPrefix:@"path:"]) return [UIColor colorWithRed:0.30 green:0.72 blue:0.45 alpha:1]; // v52：结构=青绿
    if ([r hasPrefix:@"cls:"] || [r hasPrefix:@"pos:"]) return [UIColor colorWithRed:0.15 green:0.55 blue:0.75 alpha:1];
    return [UIColor colorWithRed:0.42 green:0.48 blue:0.58 alpha:1];
}

// v9：规则行——左侧类型标签 + 可编辑文字，左滑露出「编辑/删除」
// v49：pos 规则在面板里显示成「看得懂的位置」。
// 老大原话：「我点击规则里找不到这个，无法恢复显示」——列表里十几条 pos:0.000,0.115,1.000,0.197
// 长得一模一样，根本认不出哪条是搜索框。显示成「位·顶部 x0% 11%~20% 满宽」就一眼能认。
// v73：原文直接绑定在 FCRuleRow.rawRule 上，不再用全局展示串字典，避免碰撞/陈旧写回。
static NSString *FCPosRuleReadable(NSString *rule) {
    if (![rule hasPrefix:@"pos:"]) return rule;
    NSArray *p = [[rule substringFromIndex:4] componentsSeparatedByString:@","];
    if (p.count != 4) return rule;
    CGFloat x = [p[0] doubleValue], y = [p[1] doubleValue];
    CGFloat w = [p[2] doubleValue], h = [p[3] doubleValue];
    NSString *band = (y + h <= 0.22) ? @"顶部" : (y >= 0.80 ? @"底部" : @"中部");
    NSString *wide = (w >= 0.85) ? @"满宽" : [NSString stringWithFormat:@"宽%.0f%%", w * 100];
    return [NSString stringWithFormat:@"位·%@ x%.0f%% %.0f%%~%.0f%% %@",
            band, x * 100, y * 100, (y + h) * 100, wide];
}

@interface FCRuleRow : UIView <UIGestureRecognizerDelegate>
@property (nonatomic, strong) UITextField *field;
@property (nonatomic, strong) UILabel *typeTag;
@property (nonatomic, strong) UILabel *timeLabel;
@property (nonatomic, strong) UIView *front;
@property (nonatomic, strong) NSDate *addedAt;
@property (nonatomic, copy) NSString *rawRule;
@property (nonatomic, assign) BOOL isPlaceholder;
- (instancetype)initWithRule:(NSString *)rule addedAt:(NSDate *)addedAt
                 placeholder:(BOOL)ph frame:(CGRect)frame;
@end

static NSString *FCRuleTimeText(NSDate *date) {
    if (!date) return @"历史规则";
    static NSDateFormatter *fmt = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        fmt = [[NSDateFormatter alloc] init];
        fmt.dateFormat = @"yyyy-MM-dd HH:mm";
    });
    return [NSString stringWithFormat:@"添加于 %@", [fmt stringFromDate:date]];
}

@implementation FCRuleRow
- (instancetype)initWithRule:(NSString *)rule addedAt:(NSDate *)addedAt
                 placeholder:(BOOL)ph frame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.addedAt = addedAt;
    self.isPlaceholder = ph;
    self.rawRule = ph ? nil : rule;
    CGFloat w = frame.size.width, h = frame.size.height;
    self.clipsToBounds = YES;
    self.backgroundColor = [UIColor clearColor];

    UIButton *editB = [UIButton buttonWithType:UIButtonTypeCustom];
    editB.frame = CGRectMake(w - 132, 3, 62, h - 6);
    [editB setTitle:@"编辑" forState:UIControlStateNormal];
    editB.titleLabel.font = [UIFont systemFontOfSize:12];
    editB.backgroundColor = [UIColor colorWithRed:0.2 green:0.55 blue:0.95 alpha:1];
    editB.layer.cornerRadius = 6;
    [editB addTarget:self action:@selector(fcEdit) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:editB];

    UIButton *delB = [UIButton buttonWithType:UIButtonTypeCustom];
    delB.frame = CGRectMake(w - 66, 3, 62, h - 6);
    [delB setTitle:@"删除" forState:UIControlStateNormal];
    delB.titleLabel.font = [UIFont systemFontOfSize:12];
    delB.backgroundColor = [UIColor colorWithRed:0.9 green:0.2 blue:0.2 alpha:1];
    delB.layer.cornerRadius = 6;
    [delB addTarget:self action:@selector(fcDelete) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:delB];

    UIView *front = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, h)];
    front.backgroundColor = [UIColor whiteColor];
    front.layer.cornerRadius = 6;
    front.layer.borderColor = [UIColor colorWithRed:0.85 green:0.85 blue:0.87 alpha:1].CGColor;
    front.layer.borderWidth = 0.5;

    UILabel *tag = [[UILabel alloc] initWithFrame:CGRectMake(6, (h - 18) / 2, 28, 18)];
    tag.font = [UIFont boldSystemFontOfSize:10];
    tag.textAlignment = NSTextAlignmentCenter;
    tag.textColor = [UIColor whiteColor];
    tag.layer.cornerRadius = 4; tag.clipsToBounds = YES;
    tag.text = ph ? @"＋" : FCRuleTypeText(rule);
    tag.backgroundColor = ph ? [UIColor lightGrayColor] : FCRuleTypeColor(rule);
    [front addSubview:tag];
    self.typeTag = tag;

    UITextField *f = [[UITextField alloc] initWithFrame:CGRectMake(40, 2, w - 46, 22)];
    // v73：pos 规则显示可读位置；原文由 rawRule 绑定，保存时按行精确换回
    NSString *shown = ph ? nil : FCPosRuleReadable(rule);
    f.text = shown;
    f.placeholder = ph ? @"新增规则（广告文字）" : nil;
    f.font = [UIFont systemFontOfSize:12];
    f.clearButtonMode = UITextFieldViewModeWhileEditing;
    [f addTarget:self action:@selector(fcTextChanged) forControlEvents:UIControlEventEditingChanged];
    [front addSubview:f];
    self.field = f;

    UILabel *timeLabel = [[UILabel alloc] initWithFrame:CGRectMake(40, 24, w - 46, 14)];
    timeLabel.font = [UIFont systemFontOfSize:9];
    timeLabel.textColor = [UIColor colorWithRed:0.55 green:0.57 blue:0.62 alpha:1];
    timeLabel.text = ph ? @"" : FCRuleTimeText(addedAt);
    [front addSubview:timeLabel];
    self.timeLabel = timeLabel;

    UISwipeGestureRecognizer *sl = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(fcSwipe:)];
    sl.direction = UISwipeGestureRecognizerDirectionLeft; sl.delegate = self;
    [front addGestureRecognizer:sl];
    UISwipeGestureRecognizer *sr = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(fcSwipe:)];
    sr.direction = UISwipeGestureRecognizerDirectionRight; sr.delegate = self;
    [front addGestureRecognizer:sr];

    self.front = front;
    [self addSubview:front];
    return self;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)o { return YES; }
- (void)fcSwipe:(UISwipeGestureRecognizer *)g {
    [self endEditing:YES];
    CGFloat tx = (g.direction == UISwipeGestureRecognizerDirectionLeft) ? -136 : 0;
    [UIView animateWithDuration:0.2 animations:^{
        self.front.frame = CGRectMake(tx, 0, self.front.frame.size.width, self.front.frame.size.height);
    }];
}
- (void)fcEdit {
    [UIView animateWithDuration:0.2 animations:^{
        self.front.frame = CGRectMake(0, 0, self.front.frame.size.width, self.front.frame.size.height);
    }];
    [self.field becomeFirstResponder];
}
- (void)fcDelete { [self removeFromSuperview]; }
- (void)fcTextChanged {
    self.typeTag.text = FCRuleTypeText(self.field.text);
    self.typeTag.backgroundColor = FCRuleTypeColor(self.field.text);
    if (self.isPlaceholder && self.field.text.length && !self.addedAt) {
        self.addedAt = [NSDate date];
        self.timeLabel.text = FCRuleTimeText(self.addedAt);
    }
}
@end

@interface FCPanelWindow : UIWindow <UIGestureRecognizerDelegate>
@end

static FCPanelWindow *gFCPanelWindow = nil;
static UIView *gFCRulePanel = nil;
static UIView *gFCRuleCard = nil;      // v5.1：卡片容器，供空白点击判定

@implementation FCPanelWindow
- (BOOL)canBecomeKeyWindow { return YES; }   // 规则编辑需要键盘
// v5.1：面板「完成 / 点空白」统一走这里，真实收集输入框并保存
- (void)fcCloseAndCommit { FCCloseRulePanelAndCommit(YES); }
// v5.1：只让「点 card 外的遮罩」触发关闭，点输入框/按钮时不误关
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)touch {
    UIView *tv = touch.view;
    if (!tv || tv == gFCRulePanel) return YES;
    // 触摸落在 card 内（输入框/按钮）时交给控件自己处理
    UIView *cur = tv;
    while (cur && cur != gFCRulePanel) {
        if (cur == gFCRuleCard) return NO;
        cur = cur.superview;
    }
    return YES;
}
@end

// 用弱引用包装 UITextField，避免数组强持有导致的复杂释放问题
static void FCCloseRulePanelAndCommit(BOOL commit) {
    if (commit && gFCRulePanel) {
        NSMutableArray *rules = [NSMutableArray array];
        NSMutableDictionary<NSString *, NSNumber *> *meta = [NSMutableDictionary dictionary];
        NSDate *now = [NSDate date];
        // v73：按行顺序收集（而不是遍历所有 UITextField），这样保存后仍是面板显示的添加顺序，
        // 同时把每行的添加时间写回元数据。
        NSMutableArray<FCRuleRow *> *rows = [NSMutableArray array];
        NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:gFCRulePanel];
        NSUInteger idx = 0;
        while (idx < q.count) {
            UIView *v = q[idx++];
            if ([v isKindOfClass:[FCRuleRow class]]) [rows addObject:(FCRuleRow *)v];
            for (UIView *sub in v.subviews) [q addObject:sub];
        }
        for (FCRuleRow *row in rows) {
            NSString *t = row.field.text;
            // v73：只有未编辑过展示串时才换回原始 rawRule；编辑后按用户输入保存
            if (row.rawRule.length && [t isEqualToString:FCPosRuleReadable(row.rawRule)]) {
                t = row.rawRule;
            }
            t = FCJSSafe(t ?: @"");
            if (t.length < 2) continue;
            if (![t hasPrefix:@"@@"] && FCRuleIsRestricted(t)) continue;
            if ([rules containsObject:t]) continue;
            [rules addObject:t];
            NSDate *d = row.addedAt ?: (row.isPlaceholder ? now : nil);
            if (d) meta[t] = @(d.timeIntervalSince1970);
        }
        FCSetUserRules(rules);
        FCSetRuleMeta(meta);
        FCInjectWebViews(YES);
        FCUpdateBadge();
        FCLog(@"规则面板保存 %lu 条（按添加时间）", (unsigned long)rules.count);
    }
    [gFCRulePanel removeFromSuperview];
    gFCRulePanel = nil;
    gFCRuleCard = nil;
    if (gFCPanelWindow) {
        gFCPanelWindow.hidden = YES;
    }
}

static void FCShowRulePanel(void) {
    FCHidePanel();
    if (!gFCPanelWindow) {
        CGRect s = [UIScreen mainScreen].bounds;
        gFCPanelWindow = [[FCPanelWindow alloc] initWithFrame:s];
        gFCPanelWindow.windowLevel = UIWindowLevelAlert + 100;
        if (@available(iOS 13.0, *)) {
            for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
                if ([sc isKindOfClass:[UIWindowScene class]]) {
                    gFCPanelWindow.windowScene = (UIWindowScene *)sc; break;
                }
            }
        }
    }
    CGRect s = [UIScreen mainScreen].bounds;
    gFCPanelWindow.frame = s;
    gFCPanelWindow.hidden = NO;
    [gFCPanelWindow makeKeyWindow];

    // 背景遮罩（点空白处关闭并保存）
    UIView *mask = [[UIView alloc] initWithFrame:s];
    mask.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.45];
    mask.tag = 9528;
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:gFCPanelWindow
                                  action:@selector(fcCloseAndCommit)];
    [mask addGestureRecognizer:tap];
    [gFCPanelWindow addSubview:mask];
    gFCRulePanel = mask;

    CGFloat w = MIN(s.size.width - 32, 380);
    CGFloat cardH = MIN(s.size.height - 160, 560);
    CGFloat x = (s.size.width - w) / 2;
    CGFloat y = (s.size.height - cardH) / 2;
    UIView *card = [[UIView alloc] initWithFrame:CGRectMake(x, y, w, cardH)];
    card.backgroundColor = [UIColor colorWithRed:0.97 green:0.97 blue:0.98 alpha:1.0];
    card.layer.cornerRadius = 14; card.clipsToBounds = YES;
    card.tag = 9528;
    [mask addSubview:card];
    gFCRuleCard = card;

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(16, 12, w - 80, 30)];
    title.text = @"规则管理（按添加时间排序）";
    title.font = [UIFont boldSystemFontOfSize:14];
    title.textColor = [UIColor colorWithRed:0.1 green:0.1 blue:0.12 alpha:1];
    [card addSubview:title];

    // v73：规则多了以后需要能滚动；每行增加添加时间，按添加时间从早到晚排列。
    UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 46, w, cardH - 46)];
    scroll.backgroundColor = [UIColor clearColor];
    scroll.showsVerticalScrollIndicator = YES;
    [card addSubview:scroll];
    CGFloat rowY = 4;
    CGFloat rowW = w - 24;
    NSArray<NSString *> *rules = FCUserRulesSorted();
    for (NSUInteger i = 0; i < rules.count; i++) {
        FCRuleRow *row = [[FCRuleRow alloc] initWithRule:rules[i]
                                                addedAt:FCRuleAddedDate(rules[i])
                                            placeholder:NO
                                                  frame:CGRectMake(12, rowY, rowW, 48)];
        row.tag = 9528;   // 扫描排除
        [scroll addSubview:row];
        rowY += 52;
    }
    // 至少留一个空行方便新增
    FCRuleRow *addRow = [[FCRuleRow alloc] initWithRule:nil addedAt:nil
                                            placeholder:YES
                                                  frame:CGRectMake(12, rowY, rowW, 48)];
    addRow.tag = 9528;
    [scroll addSubview:addRow];
    rowY += 52;
    scroll.contentSize = CGSizeMake(w, MAX(rowY, scroll.bounds.size.height));

    // 「完成」按钮（保存并关闭）
    UIButton *done = [UIButton buttonWithType:UIButtonTypeSystem];
    done.frame = CGRectMake(w - 62, 14, 48, 26);
    [done setTitle:@"完成" forState:UIControlStateNormal];
    [done addTarget:gFCPanelWindow action:@selector(fcCloseAndCommit) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:done];
}

// 面板的按钮/空白关闭统一由 panel window 的 touchesEnded 处理（见下）

static void FCHidePanel(void) {
    FCCloseRulePanelAndCommit(YES);
}

#pragma mark - v14：页面结构诊断面板（原生视图树 + WKWebView DOM）

@interface FCDiagWindow : UIWindow
- (void)fcCloseDiag;
- (void)fcCopyDiag;    // v20：复制全文
- (void)fcCopyBrief;   // v21：复制精简要点（可直接发）
- (void)fcShowCopied:(NSString *)t;
@end
static FCDiagWindow *gFCDiagWindow = nil;
static UITextView *gFCDiagText = nil;
static UILabel *gFCDiagToast = nil;

// v21：从诊断全文提炼精简要点——老大反馈日志几千字发不出去。
// 保留：标题/顶层VC/引擎图例/有广告类型或命中的行/WKWebView摘要；其余细节丢弃。
static NSString *FCDiagBriefString(void) {
    NSString *full = gFCDiagText.text ?: @"";
    NSMutableString *brief = [NSMutableString string];
    NSUInteger kept = 0;
    // v27：DX 源头取证是定位淘宝运营位的唯一新证据，先无条件收进精简版，
    // 避免被前面大段日志（如 40 条网络请求）挤到行数上限之外。
    for (NSString *line in [full componentsSeparatedByString:@"\n"]) {
        if ([line hasPrefix:@"----- DX 动态化源头取证"] ||
            [line hasPrefix:@"[DX类表]"] || [line hasPrefix:@"[DX类]"] ||
            [line hasPrefix:@"[DX方法]"] ||
            [line hasPrefix:@"----- 源头参数取证"] || [line hasPrefix:@"[取证]"] ||
            [line hasPrefix:@"[DXRootView.setData]"] || [line hasPrefix:@"[DXRootView.setTemplateItem]"] ||
            [line hasPrefix:@"[DXScrollerLayoutCell.setViewModel]"]) {
            [brief appendFormat:@"%@\n", line];
            kept++;
        }
    }
    // 每种引擎保留少量代表行，让用户从精简版也能看清页面由哪些板块技术构成
    NSMutableDictionary<NSString *, NSNumber *> *engineQuota = [NSMutableDictionary dictionary];
    const NSUInteger kPerEngine = 3;
    for (NSString *line in [full componentsSeparatedByString:@"\n"]) {
        // v27：DX 行已在开头收录，主循环跳过避免重复占用行数
        if ([line hasPrefix:@"----- DX 动态化源头取证"] ||
            [line hasPrefix:@"[DX类表]"] || [line hasPrefix:@"[DX类]"] ||
            [line hasPrefix:@"[DX方法]"] ||
            [line hasPrefix:@"----- 源头参数取证"] || [line hasPrefix:@"[取证]"] ||
            [line hasPrefix:@"[DXRootView.setData]"] || [line hasPrefix:@"[DXRootView.setTemplateItem]"] ||
            [line hasPrefix:@"[DXScrollerLayoutCell.setViewModel]"]) continue;
        BOOL keep = NO;
        if ([line hasPrefix:@"====="] || [line hasPrefix:@"顶层VC"] ||
            [line hasPrefix:@"用户规则"] || [line hasPrefix:@"  规则"] ||
            [line hasPrefix:@"[引擎图例]"] || [line hasPrefix:@"[提示]"] ||
            [line hasPrefix:@"----- WKWebView"] || [line hasPrefix:@"[网页]"] ||
            [line hasPrefix:@"----- 网络取证"] || [line hasPrefix:@"[请求]"] ||
            [line hasPrefix:@"[已截断]"]) keep = YES;
        if ([line rangeOfString:@"[类型:"].location != NSNotFound) keep = YES;  // 命中广告类的行
        if ([line rangeOfString:@"命中:无"].location == NSNotFound &&
            [line rangeOfString:@"命中:"].location != NSNotFound) keep = YES;     // 命中用户规则的行
        // v21：未命中的板块行也按引擎各留几条，回答「点不中的到底是什么板块」
        if (!keep && [line hasPrefix:@"["]) {
            NSRange rb = [line rangeOfString:@"]"];
            if (rb.location != NSNotFound) {
                NSString *eng = [line substringWithRange:NSMakeRange(1, rb.location - 1)];
                NSUInteger used = [engineQuota[eng] unsignedIntegerValue];
                if (used < kPerEngine) { engineQuota[eng] = @(used + 1); keep = YES; }
            }
        }
        if (keep) {
            [brief appendFormat:@"%@\n", line];
            if (++kept >= 70) { [brief appendString:@"[精简已达70行上限]\n"]; break; }
        }
    }
    return brief.length ? brief : full;
}

@implementation FCDiagWindow
- (BOOL)canBecomeKeyWindow { return YES; }
- (void)fcCloseDiag {
    [self.subviews makeObjectsPerformSelector:@selector(removeFromSuperview)];
    self.hidden = YES;
    gFCDiagText = nil;
    gFCDiagToast = nil;
}
- (void)fcCopyDiag {   // v20：复制全文
    NSString *t = gFCDiagText.text ?: @"";
    if (t.length) [self fcShowCopied:t];
}
- (void)fcCopyBrief {  // v21：复制精简要点
    NSString *t = FCDiagBriefString();
    if (t.length) [self fcShowCopied:t];
}
- (void)fcShowCopied:(NSString *)t {
    [UIPasteboard generalPasteboard].string = t;
    if (gFCDiagToast) {
        gFCDiagToast.text = [NSString stringWithFormat:@"已复制 %lu 字，可直接粘贴发我",
                             (unsigned long)t.length];
        gFCDiagToast.hidden = NO;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ gFCDiagToast.hidden = YES; });
    }
}
@end

static void FCAppendDiagText(NSString *s) {
    if (!gFCDiagText) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        gFCDiagText.text = [gFCDiagText.text stringByAppendingFormat:@"%@\n", s];
        [gFCDiagText scrollRangeToVisible:NSMakeRange(gFCDiagText.text.length, 0)];
    });
}

// v22：规则类型标注——让用户看清存的到底是文字还是指纹，一眼定位点选存了什么
static NSString *FCDiagRuleKind(NSString *rule) {
    if ([rule hasPrefix:@"cls:"]) return @"类名";
    if ([rule hasPrefix:@"pos:"]) return @"位置";
    if ([rule hasPrefix:@"sel:"]) return @"选择器";
    if ([rule hasPrefix:@"img:"]) return @"图片";
    if ([rule hasPrefix:@"tpl:"]) return @"模板";   // v29
    if ([rule hasPrefix:@"path:"]) return @"路径";  // v52
    if ([rule hasPrefix:@"#"] || [rule hasPrefix:@"."]) return @"CSS";
    return @"文字";
}

// v22：诊断命中判定——完整复刻 FCApplyNativeRules 的真实顺序（类名精确 → cls:/pos: 指纹
// → 整棵子树文字）。v21 只看自身文字，导致「隐藏已命中却显示命中:无」的误导，诊断必须
// 和执行隐藏同口径才有排障价值。
static NSString *FCDiagHitRule(UIView *v, NSArray<NSString *> *rules) {
    NSString *vcls = NSStringFromClass([v class]);
    CGRect r = [v convertRect:v.bounds toView:nil];
    CGFloat sw = [UIScreen mainScreen].bounds.size.width;
    CGFloat sh = [UIScreen mainScreen].bounds.size.height;
    for (NSString *rule in rules) {
        if (rule.length >= 5 && [rule isEqualToString:vcls]) return rule;              // 类名精确
        if (FCRuleMatchesFingerprint(rule, vcls, r, sw, sh)) return rule;                // cls:/pos:
        if (FCViewMatchesPathRule(v, rule)) return rule;                                 // v52：path:
    }
    NSArray *texts = FCTextsOf(v);                                                       // 整棵子树文字
    for (NSString *s in texts)
        for (NSString *rule in rules)
            if (FCRuleMatchesText(rule, s)) return rule;
    return nil;
}

// v22：取宿主顶层 VC——FCDiagWindow 自己可以成为 keyWindow，导致 FCTopViewController 拿到
// 插件窗（无 rootVC）显示「顶层VC:-」。遍历所有非插件 window，找第一个有 rootVC 的。
static UIViewController *FCHostTopVC(void) {
    for (UIWindow *w in FCAllWindows()) {
        NSString *wc = NSStringFromClass([w class]);
        if ([wc isEqualToString:@"FCBadgeWindow"] || [wc isEqualToString:@"FCPanelWindow"] ||
            [wc isEqualToString:@"FCDiagWindow"]) continue;
        if ([wc hasPrefix:@"UIStatusBar"] || [wc hasPrefix:@"UITextEffects"] ||
            [wc hasPrefix:@"UIRemoteKeyboard"]) continue;
        UIViewController *vc = w.rootViewController;
        if (!vc) continue;
        int guard = 0;
        while (vc.presentedViewController && guard++ < 12) vc = vc.presentedViewController;
        return vc;
    }
    return nil;
}

// v27：DX 动态化源头取证（纯只读，不 hook、不改任何运行时行为）。
// 淘宝运营位诊断「命中✓仍可见」= DX 引擎重绘恢复，Pure 视图层删除已到天花板；静态二进制
// 看不到 Swift/ObjC 方法名，必须运行时取证才能定位源头拦截点，不能继续猜容器层级。
static void FCAppendDXMethodProbe(void) {
    // ①扫全部已注册类，反推真机上 DX/动态化的真实类名（从证据反推前缀，不猜）
    unsigned int nc = 0;
    Class *all = objc_copyClassList(&nc);
    NSMutableArray<NSString *> *dxClasses = [NSMutableArray array];
    if (all) {
        for (unsigned int i = 0; i < nc; i++) {
            const char *raw = class_getName(all[i]);
            if (!raw) continue;
            NSString *cn = [NSString stringWithUTF8String:raw];
            if (cn.length < 2) continue;
            if ([cn hasPrefix:@"DX"] || [cn rangeOfString:@"TurboUI"].location != NSNotFound ||
                [cn rangeOfString:@"Weex"].location != NSNotFound) {
                if (![dxClasses containsObject:cn] && dxClasses.count < 40) [dxClasses addObject:cn];
            }
        }
        free(all);                                  // objc_copyClassList 返回 malloc 数组必须 free
    }
    FCAppendDiagText([NSString stringWithFormat:@"[DX类表] 扫到 %lu 个 DX/动态化类:",
                      (unsigned long)dxClasses.count]);
    for (NSUInteger i = 0; i < dxClasses.count; i += 4) {
        NSUInteger e = MIN(i + 4, dxClasses.count);
        NSMutableArray *chunk = [NSMutableArray array];
        for (NSUInteger j = i; j < e; j++) [chunk addObject:dxClasses[j]];
        FCAppendDiagText([@"[DX类] " stringByAppendingString:[chunk componentsJoinedByString:@","]]);
    }

    // ②关键类方法清单：自身 + 两层父类 selector，定位 data/bind/render 源头入口
    NSArray<NSString *> *keys = @[
        @"DXRootView", @"DXRootViewWrapperView", @"DXBaseDataParser",
        @"DXImageView", @"DXTextView", @"DXScrollerLayoutCell",
        @"DXCardModel", @"_TtC23TurboUIBuilderFramework11DXCardModel"
    ];
    for (NSString *name in keys) {
        Class c = NSClassFromString(name);
        if (!c) {
            FCAppendDiagText([NSString stringWithFormat:@"[DX方法] %@: 类不存在", name]);
            continue;
        }
        NSMutableArray<NSString *> *sels = [NSMutableArray array];
        Class cur = c;
        int depth = 0;
        while (cur && depth++ < 3 && sels.count < 45) {
            unsigned int n = 0;
            Method *list = class_copyMethodList(cur, &n);
            for (unsigned int i = 0; i < n && sels.count < 45; i++) {
                NSString *sn = NSStringFromSelector(method_getName(list[i]));
                if (!sn.length) continue;
                [sels addObject:([cur isEqual:c] ? sn : [sn stringByAppendingString:@"(父)"])];
            }
            if (list) free(list);                   // class_copyMethodList 的 Method* 也要 free
            cur = class_getSuperclass(cur);
        }
        FCAppendDiagText([NSString stringWithFormat:@"[DX方法] %@(%lu): %@",
            name, (unsigned long)sels.count, [sels componentsJoinedByString:@","]]);
    }
}

// v28：源头参数取证日志——Deep 档 hook 写入、诊断面板读取，提前定义避免前向引用
#ifdef FC_DEEP_HOOKS
static NSMutableArray<NSString *> *gFCProbeLog = nil;
static NSMutableArray<NSString *> *gFCProbeHits = nil;
static NSMutableArray<NSString *> *gFCProbeDeep = nil;   // v31：secondfloor 深层文案路径取证
static NSUInteger gFCProbeDropped = 0;
#endif

// v35：统计子树有效文字条数（上限3即止，供白块候选判定；浅层即可，深容器不必全扫）
static NSUInteger FCCountSubTexts(UIView *v, int depth) {
    if (!v || depth > 8) return 0;
    NSUInteger n = FCOwnTextOf(v).length ? 1 : 0;
    if (n >= 3) return n;
    for (UIView *s in v.subviews) {
        n += FCCountSubTexts(s, depth + 1);
        if (n >= 3) break;
    }
    return n;
}

// v36：兜底只读诊断——列出「看起来在撑高度的大容器」。
// v36 三处修正（v35 真机误报「无」、但截图白块明摆着的根因）：
//   ① UIScrollView/UICollectionView/UITableView 不再直接排除，只报告类名由人判断（撑高度常是它们）
//   ② 子树有效文字阈值 2 → 8（白块右侧挂着秒杀卡片多文字，v35 被这条全挡掉）
//   ③ 已压0容器也列出并标 originalFrame（v35 直接跳过，看不到被 DX 重设 frame 的容器）
static void FCAppendBlankContainerDiag(void) {
    CGFloat sw = [UIScreen mainScreen].bounds.size.width;
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    // v36：只排除真正的系统 chrome 与叶子控件；滚动/列表容器保留为候选
    NSArray *hardExclude = @[@"UIWindow", @"UITabBar", @"UINavigationBar", @"UIToolbar",
                             @"UILabel", @"UIImageView", @"UIButton", @"WKWebView",
                             @"UISwitch", @"UISlider"];
    for (UIWindow *w in FCAllWindows()) {
        NSString *wc = NSStringFromClass([w class]);
        if ([wc isEqualToString:@"FCBadgeWindow"] || [wc isEqualToString:@"FCPanelWindow"] ||
            [wc isEqualToString:@"FCDiagWindow"]) continue;
        NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:w];
        NSUInteger idx = 0;
        while (idx < q.count && idx < 1500 && out.count < 10) {
            UIView *v = q[idx++];
            for (UIView *sub in v.subviews) [q addObject:sub];
            NSString *cls = NSStringFromClass([v class]);
            BOOL excluded = NO;
            for (NSString *e in hardExclude) if ([cls isEqualToString:e]) { excluded = YES; break; }
            if (excluded) continue;
            CGRect r = [v convertRect:v.bounds toView:nil];
            if (r.size.width < sw * 0.75 || r.size.height < 120 || r.size.height > 700) continue;
            if (r.origin.y < 60 || r.origin.y > 780) continue;
            NSUInteger txt = FCCountSubTexts(v, 0);
            if (txt > 8) continue;                       // v36：2 → 8，放宽挂了秒杀卡片的坑位
            NSString *tpl = gFCTplBridge ? [gFCTplBridge objectForKey:v] : nil;
            BOOL blocked = tpl.length ? FCTplIsBlocked(tpl) : NO;
            FCFlattenRecord *zr = objc_getAssociatedObject(v, &kFCZeroRec);
            NSString *orig = zr ? [NSString stringWithFormat:@" 原%.0fx%.0f",
                                   zr.originalFrame.size.width, zr.originalFrame.size.height] : @"";
            [out addObject:[NSString stringWithFormat:
                @"[白块候选] %@ | %.0f,%.0f %.0fx%.0f | 子%lu 文%lu | 压:%@%@ | tpl:%@ 拦:%@",
                cls, r.origin.x, r.origin.y, r.size.width, r.size.height,
                (unsigned long)v.subviews.count, (unsigned long)txt,
                zr ? @"是" : @"否", orig, tpl.length ? tpl : @"-", blocked ? @"是" : @"否"]];
        }
    }
    if (!out.count) FCAppendDiagText(@"[白块候选] 无（放宽判据后仍未发现大容器）");
    else FCAppendDiagText(@"[白块候选] 放宽判据后候选:");
    for (NSString *line in out) FCAppendDiagText(line);
}

// v36：坐标反查——白块区采样点（首页推荐tab，屏幕 y≈140~550）覆盖的所有大容器。
// 按面积从小到大排：最小的最可能是真正撑高度的内容容器，最大的是页面根容器。
// 这是「诊断要覆盖问题对象本身不可见」的落地：白块=无文字大容器，按坐标抓比按文字抓可靠。
static void FCAppendCoordinateProbe(void) {
    CGFloat sw = [UIScreen mainScreen].bounds.size.width;
    NSArray *pts = @[[NSValue valueWithCGPoint:CGPointMake(sw * 0.5, 200)],
                     [NSValue valueWithCGPoint:CGPointMake(sw * 0.5, 350)],
                     [NSValue valueWithCGPoint:CGPointMake(sw * 0.5, 500)]];
    NSMutableArray<NSDictionary *> *items = [NSMutableArray array];
    for (UIWindow *w in FCAllWindows()) {
        NSString *wc = NSStringFromClass([w class]);
        if ([wc isEqualToString:@"FCBadgeWindow"] || [wc isEqualToString:@"FCPanelWindow"] ||
            [wc isEqualToString:@"FCDiagWindow"]) continue;
        NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:w];
        NSUInteger idx = 0;
        while (idx < q.count && idx < 1500) {
            UIView *v = q[idx++];
            for (UIView *sub in v.subviews) [q addObject:sub];
            CGRect r = [v convertRect:v.bounds toView:nil];
            if (r.size.width < sw * 0.5 || r.size.height < 80) continue;
            BOOL cover = NO;
            for (NSValue *nv in pts) if (CGRectContainsPoint(r, nv.CGPointValue)) { cover = YES; break; }
            if (!cover) continue;
            NSString *cls = NSStringFromClass([v class]);
            NSString *tpl = gFCTplBridge ? [gFCTplBridge objectForKey:v] : nil;
            BOOL zeroed = objc_getAssociatedObject(v, &kFCZeroRec) != nil;
            NSString *line = [NSString stringWithFormat:
                @"[坐标] %@ | %.0f,%.0f %.0fx%.0f | 压:%@ a%.2f | 子%lu | tpl:%@",
                cls, r.origin.x, r.origin.y, r.size.width, r.size.height,
                zeroed ? @"是" : @"否", v.alpha, (unsigned long)v.subviews.count,
                tpl.length ? tpl : @"-"];
            [items addObject:@{@"area": @(r.size.width * r.size.height), @"line": line}];
        }
    }
    if (!items.count) {
        FCAppendDiagText(@"[坐标反查] 采样点无覆盖容器");
        return;
    }
    [items sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [a[@"area"] compare:b[@"area"]];
    }];
    FCAppendDiagText([NSString stringWithFormat:
        @"[坐标反查] 白块采样点(x中心,y=200/350/500)覆盖大容器 %lu 个(按面积小→大):",
        (unsigned long)items.count]);
    NSUInteger lim = items.count > 14 ? 14 : items.count;
    for (NSUInteger i = 0; i < lim; i++) FCAppendDiagText(items[i][@"line"]);
}

// v36：已压0容器清单——列出所有高度≥100的压0记录，含原始frame与当前frame。
// 专抓「压0后 DX 又重设 frame 回来」：originalFrame 是白块区域、当前 frame 却恢复成大尺寸，
// 就说明每轮重压没压住那层，白块正是它撑的。
static void FCAppendZeroedList(void) {
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    for (FCFlattenRecord *rec in gFCFlattened) {
        if (!rec.zeroCollapsed) continue;
        CGRect orig = rec.originalFrame;
        if (orig.size.height < 100) continue;
        UIView *v = rec.view;
        CGRect now = v ? [v convertRect:v.bounds toView:nil] : CGRectZero;
        // v43：加「留白」——该记录原来占多少高度，就是压了以后留下多少空白
        [out addObject:[NSString stringWithFormat:
            @"[压0清单] %@ | 原%.0f,%.0f %.0fx%.0f → 今 %.0fx%.0f a%.2f | 留白%.0fpt 父=%@ | %@",
            NSStringFromClass([v class]), orig.origin.x, orig.origin.y,
            orig.size.width, orig.size.height, now.size.width, now.size.height,
            v ? v.alpha : -1, orig.size.height,
            v.superview ? NSStringFromClass([v.superview class]) : @"-",
            rec.rule.length ? rec.rule : @"-"]];
    }
    for (FCFlattenRecord *rec in (gFCSourceZeroed ?: @[])) {
        CGRect orig = rec.originalFrame;
        if (orig.size.height < 100) continue;
        UIView *v = rec.view;
        CGRect now = v ? [v convertRect:v.bounds toView:nil] : CGRectZero;
        [out addObject:[NSString stringWithFormat:
            @"[压0清单·源] %@ | 原%.0f,%.0f %.0fx%.0f → 今 %.0fx%.0f a%.2f | 留白%.0fpt 父=%@ | %@",
            NSStringFromClass([v class]), orig.origin.x, orig.origin.y,
            orig.size.width, orig.size.height, now.size.width, now.size.height,
            v ? v.alpha : -1, orig.size.height,
            v.superview ? NSStringFromClass([v.superview class]) : @"-",
            rec.rule.length ? rec.rule : @"-"]];
    }
    // v43：留白合计——直接回答「现在页面空了多少」
    {
        CGFloat wh = FCWhiteSpaceEstimate();
        CGFloat sh = [UIScreen mainScreen].bounds.size.height;
        FCAppendDiagText([NSString stringWithFormat:
            @"[留白] 合计 %.0fpt（约 %.0f%% 屏高，大块免压=%@，阈值%.0fpt）",
            wh, sh > 0 ? wh / sh * 100 : 0,
            FCBigBlockPassOn() ? @"开" : @"关", kFCBigBlockH]);
    }
    // v49：顶部保护区——满宽且整条落在顶部 22% 屏内的不压（搜索框/导航条）。
    // 老大原话：「这个搜索框是要保留的」。跳过的节点数放这里，便于确认闸门有没有生效。
    {
        CGFloat sh2 = [UIScreen mainScreen].bounds.size.height;
        FCAppendDiagText([NSString stringWithFormat:
            @"[顶部保护区] 跳过 %lu 个节点（满宽 && 高≤70pt && 下沿≤%.0fpt(屏高20%%) 才算搜索/导航条）",
            (unsigned long)gFCTopProtectedSkips, sh2 * 0.20]);
        // v51：内容保护——矩形内含输入控件（真正的搜索输入框）就一律不压
        FCAppendDiagText([NSString stringWithFormat:
            @"[输入控件保护] 本轮找到 %lu 个输入控件 / 拦下 %lu 个含输入控件的命中",
            (unsigned long)gFCSearchRectCount, (unsigned long)gFCSearchGuardSkips]);
    }
    if (!out.count) FCAppendDiagText(@"[压0清单] 无高度≥100的压0记录");    else {
        FCAppendDiagText([NSString stringWithFormat:@"[压0清单] 高度≥100的压0记录 %lu 条:",
                          (unsigned long)out.count]);
        NSUInteger lim = out.count > 12 ? 12 : out.count;
        for (NSUInteger i = 0; i < lim; i++) FCAppendDiagText(out[i]);
    }
    // v45：行高归零取证——「压了但还留白」时，看这里就知道是没登记上还是代理没接管。
#ifdef FC_DEEP_HOOKS
    {
        NSUInteger rows = 0;
        for (UITableView *tv in gFCRowMarks.keyEnumerator)
            rows += [[gFCRowMarks objectForKey:tv] count];
        if (gFCRowMarks.count) {
            FCAppendDiagText([NSString stringWithFormat:
                @"[行高归零] 已接管代理 %lu 个 / 登记表格 %lu 个 / 归零行 %lu 行",
                (unsigned long)gFCRowHookedKeys.count,
                (unsigned long)gFCRowMarks.count, (unsigned long)rows]);
        } else {
            FCAppendDiagText([NSString stringWithFormat:
                @"[行高归零] 未登记行（已接管代理 %lu 个）；目标不是 UITableViewCell 或还没点选",
                (unsigned long)gFCRowHookedKeys.count]);
        }
        if (gFCRowProbe.length)
            FCAppendDiagText([@"[行高归零·代理] " stringByAppendingString:gFCRowProbe]);
        // v49：系统 hook 取证——老大要验证「打开它留白是否真的归零」，这里能看清装了哪些
        {
            NSMutableArray *sysNames = [NSMutableArray array];
            for (NSString *k in gFCRowHookedKeys) {
                if ([k hasPrefix:@"UITableView|"]) {
                    [sysNames addObject:[@"表格." stringByAppendingString:
                                        [k componentsSeparatedByString:@"|"].lastObject]];
                } else if ([k rangeOfString:@"Layout|"].location != NSNotFound) {
                    [sysNames addObject:[@"布局." stringByAppendingString:
                                        [k componentsSeparatedByString:@"|"].lastObject]];
                }
            }
            FCAppendDiagText([NSString stringWithFormat:
                @"[系统hook] 开关=%@ 已接管系统方法=%@（关掉立刻恢复，不必重启）",
                FCSystemHookOn() ? @"开" : @"关",
                sysNames.count ? [sysNames componentsJoinedByString:@" / "] : @"无"]);
        }
    }
#else
    FCAppendDiagText(@"[行高归零] Pure 档不支持（零 hook）");
#endif
}

// v40：高度归属诊断——白块到底是「内容撑的」还是「高度规格给的」。
// 打印每个被拦 DXRootView 的高度规格值/类型、宿主列表类名、是否已归零；
// 若全是 spec=nil 或 非NSNumber，下一版就知道该换哪个字段下手，不用再猜。
static void FCAppendHeightOwnerDiag(void) {
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    for (UIWindow *w in FCAllWindows()) {
        NSString *wc = NSStringFromClass([w class]);
        if ([wc hasPrefix:@"FC"]) continue;
        NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:w];
        NSUInteger i = 0;
        while (i < q.count && i < 1200) {
            UIView *v = q[i++];
            for (UIView *s in v.subviews) [q addObject:s];
            if (![NSStringFromClass([v class]) isEqualToString:@"DXRootView"]) continue;
            if (!objc_getAssociatedObject(v, &kFCBlockedRoot) &&
                !objc_getAssociatedObject(v, &kFCZeroRec)) continue;
            // v41：只查「有没有 setter」，不读 originalHeightSpec 的值——
            // 上一版就是读回值把垃圾指针当对象 retain 崩掉的（objc_retain 0x3fffffff）。
            BOOL canSet = [v respondsToSelector:@selector(setOriginalHeightSpec:)];
            UIView *host = v.superview; int g = 0;
            while (host && g++ < 10 && ![host isKindOfClass:[UICollectionView class]] &&
                   ![host isKindOfClass:[UITableView class]]) host = host.superview;
            CGRect r = [v convertRect:v.bounds toView:nil];
            [out addObject:[NSString stringWithFormat:
                @"%@ | %.0fx%.0f @y%.0f | setter=%@ | 宿主=%@ | 已归零=%@",
                NSStringFromClass([v class]), r.size.width, r.size.height, r.origin.y,
                canSet ? @"有" : @"无",
                host ? NSStringFromClass([host class]) : @"无",
                objc_getAssociatedObject(v, &kFCHeightZeroed) ? @"是" : @"否"]];
        }
    }
    FCAppendDiagText([NSString stringWithFormat:
        @"[高度归零] 成功 %lu / 跳过 %lu（v41 只写不读，不再读 spec 旧值）",
        (unsigned long)gFCHeightZeroOK, (unsigned long)gFCHeightZeroSkip]);
    // v41：把 setter 的 type encoding 打出来——上版闪退就是「参数根本不是对象」，
    // v=void、@=对象、{CGSize=dd}=结构体传值。看到结构体就说明得按值再调一次。
    FCAppendDiagText([NSString stringWithFormat:@"[高度签名] setOriginalHeightSpec: %@",
                      gFCHeightSetEnc.length ? gFCHeightSetEnc : @"(未取到/未装载Deep档)"]);
    if (!out.count) { FCAppendDiagText(@"[高度归属] 当前无被拦 DXRootView（可能还没滚到运营位）"); return; }
    FCAppendDiagText([NSString stringWithFormat:@"[高度归属] 被拦 root %lu 个:", (unsigned long)out.count]);
    NSUInteger n = MIN(out.count, (NSUInteger)8);
    for (NSUInteger k = 0; k < n; k++) FCAppendDiagText([@"[高度] " stringByAppendingString:out[k]]);
}

// 异步收集：原生视图树 + 每个 WKWebView 的 DOM 摘要，全部写进诊断文本框
static void FCFillDiagnose(void) {
    FCAppendDiagText(@"===== FC 页面诊断 v73 =====");
    FCAppendDiagText([NSString stringWithFormat:@"顶层VC: %@", NSStringFromClass([FCHostTopVC() class]) ?: @"-"]);
    NSArray<NSString *> *diagUserRules = FCUserRules();
    FCAppendDiagText([NSString stringWithFormat:@"用户规则 %lu 条 / 内置命中 %lu / 被挡节点 %lu（累计动作 %lu 轮）%@",
        (unsigned long)diagUserRules.count, (unsigned long)gFCBuiltinHits,
        (unsigned long)gFCBlockedUnique, (unsigned long)gFCBuiltinBlocked,
        gFCPaused ? @" / 已暂停拦截" : @""]);
    // v32：压0塌陷状态——让用户看清当前有几个窗口被压成0、累计压制多少次（对抗DX重绘）
    NSUInteger zeroNow = 0;
    for (FCFlattenRecord *rec in gFCFlattened)
        if (rec.zeroCollapsed && rec.view && rec.view.window) zeroNow++;
    NSUInteger srcZero = gFCSourceZeroed ? gFCSourceZeroed.count : 0;
    FCAppendDiagText([NSString stringWithFormat:@"[压0] 当前压住 %lu 个节点（在树） / 记录 %lu 条 / 源头压0容器 %lu / 重压动作累计 %lu 次",
        (unsigned long)zeroNow, (unsigned long)gFCFlattened.count,
        (unsigned long)srcZero, (unsigned long)gFCZeroApplied]);
    FCAppendBlankContainerDiag();     // v35/v36：白块候选容器（v36 放宽判据）
    FCAppendCoordinateProbe();        // v36：白块坐标反查——按采样点抓覆盖它的大容器(面积小→大)
    FCAppendZeroedList();             // v36：已压0容器清单——抓「压0后DX重设frame回来」撑白块的那层
    FCAppendHeightOwnerDiag();        // v40：高度归属——spec 值/类型 + 宿主列表 + 归零计数
    // v22：逐条打印规则真实内容 + 类型——老大一眼看清点选到底存了文字还是 cls:/pos: 指纹
    for (NSUInteger i = 0; i < diagUserRules.count; i++) {
        NSString *rule = diagUserRules[i];
        FCAppendDiagText([NSString stringWithFormat:@"  规则%lu[%@]: %@", (unsigned long)(i + 1),
                          FCDiagRuleKind(rule), rule]);
    }
    // v20：引擎图例——让用户看懂每个板块底层是哪类技术，回答「为什么有的选不中」
    FCAppendDiagText(@"[引擎图例] 原生=UIKit控件 / DX动态=阿里DX-Weex原生动态化 / RN=ReactNative / H5=WKWebView内DOM / Flutter / 小程序");
    FCAppendDiagText(@"[提示] 满屏但 DOM空 的 WKWebView 是空壳容器，内容实际是原生/DX，点选按元素真实引擎走。");
    // 1) 原生视图树（v21：自身文字 + 去重 + 限量，解决日志过长发不出去）
    NSArray *rules = FCEffectiveRules();
    NSMutableSet *seen = [NSMutableSet set];       // v21：去重集合
    __block NSUInteger lines = 0;                 // v21：行数上限
    const NSUInteger kMaxDiagLines = 80;          // v21：正文最多 80 行
    for (UIWindow *w in FCAllWindows()) {
        NSString *wc = NSStringFromClass([w class]);
        if ([wc isEqualToString:@"FCBadgeWindow"] || [wc isEqualToString:@"FCPanelWindow"] ||
            [wc isEqualToString:@"FCDiagWindow"]) continue;
        NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:w];
        NSUInteger idx = 0;
        while (idx < q.count && idx < 800 && lines < kMaxDiagLines) {
            UIView *v = q[idx++];
            NSString *joined = FCOwnTextOf(v);     // v21：只取自身文字（仅用于显示，不用于判定命中）
            if (joined.length) {
                CGRect r = [v convertRect:v.bounds toView:nil];
                // v22：命中判定改用 FCDiagHitRule（复刻隐藏的真实口径：类名+指纹+子树文字），
                // 不再只用 joined 自身文字——否则隐藏已生效也会误报「命中:无」。
                NSString *matchedRule = FCDiagHitRule(v, rules);
                NSString *matchShow = matchedRule ? [@"✓" stringByAppendingString:matchedRule] : @"无";
                NSString *vcls = NSStringFromClass([v class]);
                FCAdType at = FCAdTypeOfClass(vcls);
                NSString *typeTag = (at != FCAdTypeUnknown)
                    ? [NSString stringWithFormat:@"[类型:%@]", FCAdTypeName(at)] : @"";
                FCEngine eng = FCEngineOfView(v);
                NSString *engTag = [NSString stringWithFormat:@"[%@]", FCEngineName(eng)];
                // v21：去重 key = 类名+文字+量化位置（同元素跨容器不再重复输出）
                NSString *key = [NSString stringWithFormat:@"%@|%@|%.0f,%.0f",
                                 vcls, joined, r.origin.x, r.origin.y];
                if (![seen containsObject:key]) {
                    [seen addObject:key];
                    FCAppendDiagText([NSString stringWithFormat:@"%@%@ %@ | %@ | %.0f,%.0f %.0fx%.0f | 命中:%@",
                        engTag, typeTag, vcls, joined,
                        r.origin.x, r.origin.y, r.size.width, r.size.height, matchShow]);
                    lines++;
                }
            }
            for (UIView *sub in v.subviews) [q addObject:sub];
        }
        if (lines >= kMaxDiagLines) {
            FCAppendDiagText(@"[已截断] 正文达 80 行上限；可用「复制精简」发送要点。");
            break;
        }
    }
    // 2) WKWebView：注入诊断 JS，回传 body 直系运营文案 + 图片名 + 数量
    Class wk = NSClassFromString(@"WKWebView"); if (!wk) { FCAppendDiagText(@"无 WKWebView 类"); return; }
    SEL sel = NSSelectorFromString(@"evaluateJavaScript:completionHandler:");
    NSString *js = @"(function(){var a=document.querySelectorAll('div,li,a,section,article,img,span,p');"
        "var out=[],n=0;for(var i=0;i<a.length&&n<25;i++){var e=a[i];"
        "var t=(e.innerText||e.textContent||'').trim();"
        "var src=e.getAttribute('src')||e.getAttribute('data-src')||'';"
        "var bg=(e.style&&e.style.backgroundImage||'');"
        "if((t&&t.length>=2&&t.length<=60)||src||bg){out.push(e.tagName+'.'+(''+e.className).split(/\\s+/)[0]+' | '+t.slice(0,40)+' | '+src.split('/').pop().slice(0,30)+' | '+bg.slice(0,40));n++;}}"
        "return out.join('\\n')||'(DOM空)';})()";
    __block NSUInteger found = 0;
    for (UIWindow *w in FCAllWindows()) {
        NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:w]; NSUInteger idx = 0;
        while (idx < q.count && idx < 400) {
            UIView *v = q[idx++];
            if ([v isKindOfClass:wk] && [v respondsToSelector:sel]) {
                found++;
                CGRect r = [v convertRect:v.bounds toView:nil];
                FCAppendDiagText([NSString stringWithFormat:@"----- WKWebView #%lu frame %.0f,%.0f %.0fx%.0f -----",
                    (unsigned long)found, r.origin.x, r.origin.y, r.size.width, r.size.height]);
                IMP imp = [v methodForSelector:sel];
                ((void (*)(id, SEL, NSString *, void (^)(id, NSError *)))imp)
                    (v, sel, js, ^(id result, NSError *err){
                        NSString *txt = err ? [NSString stringWithFormat:@"JS错误:%@", err.localizedDescription]
                                            : ([result isKindOfClass:[NSString class]] ? result : @"(无返回)");
                        for (NSString *line in [txt componentsSeparatedByString:@"\n"])
                            FCAppendDiagText([@"[网页] " stringByAppendingString:line]);
                    });
            }
            for (UIView *sub in v.subviews) [q addObject:sub];
        }
    }
    if (!found) FCAppendDiagText(@"未找到 WKWebView——运营位大概率是原生绘制");
    // v23：进程内网络取证结果——旁听到的请求 URL（只读，不改包）
    FCAppendDiagText([NSString stringWithFormat:@"----- 网络取证 %@ (%lu 条) -----",
        gFCNetLogOn ? @"开" : @"关", (unsigned long)(gFCNetLog ? gFCNetLog.count : 0)]);
    if (gFCNetLog.count) {
        NSUInteger show = MIN(gFCNetLog.count, 40);
        for (NSUInteger i = 0; i < show; i++)
            FCAppendDiagText([@"[请求] " stringByAppendingString:gFCNetLog[i]]);
        if (gFCNetLog.count > show)
            FCAppendDiagText([NSString stringWithFormat:@"[请求] ...还有 %lu 条(全文复制可见)",
                              (unsigned long)(gFCNetLog.count - show)]);
    } else if (gFCNetLogOn) {
        FCAppendDiagText(@"[请求] 暂未捕获——开启后请操作 App 几秒再诊断");
    }
    // v27：DX 源头取证——只读列类表/方法名，供 Deep 档精准 hook 定位（不改隐藏逻辑）
    FCAppendDiagText(@"----- DX 动态化源头取证（只读）-----");
    FCAppendDXMethodProbe();
#ifdef FC_DEEP_HOOKS
    // v28：源头参数取证——确认广告文案到底在不在 DX 数据里（只旁听，不改行为）
    FCAppendDiagText(@"----- 源头参数取证（Deep档·只读）-----");
    if (gFCProbeHits.count) {
        FCAppendDiagText([NSString stringWithFormat:@"[取证] ★命中广告数据 %lu 条:",
                          (unsigned long)gFCProbeHits.count]);
        for (NSString *line in gFCProbeHits) FCAppendDiagText(line);
    }
    if (gFCProbeLog.count) {
        FCAppendDiagText([NSString stringWithFormat:@"[取证] 普通参数 %lu 条:",
                          (unsigned long)gFCProbeLog.count]);
        for (NSString *line in gFCProbeLog) FCAppendDiagText(line);
    }
    if (!gFCProbeHits.count && !gFCProbeLog.count)
        FCAppendDiagText(@"[取证] 未捕获——请打开有广告的页面停留几秒再诊断");
    if (gFCProbeDropped)
        FCAppendDiagText([NSString stringWithFormat:@"[取证] 另有 %lu 条重复/超限未记",
                          (unsigned long)gFCProbeDropped]);
    // v31：secondfloor 深层文案路径——判定广告文案能否在数据层精准删除
    FCAppendDiagText(@"----- secondfloor 文案深扫（判定item级过滤）-----");
    if (gFCProbeDeep.count) {
        for (NSString *line in gFCProbeDeep) FCAppendDiagText([@"[深扫] " stringByAppendingString:line]);
    } else {
        FCAppendDiagText(@"[深扫] 未捕获 secondfloor 数据——若日志有[源头拦截]secondfloor=已掐断(正常)，否则请留在首页推荐tab几秒再诊断");
    }
#else
    FCAppendDiagText(@"----- 源头参数取证：仅 Deep 档提供（当前 Pure 档零 hook）-----");
#endif
    FCAppendDiagText(@"===== 诊断结束（点顶部「复制精简」粘贴发我，无需截图）=====");
}

static void FCShowDiagnose(void) {
    FCHidePanel();
    CGRect s = [UIScreen mainScreen].bounds;
    if (!gFCDiagWindow) {
        gFCDiagWindow = [[FCDiagWindow alloc] initWithFrame:s];
        gFCDiagWindow.windowLevel = UIWindowLevelAlert + 110;
        if (@available(iOS 13.0, *)) {
            for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
                if ([sc isKindOfClass:[UIWindowScene class]]) {
                    gFCDiagWindow.windowScene = (UIWindowScene *)sc; break;
                }
            }
        }
    }
    [gFCDiagWindow.subviews makeObjectsPerformSelector:@selector(removeFromSuperview)];
    gFCDiagWindow.frame = s;
    UIView *bg = [[UIView alloc] initWithFrame:s];
    bg.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.96];
    [gFCDiagWindow addSubview:bg];

    // v21：顶部固定「关闭 / 复制精简 / 复制全文」三按钮，TextView 从 y=92 起不覆盖按钮
    CGFloat barH = 92;
    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(16, 10, s.size.width - 32, 28)];
    title.text = @"页面诊断 · 优先点「复制精简」发我";
    title.textColor = [UIColor whiteColor];
    title.font = [UIFont boldSystemFontOfSize:14];
    [bg addSubview:title];

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    close.frame = CGRectMake(12, 46, 62, 36);
    [close setTitle:@"关闭" forState:UIControlStateNormal];
    close.titleLabel.font = [UIFont systemFontOfSize:14];
    close.backgroundColor = [UIColor colorWithWhite:0.92 alpha:0.18];
    close.layer.cornerRadius = 8;
    [close addTarget:gFCDiagWindow action:@selector(fcCloseDiag) forControlEvents:UIControlEventTouchUpInside];
    [bg addSubview:close];

    UIButton *brief = [UIButton buttonWithType:UIButtonTypeSystem];
    brief.frame = CGRectMake(82, 46, 122, 36);
    [brief setTitle:@"复制精简" forState:UIControlStateNormal];
    brief.titleLabel.font = [UIFont systemFontOfSize:14];
    brief.backgroundColor = [UIColor colorWithRed:0.15 green:0.65 blue:0.35 alpha:0.5];
    brief.layer.cornerRadius = 8;
    [brief addTarget:gFCDiagWindow action:@selector(fcCopyBrief) forControlEvents:UIControlEventTouchUpInside];
    [bg addSubview:brief];

    UIButton *copy = [UIButton buttonWithType:UIButtonTypeSystem];
    copy.frame = CGRectMake(212, 46, 112, 36);
    [copy setTitle:@"复制全文" forState:UIControlStateNormal];
    copy.titleLabel.font = [UIFont systemFontOfSize:14];
    copy.backgroundColor = [UIColor colorWithRed:0.15 green:0.55 blue:0.95 alpha:0.35];
    copy.layer.cornerRadius = 8;
    [copy addTarget:gFCDiagWindow action:@selector(fcCopyDiag) forControlEvents:UIControlEventTouchUpInside];
    [bg addSubview:copy];

    gFCDiagToast = [[UILabel alloc] initWithFrame:CGRectMake(332, 46, s.size.width - 342, 36)];
    gFCDiagToast.textColor = [UIColor colorWithRed:0.5 green:1.0 blue:0.6 alpha:1];
    gFCDiagToast.font = [UIFont systemFontOfSize:11];
    gFCDiagToast.numberOfLines = 2;
    gFCDiagToast.hidden = YES;
    [bg addSubview:gFCDiagToast];

    gFCDiagText = [[UITextView alloc] initWithFrame:CGRectMake(12, barH, s.size.width - 24, s.size.height - barH - 16)];
    gFCDiagText.backgroundColor = [UIColor clearColor];
    gFCDiagText.textColor = [UIColor colorWithRed:0.6 green:1.0 blue:0.7 alpha:1];
    gFCDiagText.font = [UIFont fontWithName:@"Menlo" size:10];
    gFCDiagText.editable = NO;
    gFCDiagText.text = @"收集页面中…";
    [bg addSubview:gFCDiagText];
    gFCDiagWindow.hidden = NO;
    [gFCDiagWindow makeKeyWindow];
    dispatch_async(dispatch_get_main_queue(), ^{ FCFillDiagnose(); });
}

#pragma mark - 常驻浮标窗口（v5：可拖动 / 边缘吸附小白条 / tap 菜单）

@interface FCBadgeWindow : UIWindow
@property (nonatomic, assign) BOOL picking;
@property (nonatomic, copy) void (^pickConfirmBlock)(void);
@property (nonatomic, weak) UIView *previewTarget;
@property (nonatomic, assign) BOOL previewHidden;
- (void)expandBadgeFrame;
- (void)collapseToEdge;
- (void)fcConfirmPick;
- (void)fcCancelPick;
- (void)fcPreviewDown;
- (void)fcPreviewUp;
@end

static UIView *gFCBadgeBar = nil;
static UILabel *gFCBadgeLabel = nil;
static CGRect gFCBadgeFrame = {0};
static CGRect gFCBadgeNormalFrame = {0};   // v6：记住展开态的自由位置，供展开恢复
static FCBadgeWindow *gFCBadgeWindow = nil;
static BOOL gFCBadgeCollapsed = NO;      // 是否为吸附小白条
static NSInteger gFCBadgeSide = 0;       // 吸附边：0 左 / 1 右
static CGPoint gFCTouchStart = {0};
static BOOL gFCDidDrag = NO;

static CGRect FCDefaultBadgeFrame(void) {
    CGRect s = [UIScreen mainScreen].bounds;
    CGFloat w = MIN(s.size.width - 40, 250);   // v6：收窄胶囊，留出拖动空间
    return CGRectMake((s.size.width - w) / 2, 108, w, 40);
}

@implementation FCBadgeWindow

- (BOOL)canBecomeKeyWindow { return NO; }

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    // v73：恢复 v63 已验证可用的触摸逻辑——点选整屏接管，非点选只接管浮标/确认层。
    if (self.picking) return YES;
    for (UIView *sub in self.subviews)
        if (!sub.hidden && sub.userInteractionEnabled &&
            CGRectContainsPoint(sub.frame, point)) return YES;
    return CGRectContainsPoint(gFCBadgeFrame, point);
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    // v73：交回给 super，让确认层按钮与浮标都能收到触摸。
    return [super hitTest:point withEvent:event];
}

- (void)fcConfirmPick { FCPickConfirmFinish(YES); }
- (void)fcCancelPick { FCPickConfirmFinish(NO); }
- (void)fcPreviewDown { FCPreviewSetTarget(self.previewTarget, YES); }
- (void)fcPreviewUp   { FCPreviewSetTarget(self.previewTarget, NO); }

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    UITouch *t = [touches anyObject];
    gFCTouchStart = [t locationInView:self];
    gFCDidDrag = NO;
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (self.picking) return;
    UITouch *t = [touches anyObject];
    CGPoint p = [t locationInView:self];
    CGFloat dx = p.x - gFCTouchStart.x, dy = p.y - gFCTouchStart.y;
    if (fabs(dx) + fabs(dy) > 6) gFCDidDrag = YES;
    if (!gFCDidDrag) return;
    CGRect f = gFCBadgeFrame;
    f.origin.x += dx; f.origin.y += dy;
    CGRect s = self.bounds;
    f.origin.x = MAX(0, MIN(f.origin.x, s.size.width - f.size.width));
    f.origin.y = MAX(60, MIN(f.origin.y, s.size.height - f.size.height - 40));
    gFCBadgeFrame = f;
    if (!gFCBadgeCollapsed) gFCBadgeNormalFrame = f;   // v6：记住展开态自由位置
    gFCBadgeBar.frame = f;
    gFCTouchStart = p;
    if (gFCBadgeCollapsed) { gFCBadgeCollapsed = NO; [self expandBadgeFrame]; }
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    UITouch *t = [touches anyObject]; if (!t) return;
    CGPoint p = [t locationInView:self];

    if (self.picking) {                                   // 点选模式：拾取
        // v8：点顶部浮标自身=退出点选；否则拾取触点下的元素（浮标已让位到顶部，不挡内容区）
        if (CGRectContainsPoint(gFCBadgeFrame, p)) {
            FCPickModeExit();
            FCShowBadgeMsg(@"已结束选取");
            return;
        }
        if (gFCPickConfirming) return;
        FCPickAtPoint(p);
        return;
    }
    if (gFCDidDrag) {                                     // 拖动结束：按「浮标边缘到屏幕边的距离」判定吸附
        CGRect s = self.bounds;
        CGRect f = gFCBadgeFrame;
        CGFloat leftGap = CGRectGetMinX(f);               // v6：不再用中心点（浮标宽时中心恒在中屏，永不贴边）
        CGFloat rightGap = s.size.width - CGRectGetMaxX(f);
        CGFloat snap = 44;                                // 距屏幕边 44pt 内即吸附
        if (leftGap <= snap) { gFCBadgeSide = 0; [self collapseToEdge]; }
        else if (rightGap <= snap) { gFCBadgeSide = 1; [self collapseToEdge]; }
        else { gFCBadgeCollapsed = NO; gFCBadgeNormalFrame = f; }
        FCUpdateBadge();
        return;
    }
    // 纯 tap
    if (gFCBadgeCollapsed) {                              // 小白条 → 展开
        gFCBadgeCollapsed = NO;
        [self expandBadgeFrame];
        FCUpdateBadge();
    } else {
        FCShowActionMenu();                               // 完整浮标 → 操作菜单
    }
}

- (void)expandBadgeFrame {
    CGRect s = self.bounds;
    CGFloat w = MIN(s.size.width - 40, 250);   // v6：收窄胶囊
    CGFloat h = 40;
    // v6：优先恢复到用户拖到的自由位置，否则按吸附边展开，再否则默认中上
    CGRect base = CGRectIsEmpty(gFCBadgeNormalFrame) ? FCDefaultBadgeFrame() : gFCBadgeNormalFrame;
    CGFloat x = base.origin.x, y = base.origin.y;
    x = MAX(0, MIN(x, s.size.width - w));
    y = MIN(MAX(y, 60), s.size.height - h - 40);
    gFCBadgeFrame = CGRectMake(x, y, w, h);
    gFCBadgeNormalFrame = gFCBadgeFrame;
    gFCBadgeBar.frame = gFCBadgeFrame;
    gFCBadgeLabel.frame = CGRectInset(gFCBadgeBar.bounds, 6, 2);
}

- (void)collapseToEdge {
    CGRect s = self.bounds;
    CGFloat w = 20, h = 64;                    // v6：加宽小白条，便于点按展开
    CGFloat x = gFCBadgeSide == 1 ? (s.size.width - w) : 0;
    CGFloat y = MIN(MAX(CGRectGetMidY(gFCBadgeFrame) - h / 2, 120), s.size.height - h - 100);
    if (!gFCBadgeCollapsed && !CGRectIsEmpty(gFCBadgeFrame)) gFCBadgeNormalFrame = gFCBadgeFrame;
    gFCBadgeCollapsed = YES;
    gFCBadgeFrame = CGRectMake(x, y, w, h);
    gFCBadgeBar.frame = gFCBadgeFrame;
    gFCBadgeLabel.frame = gFCBadgeBar.bounds;
    gFCBadgeLabel.text = @"⋮";
    gFCBadgeBar.backgroundColor = [[UIColor colorWithRed:0.2 green:0.5 blue:0.9 alpha:0.8] colorWithAlphaComponent:0.9];
}

@end

// v73：点选确认层。直接挂在最高层的 FCBadgeWindow 上，不依赖宿主 VC，
// 因此高层广告窗口/多 Scene 场景下也能稳定显示并接收按钮点击。
static void FCPickConfirmFinish(BOOL confirmed) {
    if (!gFCPickConfirming || !gFCBadgeWindow) return;
    gFCPickConfirming = NO;
    FCPreviewClear();   // v77：任何结束路径都恢复预览目标，防止残留 hidden=YES
    for (UIView *v in [gFCBadgeWindow.subviews copy])
        if (v.tag == 9530) [v removeFromSuperview];
    void (^blk)(void) = gFCBadgeWindow.pickConfirmBlock;
    gFCBadgeWindow.pickConfirmBlock = nil;
    if (confirmed && blk) blk();
}

static void FCPickConfirmDismiss(void) {
    if (!gFCBadgeWindow) return;
    FCPreviewClear();
    gFCPickConfirming = NO;
    for (UIView *v in [gFCBadgeWindow.subviews copy])
        if (v.tag == 9530) [v removeFromSuperview];
    gFCBadgeWindow.pickConfirmBlock = nil;
}

static void FCPreviewSetTarget(UIView *target, BOOL hidden) {
    if (!target) return;
    if (hidden) {
        if (gFCPreviewTarget != target) FCPreviewClear();
        gFCPreviewTarget = target;
        gFCPreviewActive = YES;
        if (!gFCPreviewHidden) {
            @try { target.hidden = YES; } @catch (NSException *e) { }
            gFCPreviewHidden = YES;
        }
    } else {
        if (gFCPreviewHidden && gFCPreviewTarget) {
            @try { gFCPreviewTarget.hidden = NO; } @catch (NSException *e) { }
        }
        gFCPreviewTarget = nil;
        gFCPreviewHidden = NO;
        gFCPreviewActive = NO;
    }
}

static void FCPreviewClear(void) {
    FCPreviewSetTarget(nil, NO);
}

static void FCPickConfirmShow(NSString *title, NSString *detail,
                              UIView *previewTarget, void (^onConfirm)(void)) {
    if (!onConfirm || gFCPickConfirming) return;
    if (!gFCBadgeWindow) FCEnsureBadgeWindow();
    if (!gFCBadgeWindow) return;
    if (previewTarget && previewTarget.window) {
        gFCBadgeWindow.previewTarget = previewTarget;
    } else {
        previewTarget = nil;
        gFCBadgeWindow.previewTarget = nil;
    }
    FCPreviewClear();
    gFCPickConfirming = YES;
    gFCBadgeWindow.pickConfirmBlock = onConfirm;
    for (UIView *v in [gFCBadgeWindow.subviews copy])
        if (v.tag == 9530) [v removeFromSuperview];

    CGRect s = gFCBadgeWindow.bounds;
    UIView *dim = [[UIView alloc] initWithFrame:s];
    dim.tag = 9530;
    dim.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.55];
    dim.userInteractionEnabled = YES;
    [gFCBadgeWindow addSubview:dim];

    CGFloat w = MIN(s.size.width - 32, 340);
    CGFloat h = 264;
    UIView *card = [[UIView alloc] initWithFrame:CGRectMake((s.size.width - w) / 2,
                                                            (s.size.height - h) / 2, w, h)];
    card.backgroundColor = [UIColor colorWithRed:0.98 green:0.98 blue:0.99 alpha:1];
    card.layer.cornerRadius = 14;
    card.clipsToBounds = YES;
    [dim addSubview:card];

    UILabel *t = [[UILabel alloc] initWithFrame:CGRectMake(16, 14, w - 32, 24)];
    t.text = title;
    t.font = [UIFont boldSystemFontOfSize:15];
    t.textColor = [UIColor colorWithRed:0.1 green:0.1 blue:0.12 alpha:1];
    [card addSubview:t];

    UILabel *d = [[UILabel alloc] initWithFrame:CGRectMake(16, 42, w - 32, 110)];
    d.text = detail;
    d.numberOfLines = 0;
    d.font = [UIFont systemFontOfSize:11.5];
    d.textColor = [UIColor colorWithRed:0.3 green:0.32 blue:0.36 alpha:1];
    d.lineBreakMode = NSLineBreakByWordWrapping;
    [card addSubview:d];

    UIButton *preview = [UIButton buttonWithType:UIButtonTypeSystem];
    preview.frame = CGRectMake(16, h - 94, w - 32, 34);
    [preview setTitle:@"预览" forState:UIControlStateNormal];
    preview.titleLabel.font = [UIFont boldSystemFontOfSize:12];
    preview.backgroundColor = [UIColor colorWithRed:1.0 green:0.86 blue:0.54 alpha:1];
    preview.layer.cornerRadius = 8;
    [preview setTitleColor:[UIColor colorWithRed:0.35 green:0.22 blue:0.05 alpha:1]
                  forState:UIControlStateNormal];
    [preview addTarget:gFCBadgeWindow action:@selector(fcPreviewDown)
     forControlEvents:UIControlEventTouchDown];
    [preview addTarget:gFCBadgeWindow action:@selector(fcPreviewUp)
     forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside |
                      UIControlEventTouchCancel];
    preview.enabled = (previewTarget != nil);
    [card addSubview:preview];

    CGFloat bw = (w - 48) / 2;
    UIButton *cancel = [UIButton buttonWithType:UIButtonTypeSystem];
    cancel.frame = CGRectMake(16, h - 50, bw, 36);
    [cancel setTitle:@"取消" forState:UIControlStateNormal];
    cancel.titleLabel.font = [UIFont systemFontOfSize:13];
    cancel.backgroundColor = [UIColor colorWithRed:0.9 green:0.91 blue:0.93 alpha:1];
    cancel.layer.cornerRadius = 8;
    [cancel setTitleColor:[UIColor colorWithRed:0.3 green:0.32 blue:0.36 alpha:1]
                 forState:UIControlStateNormal];
    [cancel addTarget:gFCBadgeWindow action:@selector(fcCancelPick)
     forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:cancel];

    UIButton *ok = [UIButton buttonWithType:UIButtonTypeSystem];
    ok.frame = CGRectMake(32 + bw, h - 50, bw, 36);
    [ok setTitle:@"确认拦截" forState:UIControlStateNormal];
    ok.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    ok.backgroundColor = [UIColor colorWithRed:0.2 green:0.55 blue:0.95 alpha:1];
    ok.layer.cornerRadius = 8;
    [ok setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [ok addTarget:gFCBadgeWindow action:@selector(fcConfirmPick)
 forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:ok];
}

// v8：进入点选——把浮标挪到屏幕顶部让开内容区（浮标原本会盖住上方 banner，导致那一条选不中）
static CGRect gFCBadgeFrameBeforePick = {0};
static CGFloat gFCBadgeLevelBeforePick = 0;
static void FCPickModeEnter(void) {
    if (!gFCBadgeWindow) return;
    if (!gFCBadgeWindow.picking) {
        gFCBadgeLevelBeforePick = gFCBadgeWindow.windowLevel;
        // v73：点选窗口必须盖过所有广告窗口，才能拦截触摸并进入拾取而不是点击 App。
        gFCBadgeWindow.windowLevel = UIWindowLevelAlert + 10000000;
    }
    // v42：进点选先把所有拦截还原、并冻结扫描——页面回到原始样子才点得到广告。
    // 旧行为下目标广告早被自己压成0，那一片是空白，点下去只能命中外层容器 → 「无法选择广告元素」。
    gFCPickFreeze = YES;
    FCRestoreAllBlockedForPicking(NO);
    gFCBadgeFrameBeforePick = gFCBadgeFrame;
    gFCBadgeCollapsed = NO;
    CGRect s = gFCBadgeWindow.bounds;
    CGFloat w = MIN(s.size.width - 40, 200), h = 30;
    gFCBadgeFrame = CGRectMake((s.size.width - w) / 2, 52, w, h);   // 顶部安全区，避开运营 banner
    gFCBadgeBar.frame = gFCBadgeFrame;
    gFCBadgeLabel.frame = CGRectInset(gFCBadgeBar.bounds, 6, 2);
    gFCBadgeWindow.picking = YES;
    gFCBadgeLabel.text = @"点广告元素 · 点此结束选取";
    gFCBadgeBar.backgroundColor = [[UIColor colorWithRed:0.85 green:0.1 blue:0.1 alpha:0.9] colorWithAlphaComponent:0.9];
}

static void FCPickModeExit(void) {
    if (!gFCBadgeWindow) return;
    FCPickConfirmDismiss();
    if (gFCBadgeWindow.picking && gFCBadgeLevelBeforePick > 0) {
        gFCBadgeWindow.windowLevel = gFCBadgeLevelBeforePick;
    }
    gFCBadgeWindow.picking = NO;
    // v74：先按最新规则立即压制一轮，再解冻；避免把刚点选隐藏的卡片先显形再闪一下。
    FCApplyNativeRules();
    gFCPickFreeze = NO;
    // v74：仅在「规则未命中」时才恢复点选当场隐藏的卡片，防止已确认广告复现。
    if (gFCPickHidden) {
        NSArray<NSString *> *rules = FCEffectiveRules();
        for (UIView *v in [gFCPickHidden allObjects]) {
            BOOL stillHit = NO;
            for (NSString *rule in rules) {
                if (![rule hasPrefix:@"@@"] && [rule hasPrefix:@"pos:"] &&
                    FCRuleMatchesFingerprint(rule, NSStringFromClass([v class]),
                        [v convertRect:v.bounds toView:nil],
                        [UIScreen mainScreen].bounds.size.width,
                        [UIScreen mainScreen].bounds.size.height)) {
                    stillHit = YES;
                    break;
                }
            }
            if (!stillHit) { @try { v.hidden = NO; } @catch (NSException *e) { } }
        }
        [gFCPickHidden removeAllObjects];
    }
    // 清掉可能残留的标记
    for (UIView *v in [gFCBadgeWindow.subviews copy]) if (v.tag == 9529) [v removeFromSuperview];
    // 恢复进入点选前的浮标位置
    if (!CGRectIsEmpty(gFCBadgeFrameBeforePick)) {
        gFCBadgeFrame = gFCBadgeFrameBeforePick;
        gFCBadgeNormalFrame = gFCBadgeFrameBeforePick;
        gFCBadgeBar.frame = gFCBadgeFrame;
        gFCBadgeLabel.frame = CGRectInset(gFCBadgeBar.bounds, 6, 2);
    }
    FCUpdateBadge();
}

// v8：点选标记浮层——红框 + 识别文字，2.5s 自动消失（放在 gFCBadgeWindow 定义之后）
static void FCShowPickMark(CGRect screenRect, NSString *text) {
    if (!gFCBadgeWindow) return;
    for (UIView *old in [gFCBadgeWindow.subviews copy])
        if (old.tag == 9529) [old removeFromSuperview];

    CGRect s = gFCBadgeWindow.bounds;
    CGRect r = CGRectIntersection(screenRect, s);
    if (CGRectIsNull(r) || r.size.width < 1 || r.size.height < 1) return;

    UIView *mark = [[UIView alloc] initWithFrame:r];
    mark.tag = 9529;
    mark.userInteractionEnabled = NO;
    mark.backgroundColor = [[UIColor redColor] colorWithAlphaComponent:0.12];
    mark.layer.borderColor = [[UIColor colorWithRed:1 green:0.15 blue:0.15 alpha:1] CGColor];
    mark.layer.borderWidth = 2.0;
    mark.layer.cornerRadius = 4;
    [gFCBadgeWindow addSubview:mark];

    (void)text;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [mark removeFromSuperview];
    });
}

static void FCEnsureBadgeWindow(void) {
    if (gFCBadgeWindow) return;
    CGRect s = [UIScreen mainScreen].bounds;
    gFCBadgeWindow = [[FCBadgeWindow alloc] initWithFrame:s];
    gFCBadgeWindow.windowLevel = UIWindowLevelAlert - 1;
    gFCBadgeWindow.backgroundColor = [UIColor clearColor];
    if (@available(iOS 13.0, *)) {
        UIWindowScene *fallback = nil;
        for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
            if (![sc isKindOfClass:[UIWindowScene class]]) continue;
            if (sc.activationState == UISceneActivationStateForegroundActive) {
                fallback = (UIWindowScene *)sc; break;
            }
            if (!fallback) fallback = (UIWindowScene *)sc;
        }
        gFCBadgeWindow.windowScene = fallback;   // v77：优先绑定前台 Scene，兼顾多 Scene/分屏
    }
    gFCBadgeFrame = FCDefaultBadgeFrame();
    gFCBadgeNormalFrame = gFCBadgeFrame;
    gFCBadgeBar = [[UIView alloc] initWithFrame:gFCBadgeFrame];
    gFCBadgeBar.tag = 9527;
    gFCBadgeBar.userInteractionEnabled = NO;
    gFCBadgeBar.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.55];
    gFCBadgeBar.layer.cornerRadius = 8; gFCBadgeBar.clipsToBounds = YES;
    gFCBadgeLabel = [[UILabel alloc] initWithFrame:CGRectInset(gFCBadgeBar.bounds, 6, 2)];
    gFCBadgeLabel.font = [UIFont systemFontOfSize:11];
    gFCBadgeLabel.textColor = [UIColor whiteColor];
    gFCBadgeLabel.textAlignment = NSTextAlignmentCenter;
    gFCBadgeLabel.adjustsFontSizeToFitWidth = YES;
    gFCBadgeLabel.numberOfLines = 2;
    [gFCBadgeBar addSubview:gFCBadgeLabel];
    [gFCBadgeWindow addSubview:gFCBadgeBar];
    gFCBadgeWindow.hidden = NO;
}

static void FCUpdateBadge(void) {
    if (!gFCBadgeLabel || !gFCBadgeWindow) return;
    if (gFCBadgeWindow.picking) return;
    if (gFCBadgeCollapsed) return;                        // 小白条不刷文字
    NSString *top = NSStringFromClass([FCTopViewController() class]) ?: @"-";
    // v47：浮标只放「当前状态」，不放累计动作数。
    // 老大 v46 反馈「原/压 的数字一直在涨」——那三个数里「原」是 gFCNativeHits（每轮扫描都 +1），
    // 「压」把已离树的旧记录也算进去（强引用导致只增不减）。现在：
    //   压 = 当前真正压着、且节点还在窗口里的对象数；
    //   挡 = 当前还在的被挡节点数（弱表，天然只数活的）。
    // v48：浮标只留两个「不会自己涨」的数——规则数（用户加的）和留白（当前代价）。
    // 「压」怎么数都会涨：滚动一次就会压到新节点，是真实变化而不是 bug，
    // 但摆在浮标上只会让人怀疑出错，所以整体挪进诊断（诊断里写明「当前/累计」两种口径）。
    CGFloat whiteH = FCWhiteSpaceEstimate();
    NSString *big = FCBigBlockPassOn() ? @" 大块免压" : @"";
    // v49：带上系统 hook 状态——老大要验证「打开它留白是不是真的归零」，浮标上得能看见。
    // Pure 档没有 hook 能力，不显示（免得看着像生效了）。
#ifdef FC_DEEP_HOOKS
    NSString *sys = FCSystemHookOn() ? @" 系统hook" : @"";
#else
    NSString *sys = @"";
#endif
    gFCBadgeLabel.text = [NSString stringWithFormat:
        @"FCv77%@ 规则%lu 白%.0fpt%@%@ | 点我操作 | %@",
        gFCPaused ? @"(暂停)" : @"",
        (unsigned long)FCUserRules().count, whiteH, big, sys, top];
    gFCBadgeBar.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.55];
}

static void FCShowBadgeMsg(NSString *msg) {
    if (!gFCBadgeLabel) return;
    if (gFCBadgeCollapsed) {
        gFCBadgeCollapsed = NO;
        [gFCBadgeWindow expandBadgeFrame];
    }
    gFCBadgeLabel.text = [@"FCv77 " stringByAppendingString:msg];
    gFCBadgeBar.backgroundColor = [[UIColor colorWithRed:0.1 green:0.5 blue:0.2 alpha:0.85] colorWithAlphaComponent:0.85];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.6 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ FCUpdateBadge(); });
}

// 操作菜单：用系统 UIAlertController（present 到顶层 VC），避免自绘触摸冲突
static void FCShowActionMenu(void) {
    UIViewController *top = FCTopViewController();
    if (!top) top = FCHostTopVC();   // v23：黑屏/异常时 keyWindow 取不到，遍历宿主 window 兜底
    if (!top) { FCShowBadgeMsg(@"无顶层页面"); return; }
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"FCAdBlock v77"
                              message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [ac addAction:[UIAlertAction actionWithTitle:@"点选广告元素" style:UIAlertActionStyleDefault
                 handler:^(UIAlertAction *a){ FCPickModeEnter(); }]];
    // v42：一键暂停——把所有拦截还原、停掉扫描，下拉刷新后页面完全原样，随便点选。
    // 「点选广告元素」自带的临时还原够用大部分场景；这个开关是兜底（DX 已渲染的卡片
    // 不会因还原 frame 自动重新 setData，刷新一次才真的回来）。
    [ac addAction:[UIAlertAction actionWithTitle:(gFCPaused ? @"恢复拦截" : @"暂停拦截")
                 style:(gFCPaused ? UIAlertActionStyleDefault : UIAlertActionStyleDestructive)
                 handler:^(UIAlertAction *a){
                     gFCPaused = !gFCPaused;
                     if (gFCPaused) {
                         FCRestoreAllBlockedForPicking(YES);
                         FCShowBadgeMsg(@"已暂停拦截");
                     } else {
                         gFCBadgeCollapsed = NO;
                         FCShowBadgeMsg(@"已恢复拦截");
                     }
                     FCUpdateBadge();
                 }]];
    [ac addAction:[UIAlertAction actionWithTitle:(FCBigBlockPassOn() ? @"关闭大块免压" : @"开启大块免压")
                 style:UIAlertActionStyleDefault
                 handler:^(UIAlertAction *a){
                     BOOL on = !FCBigBlockPassOn();
                     [[NSUserDefaults standardUserDefaults] setBool:on forKey:FCBigBlockKey];
                     [[NSUserDefaults standardUserDefaults] synchronize];
                     FCShowBadgeMsg(on ? @"大块免压已开" : @"大块免压已关");
                     FCUpdateBadge();
                 }]];
#ifdef FC_DEEP_HOOKS
    [ac addAction:[UIAlertAction actionWithTitle:(FCSystemHookOn() ? @"关闭系统hook" : @"开启系统hook")
                 style:UIAlertActionStyleDefault
                 handler:^(UIAlertAction *a){
                     BOOL on = !FCSystemHookOn();
                     [[NSUserDefaults standardUserDefaults] setBool:on forKey:FCSystemHookKey];
                     [[NSUserDefaults standardUserDefaults] synchronize];
                     FCShowBadgeMsg(on ? @"系统hook已开" : @"系统hook已关");
                     FCUpdateBadge();
                 }]];
#else
    [ac addAction:[UIAlertAction actionWithTitle:@"系统hook"
                 style:UIAlertActionStyleDefault
                 handler:^(UIAlertAction *a){
                     // 这里读一次开关：既给用户准确信息，也保证 FCSystemHookKey 字面量不被裁掉
                     FCShowBadgeMsg(FCSystemHookOn() ? @"系统hook已开" : @"系统hook已关");
                 }]];
#endif
    [ac addAction:[UIAlertAction actionWithTitle:@"管理规则" style:UIAlertActionStyleDefault
                 handler:^(UIAlertAction *a){ FCShowRulePanel(); }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"诊断当前页面" style:UIAlertActionStyleDefault
                 handler:^(UIAlertAction *a){ FCShowDiagnose(); }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"🌐 网络抓包"
                 style:UIAlertActionStyleDefault
                 handler:^(UIAlertAction *a){ FCNetShowPanel(); }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"📡 局域网抓包导出"
                 style:UIAlertActionStyleDefault
                 handler:^(UIAlertAction *a){
                     FCNetShowSharePanel();
                 }]];
    [ac addAction:[UIAlertAction actionWithTitle:gFCNetLogOn ? @"关闭轻量取证" : @"开启轻量取证"
                 style:UIAlertActionStyleDefault
                 handler:^(UIAlertAction *a){
                     FCNetProbeToggle();
                     FCShowBadgeMsg(gFCNetLogOn ? @"轻量取证已开" : @"轻量取证已关");
                 }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"浮标复位" style:UIAlertActionStyleDefault
                 handler:^(UIAlertAction *a){ gFCBadgeCollapsed = NO; gFCBadgeSide = 0;
                     gFCBadgeNormalFrame = FCDefaultBadgeFrame();
                     [gFCBadgeWindow expandBadgeFrame]; FCUpdateBadge(); }]];
    [ac addAction:[UIAlertAction actionWithTitle:FCBuiltinEnabled() ? @"关闭内置运营位规则" : @"开启内置运营位规则"
                 style:UIAlertActionStyleDefault
                 handler:^(UIAlertAction *a){
                     BOOL wasOn = FCBuiltinEnabled();
                      [[NSUserDefaults standardUserDefaults] setBool:!wasOn forKey:FCBuiltinOffKey];
                     [[NSUserDefaults standardUserDefaults] synchronize];
                     // v75：关闭内置时同步清残留，立即还原被自动规则压住的内容。
                     if (wasOn) FCRestoreAllBlockedForPicking(YES);
                     FCShowBadgeMsg(wasOn ? @"内置规则已关闭" : @"内置规则已开启");
                 }]];
    [ac addAction:[UIAlertAction actionWithTitle:FCNetInjectionEnabled() ? @"关闭网页注入" : @"开启网页注入"
                 style:UIAlertActionStyleDefault
                 handler:^(UIAlertAction *a){
                     BOOL on = !FCNetInjectionEnabled();
                     FCNetSetInjectionEnabled(on);
                     if (on) FCInjectWebViews(YES);
                     FCShowBadgeMsg(on ? @"网页注入已开启" : @"网页注入已关闭");
                 }]];
    [ac addAction:[UIAlertAction actionWithTitle:FCNetEnabled() ? @"关闭网络接管" : @"开启网络接管"
                 style:UIAlertActionStyleDefault
                 handler:^(UIAlertAction *a){
                     BOOL on = !FCNetEnabled();
                     FCNetSetEnabled(on);
                     FCShowBadgeMsg(on ? @"网络接管已开启" : @"网络接管已关闭");
                 }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"清空全部规则" style:UIAlertActionStyleDestructive
                 handler:^(UIAlertAction *a){
                     FCSetUserRules(@[]);
                      FCPruneRuleMeta(@[]);
                     FCInjectWebViews(YES);
                     FCRestoreAllBlockedForPicking(YES);
                     FCShowBadgeMsg(@"已清空规则");
                 }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"一键恢复页面" style:UIAlertActionStyleDestructive
                 handler:^(UIAlertAction *a){ FCResetAllBlocking(); }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    if (ac.popoverPresentationController) ac.popoverPresentationController.sourceView = gFCBadgeBar;
    [top presentViewController:ac animated:YES completion:nil];
}

#pragma mark - B 档：源头拦截宿主自有广告类

#ifdef FC_DEEP_HOOKS
// v57：源头拦截只允许「无参 + void/对象返回」的方法；按 Method 指针保存原 IMP，
// 暂停/点选冻结时原样转发，避免 BOOL/整型/结构体返回方法被错换成返回 nil 导致崩溃。
static NSMutableDictionary *gFCDeepOrigIMPs = nil;

static IMP FCDeepOrigIMPFor(id self, SEL sel) {
    if (!gFCDeepOrigIMPs) return NULL;
    Method m = class_getInstanceMethod(object_getClass(self), sel);
    if (!m) return NULL;
    NSValue *v = gFCDeepOrigIMPs[[NSValue valueWithPointer:(void *)m]];
    return v ? (IMP)v.pointerValue : NULL;
}

static id FCDeepObjectStub(id self, SEL _cmd) {
    if (FCAutoBlockSuspended()) {
        IMP orig = FCDeepOrigIMPFor(self, _cmd);
        if (orig) return ((id (*)(id, SEL))orig)(self, _cmd);
        return nil;
    }
    return nil;
}

static void FCDeepVoidStub(id self, SEL _cmd) {
    if (FCAutoBlockSuspended()) {
        IMP orig = FCDeepOrigIMPFor(self, _cmd);
        if (orig) ((void (*)(id, SEL))orig)(self, _cmd);
    }
}

static void FCSwizzleOwnMethods(NSString *clsName, NSArray<NSString *> *sels) {
    Class c = FCResolveClass(clsName); if (!c) return;
    if (!gFCDeepOrigIMPs) gFCDeepOrigIMPs = [NSMutableDictionary dictionary];
    for (NSString *selName in sels) {
        SEL s = NSSelectorFromString(selName);
        unsigned int n = 0; Method *list = class_copyMethodList(c, &n);
        for (unsigned int i = 0; i < n; i++) {
            Method m = list[i];
            if (method_getName(m) != s) continue;
            NSValue *mkey = [NSValue valueWithPointer:(void *)m];
            if (gFCDeepOrigIMPs[mkey]) break;   // 已接管
            const char *enc = method_getTypeEncoding(m);
            NSMethodSignature *sig = nil;
            if (enc) {
                @try { sig = [NSMethodSignature signatureWithObjCTypes:enc]; }
                @catch (NSException *e) { sig = nil; }
            }
            if (!sig || sig.numberOfArguments != 2) {
                FCLog(@"源头拦截跳过 -[%@ %@]：参数签名不匹配", clsName, selName);
                break;
            }
            const char *retEnc = [sig methodReturnType];
            char ret = retEnc[0];
            // v77：只放行 void 与普通对象(@)，排除 @? (Block) / # (Class) 等不安全编码
            if (ret != 'v' && !(ret == '@' && retEnc[1] == '\0')) {
                FCLog(@"源头拦截跳过 -[%@ %@]：返回类型 %s 不安全", clsName, selName, retEnc);
                break;
            }
            IMP orig = method_getImplementation(m);
            gFCDeepOrigIMPs[mkey] = [NSValue valueWithPointer:orig];
            method_setImplementation(m, ret == '@' ? (IMP)FCDeepObjectStub : (IMP)FCDeepVoidStub);
            FCLog(@"源头拦截 -[%@ %@]", clsName, selName);
            break;
        }
        free(list);
    }
}

// v58：淘宝专用广告位 hook（参考第三方淘宝去广告插件的 5 个方法）。
// 这 4 个方法带参数或返回整型，不能走上面的零参通道，单独验签后接管；
// 暂停 / 点选冻结时一律放行原实现，保证能看清原始页面。
static IMP gFCOrigTBLiveSetFrame = nil;
static IMP gFCOrigTBCanvasInsertLayer = nil;
static IMP gFCOrigTBRecmdLoad = nil;
static IMP gFCOrigTBSettingSections = nil;

static Method FCOwnMethod(Class c, NSString *name);   // 定义在下方

static void FCHookTBLiveSetFrame(id self, SEL _cmd, CGRect frame) {
    if (FCAutoBlockSuspended()) {
        if (gFCOrigTBLiveSetFrame)
            ((void (*)(id, SEL, CGRect))gFCOrigTBLiveSetFrame)(self, _cmd, frame);
        return;
    }
    // 不调原实现：frame 永远保持 CGRectZero，直播浮层不可见也不接收点击
}

static void FCHookTBCanvasInsertLayer(id self, SEL _cmd, id layer, NSUInteger idx) {
    if (FCAutoBlockSuspended()) {
        if (gFCOrigTBCanvasInsertLayer)
            ((void (*)(id, SEL, id, NSUInteger))gFCOrigTBCanvasInsertLayer)(self, _cmd, layer, idx);
        return;
    }
    // 不插入广告画布图层
}

static void FCHookTBRecmdLoad(id self, SEL _cmd, id repo) {
    if (FCAutoBlockSuspended()) {
        if (gFCOrigTBRecmdLoad)
            ((void (*)(id, SEL, id))gFCOrigTBRecmdLoad)(self, _cmd, repo);
        return;
    }
    // 不加载推荐流内容
}

static NSInteger FCHookTBSettingSections(id self, SEL _cmd, id tv) {
    NSInteger n = 0;
    if (gFCOrigTBSettingSections)
        n = ((NSInteger (*)(id, SEL, id))gFCOrigTBSettingSections)(self, _cmd, tv);
    if (FCAutoBlockSuspended()) return n;
    // 只做上限裁剪，绝不把 1 组硬撑成 2 组（越界会崩）；原实现本来 <=2 时原样返回
    return n > 2 ? 2 : n;
}

// 验签：按 (参数个数, 返回类型, 各参数类型) 精确匹配，不匹配宁可不 hook
static BOOL FCSigMatches(Method m, NSUInteger argc, char ret, const char *argTypes) {
    if (!m) return NO;
    const char *enc = method_getTypeEncoding(m);
    if (!enc) return NO;
    NSMethodSignature *sig = nil;
    @try { sig = [NSMethodSignature signatureWithObjCTypes:enc]; }
    @catch (NSException *e) { sig = nil; }
    if (!sig || sig.numberOfArguments != argc) return NO;
    if ([sig methodReturnType][0] != ret) return NO;
    for (NSUInteger i = 2; i < argc; i++) {
        const char *t = [sig getArgumentTypeAtIndex:i];
        if (!t || t[0] != argTypes[i - 2]) return NO;
    }
    return YES;
}

static void FCInstallTaobaoAdHooks(void) {
    Class live = NSClassFromString(@"TBMyTaoLiveView");
    if (live) {
        Method own = FCOwnMethod(live, @"setFrame:");
        Method base = own ?: class_getInstanceMethod(live, @selector(setFrame:));
        if (FCSigMatches(base, 3, 'v', "{")) {
            gFCOrigTBLiveSetFrame = method_getImplementation(base);
            if (own) method_setImplementation(own, (IMP)FCHookTBLiveSetFrame);
            else class_addMethod(live, @selector(setFrame:), (IMP)FCHookTBLiveSetFrame,
                                 method_getTypeEncoding(base));
            FCLog(@"v58 淘宝 hook -[TBMyTaoLiveView setFrame:]");
        }
    }
    Class canvas = NSClassFromString(@"TBLMCanvas");
    if (canvas) {
        Method m = FCOwnMethod(canvas, @"insertLayer:atIndex:");
        if (FCSigMatches(m, 4, 'v', "@Q")) {
            gFCOrigTBCanvasInsertLayer = method_getImplementation(m);
            method_setImplementation(m, (IMP)FCHookTBCanvasInsertLayer);
            FCLog(@"v58 淘宝 hook -[TBLMCanvas insertLayer:atIndex:]");
        }
    }
    Class recmd = NSClassFromString(@"TBRecmdFlowContentView");
    if (recmd) {
        Method m = FCOwnMethod(recmd, @"loadViewWithDataRepo:");
        if (FCSigMatches(m, 3, 'v', "@")) {
            gFCOrigTBRecmdLoad = method_getImplementation(m);
            method_setImplementation(m, (IMP)FCHookTBRecmdLoad);
            FCLog(@"v58 淘宝 hook -[TBRecmdFlowContentView loadViewWithDataRepo:]");
        }
    }
    Class setting = NSClassFromString(@"TBMySetting4Ver2ViewController");
    if (setting) {
        Method m = FCOwnMethod(setting, @"numberOfSectionsInTableView:");
        if (FCSigMatches(m, 3, 'q', "@") || FCSigMatches(m, 3, 'Q', "@")) {
            gFCOrigTBSettingSections = method_getImplementation(m);
            method_setImplementation(m, (IMP)FCHookTBSettingSections);
            FCLog(@"v58 淘宝 hook -[TBMySetting4Ver2ViewController numberOfSectionsInTableView:]");
        }
    }
}

// v28：源头参数取证 hook（仅 Deep 档）——只旁听参数、不改任何行为。
// 真机证据：DXRootView setData:/setTemplateItem: 是数据入口；Swift DXCardModel 业务方法
// 不暴露 ObjC，源头过滤只能盯这几个 ObjC 方法。先记后调原 IMP，不改返回值/调用顺序。
static NSMutableSet<NSString *> *gFCProbeSeen = nil;

// 只认用户点选的「文字规则」(≥3字)做命中，cls:/pos:/sel:/img: 指纹与短词不参与，防误报
static NSString *FCProbeFlagOf(NSString *s) {
    if (s.length < 3 || s.length > 200) return nil;
    for (NSString *r in FCUserRules()) {
        if ([r hasPrefix:@"cls:"] || [r hasPrefix:@"pos:"] ||
            [r hasPrefix:@"sel:"] || [r hasPrefix:@"img:"] || r.length < 3) continue;
        if ([s rangeOfString:r].location != NSNotFound) return r;
    }
    return nil;
}

// 递归摘要：深度≤2、每层≤4键/2元素、单条单行≤240字；遇命中文案打标记
static NSString *FCProbeDesc(id obj, int depth, NSString *path) {
    if (!obj) return @"(nil)";
    if (depth > 2) return @"…";
    if ([obj isKindOfClass:[NSString class]]) {
        NSString *s = (NSString *)obj;
        NSString *flag = FCProbeFlagOf(s);
        return flag ? [NSString stringWithFormat:@"\"%@\"<<<【命中广告:%@】", s, flag]
                    : (s.length <= 120 ? [NSString stringWithFormat:@"\"%@\"", s]
                                       : [NSString stringWithFormat:@"<文本%lu字>", (unsigned long)s.length]);
    }
    if ([obj isKindOfClass:[NSNumber class]]) return [obj description];
    if ([obj isKindOfClass:[NSArray class]]) {
        NSArray *a = (NSArray *)obj;
        NSMutableString *m = [NSMutableString stringWithFormat:@"数组(%lu)", (unsigned long)a.count];
        for (NSUInteger i = 0; i < MIN(a.count, 2); i++)
            [m appendFormat:@" %@[%lu]=%@", path, (unsigned long)i,
             FCProbeDesc(a[i], depth+1, [path stringByAppendingFormat:@"[%lu]", (unsigned long)i])];
        return m;
    }
    if ([obj isKindOfClass:[NSDictionary class]]) {
        NSDictionary *d = (NSDictionary *)obj;
        NSMutableString *m = [NSMutableString stringWithFormat:@"字典(%lu键)", (unsigned long)d.count];
        NSUInteger k = 0;
        for (id key in d) {
            if (k++ >= 4) break;
            NSString *ks = [[key description] stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
            [m appendFormat:@" %@.%@=%@", path, ks,
             FCProbeDesc(d[key], depth+1, [path stringByAppendingFormat:@".%@", ks])];
        }
        return m;
    }
    NSString *ds = [[obj description] stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
    if (ds.length > 80) ds = [ds substringToIndex:80];
    return [NSString stringWithFormat:@"<%p %@:%@>", obj, NSStringFromClass([obj class]), ds];
}

// v31：深层文案路径取证——递归到第8层，把命中用户广告规则的字符串连同完整 key 路径
// 打出来。目的：判断「领券中心/待使用/消费券」文案在不在 setData 数据里；在→可做 item 级
// 精准删除（只删那张券不碰我的订单），不在→文案写死在远程模板 zip 里，只能视图层处理。
static void FCProbeDeepWalk(id obj, int depth, NSString *path, NSMutableArray *out, NSUInteger *count) {
    if (!obj || *count >= 24 || depth > 8) return;
    if ([obj isKindOfClass:[NSString class]]) {
        NSString *s = (NSString *)obj;
        if (s.length < 2 || s.length > 120) return;
        NSString *flag = FCProbeFlagOf(s);
        if (!flag) return;
        [out addObject:[NSString stringWithFormat:@"%@ = \"%@\"  <<命中:%@",
                        path, s.length > 40 ? [s substringToIndex:40] : s, flag]];
        (*count)++;
    } else if ([obj isKindOfClass:[NSArray class]]) {
        NSArray *a = (NSArray *)obj;
        for (NSUInteger i = 0; i < a.count && *count < 24; i++)
            FCProbeDeepWalk(a[i], depth+1, [path stringByAppendingFormat:@"[%lu]", (unsigned long)i], out, count);
    } else if ([obj isKindOfClass:[NSDictionary class]]) {
        NSDictionary *d = (NSDictionary *)obj;
        for (id key in d) {
            if (*count >= 24) break;
            NSString *ks = [[key description] stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
            FCProbeDeepWalk(d[key], depth+1, [path stringByAppendingFormat:@".%@", ks], out, count);
        }
    }
}

static void FCProbeRecord(NSString *tag, id value) {
    NSString *info = [FCProbeDesc(value, 0, @"data") stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
    if (info.length > 240) info = [info substringToIndex:240];
    if (!gFCProbeSeen) gFCProbeSeen = [NSMutableSet set];
    if (gFCProbeSeen.count > 500) return;                 // 去重表上限，防长会话内存膨胀
    NSString *key = [tag stringByAppendingString:info];
    if ([gFCProbeSeen containsObject:key]) return;
    [gFCProbeSeen addObject:key];
    NSString *line = [NSString stringWithFormat:@"[%@] %@", tag, info];
    BOOL hit = [info rangeOfString:@"【命中广告:"].location != NSNotFound;
    NSMutableArray *bucket = hit ? gFCProbeHits : gFCProbeLog;
    NSUInteger cap = hit ? 10 : 12;
    if (!bucket) {
        if (hit) gFCProbeHits = [NSMutableArray array]; else gFCProbeLog = [NSMutableArray array];
        bucket = hit ? gFCProbeHits : gFCProbeLog;
    }
    if (bucket.count < cap) [bucket addObject:line]; else gFCProbeDropped++;
}

// 只 hook 类「自身实现」的方法，避免 class_getInstanceMethod 命中父类后误改父类实现
static Method FCOwnMethod(Class c, NSString *name) {
    SEL s = NSSelectorFromString(name);
    unsigned int n = 0; Method *list = class_copyMethodList(c, &n);
    Method found = nil;
    for (unsigned int i = 0; i < n; i++)
        if (method_getName(list[i]) == s) { found = list[i]; break; }
    if (list) free(list);
    return found;
}

static IMP gFCOrigSetData = nil;
static IMP gFCOrigSetTemplate = nil;
static IMP gFCOrigSetViewModel = nil;
static IMP gFCOrigSetHeightSpec = nil;   // v40：DX 高度规格 setter 原实现
static BOOL gFCDeepScanned = NO;   // v31：secondfloor 深扫只做一次，避免刷屏

// v37：kFCBlockedRoot 已前移到全局压0记录区，扫描阶段据此判定源头拦截过的 root。

#pragma mark - v40：高度规格 hook（Deep 档）

static void FCHookSetHeightSpec(id self, SEL _cmd, id spec) {
    // v57：暂停/点选冻结期间放行原实现，避免把页面压成空白而无法点选。
    if (FCAutoBlockSuspended()) {
        if (gFCOrigSetHeightSpec) ((void (*)(id, SEL, id))gFCOrigSetHeightSpec)(self, _cmd, spec);
        return;
    }
    // v41：重入保护——我们给原 IMP 传 @0 后，若原实现内部又回调本 setter，
    // 没有这道闸就会无限递归（表现为栈爆/随机崩）。重入时一律原样透传。
    static BOOL inHeightHook = NO;
    if (inHeightHook) {
        if (gFCOrigSetHeightSpec) ((void (*)(id, SEL, id))gFCOrigSetHeightSpec)(self, _cmd, spec);
        return;
    }
    // 已判定拦截的实例：无论谁在什么时候设高度，一律压成 0 —— 从布局源头掐掉那个空槽。
    BOOL blocked = NO;
    @try {
        blocked = (objc_getAssociatedObject(self, &kFCBlockedRoot) != nil);
        if (!blocked) blocked = (objc_getAssociatedObject(self, &kFCZeroRec) != nil);
    } @catch (NSException *e) { }
    if (blocked && [spec isKindOfClass:[NSNumber class]] && [spec doubleValue] > 0.5) {
        inHeightHook = YES;
        @try {
            if (gFCOrigSetHeightSpec) ((void (*)(id, SEL, id))gFCOrigSetHeightSpec)(self, _cmd, @0);
        } @finally {
            inHeightHook = NO;
        }
        gFCHeightZeroOK++;
        // v41：只入队。v40 在这里同步 invalidateLayout，撞上 cell 配置期 → 野指针闪退。
        FCEnqueueRelayout((UIView *)self);
        return;
    }
    // v41：不再对 spec 做 FCProbeRecord/[description] 内省——DX 半初始化对象上
    // 读属性可能拿到垃圾指针并被 ARC retain（本次闪退的另一条同类路径）。
    if (gFCOrigSetHeightSpec) ((void (*)(id, SEL, id))gFCOrigSetHeightSpec)(self, _cmd, spec);
}

static void FCHookSetData(id self, SEL _cmd, id data) {
    // v42：暂停拦截期间一律放行——老大要看到原始页面才能点选广告。
    if (FCAutoBlockSuspended()) {
        if (gFCOrigSetData) ((void (*)(id, SEL, id))gFCOrigSetData)(self, _cmd, data);
        return;
    }
    // v75：搜索栏源头不拦截；清空规则/关内置后才不会出现「规则空但搜索栏仍消失」。
    if (FCViewInSearchBar((UIView *)self)) {
        if (gFCOrigSetData) ((void (*)(id, SEL, id))gFCOrigSetData)(self, _cmd, data);
        return;
    }
    // v33：联动拦截——若本实例的 setTemplateItem 已命中 tpl:/内置模板并 return（模板没设），
    // 这里也必须 return，否则数据灌进一个没有模板的半初始化 DXRootView，反而可能异常渲染。
    if (objc_getAssociatedObject(self, &kFCBlockedRoot)) return;
    // v29：源头拦截——模板名命中 tpl: 规则就不把数据喂给 DX 引擎，卡片无从渲染/重绘。
    // 只精确匹配用户点选的模板；命中即 return，未命中照常调原 IMP（行为不变）。
    NSString *tpl = FCTplNameFromData(data);
    // v30：建立「实例→模板名」映射，供点选直接查表（不依赖 KVC 读属性）
    if (tpl.length) FCTplBridgePut((UIView *)self, tpl);
    if (tpl.length && FCTplIsBlocked(tpl)) {
        if (!gFCBlockedRoots) gFCBlockedRoots = [NSHashTable weakObjectsHashTable];
        [gFCBlockedRoots addObject:(UIView *)self];   // v42：登记，暂停拦截时逐个清标记
        objc_setAssociatedObject(self, &kFCBlockedRoot, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        FCProbeRecord(@"源头拦截", tpl);
        FCLog(@"源头拦截模板(setData): %@", tpl);
        return;
    }
    // v31：secondfloor 深扫一次——把广告文案的完整 key 路径打出来，判定能否 item 级精准删
    if (!gFCDeepScanned && tpl && [tpl rangeOfString:@"secondfloor"].location != NSNotFound) {
        gFCDeepScanned = YES;
        NSMutableArray *deep = [NSMutableArray array];
        NSUInteger cnt = 0;
        @try { FCProbeDeepWalk(data, 0, tpl, deep, &cnt); } @catch (NSException *e) { }
        gFCProbeDeep = deep.count ? deep : [NSMutableArray arrayWithObject:@"(数据里未找到广告文案——文案写在远程模板zip,需视图层处理)"];
    }
    @try { FCProbeRecord(@"DXRootView.setData", data); } @catch (NSException *e) { }
    if (gFCOrigSetData) ((void (*)(id, SEL, id))gFCOrigSetData)(self, _cmd, data);
}
static void FCHookSetTemplate(id self, SEL _cmd, id tpl) {
    // v30：setTemplateItem 的对象名最完整（含版本），优先刷进 bridge
    NSString *n = FCTplNameFromItem(tpl);
    if (n.length) FCTplBridgePut((UIView *)self, n);
    // v75：搜索栏模板/数据一律放行，避免源头掐断渲染。
    if (FCViewInSearchBar((UIView *)self)) {
        if (gFCOrigSetTemplate) ((void (*)(id, SEL, id))gFCOrigSetTemplate)(self, _cmd, tpl);
        return;
    }
    // v42：暂停拦截期间不拦模板，照常交给 DX 渲染
    if (FCAutoBlockSuspended()) {
        if (gFCOrigSetTemplate) ((void (*)(id, SEL, id))gFCOrigSetTemplate)(self, _cmd, tpl);
        return;
    }
    @try { FCProbeRecord(@"DXRootView.setTemplateItem", tpl); } @catch (NSException *e) { }
    // v33 关键修复：88 横幅等卡片的模板名只在 setTemplateItem: 出现，setData: 数据里是空模板，
    // 所以 v29~v32 只拦 setData 时日志显示「源头拦截命中」但横幅照常完整渲染。
    // 这里命中即不设模板（不调原 IMP）+ 打实例标记，从源头掐断渲染链路。
    if (n.length && FCTplIsBlocked(n)) {
        if (!gFCBlockedRoots) gFCBlockedRoots = [NSHashTable weakObjectsHashTable];
        [gFCBlockedRoots addObject:(UIView *)self];   // v42：登记，暂停拦截时逐个清标记
        objc_setAssociatedObject(self, &kFCBlockedRoot, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        FCProbeRecord(@"源头拦截", n);
        FCLog(@"源头拦截模板(setTemplateItem): %@", n);
        return;
    }
    // v33 复用自愈：DXRootView 会被拿去复用渲染别的模板；这次模板名不命中就清掉旧标记，
    // 否则实例一旦拦过一次，之后所有正常卡片都会因残留标记被 setData 误拦（整块空白）。
    if (objc_getAssociatedObject(self, &kFCBlockedRoot))
        objc_setAssociatedObject(self, &kFCBlockedRoot, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (gFCOrigSetTemplate) ((void (*)(id, SEL, id))gFCOrigSetTemplate)(self, _cmd, tpl);
}
static void FCHookSetViewModel(id self, SEL _cmd, id vm) {
    @try { FCProbeRecord(@"DXScrollerLayoutCell.setViewModel", vm); } @catch (NSException *e) { }
    if (gFCOrigSetViewModel) ((void (*)(id, SEL, id))gFCOrigSetViewModel)(self, _cmd, vm);
}

// v57：setter hook 统一验签——必须是 (self, _cmd, id) 且返回 void。
static BOOL FCMethodAcceptsOneObjectArg(Method m) {
    if (!m) return NO;
    const char *enc = method_getTypeEncoding(m);
    if (!enc) return NO;
    NSMethodSignature *sig = nil;
    @try { sig = [NSMethodSignature signatureWithObjCTypes:enc]; }
    @catch (NSException *e) { sig = nil; }
    if (!sig || sig.numberOfArguments != 3) return NO;
    if ([sig methodReturnType][0] != 'v') return NO;
    return [sig getArgumentTypeAtIndex:2][0] == '@';
}

static void FCInstallProbeHooks(void) {
    Class root = NSClassFromString(@"DXRootView");
    if (root) {
        Method m = FCOwnMethod(root, @"setData:");
        if (FCMethodAcceptsOneObjectArg(m)) {
            gFCOrigSetData = method_getImplementation(m);
            method_setImplementation(m, (IMP)FCHookSetData);
        }
        Method t = FCOwnMethod(root, @"setTemplateItem:");
        if (FCMethodAcceptsOneObjectArg(t)) {
            gFCOrigSetTemplate = method_getImplementation(t);
            method_setImplementation(t, (IMP)FCHookSetTemplate);
        }
        // v40：高度规格 setter——把被拦运营位的高度从布局源头置 0
        Method hs = FCOwnMethod(root, @"setOriginalHeightSpec:");
        // v41：先验签名，参数必须是对象(@)。万一宿主把它写成 C 结构体（CGSize/WXLength 传值），
        // 用 id 签名去调会把栈搅烂——宁可不 hook，也不能崩。
        const char *hsEnc = hs ? method_getTypeEncoding(hs) : NULL;
        gFCHeightSetEnc = hsEnc ? [NSString stringWithUTF8String:hsEnc] : nil;
        NSMethodSignature *hsSig = nil;
        if (hsEnc) { @try { hsSig = [NSMethodSignature signatureWithObjCTypes:hsEnc]; } @catch (NSException *e) { } }
        BOOL hsOK = (hsSig && hsSig.numberOfArguments == 3 &&
                     [hsSig methodReturnType][0] == 'v' &&
                     [hsSig getArgumentTypeAtIndex:2][0] == '@');
        if (hs && hsOK) {
            gFCOrigSetHeightSpec = method_getImplementation(hs);
            method_setImplementation(hs, (IMP)FCHookSetHeightSpec);
        }
        FCLog(@"v41 高度 setter hook=%d(签名%@) enc=%@", hs ? 1 : 0,
              hsOK ? @"对象·已挂" : @"非对象·已跳过", gFCHeightSetEnc ? gFCHeightSetEnc : @"?");
    }
    Class cell = NSClassFromString(@"DXScrollerLayoutCell");
    if (cell) {
        Method m = FCOwnMethod(cell, @"setViewModel:");
        if (FCMethodAcceptsOneObjectArg(m)) {
            gFCOrigSetViewModel = method_getImplementation(m);
            method_setImplementation(m, (IMP)FCHookSetViewModel);
        }
    }
    FCLog(@"v28 源头取证钩子 root=%d cell=%d", root != nil, cell != nil);
}

static void FCInstallDeepHooks(void) {
    NSArray *table = @[
        @[@"FCSplashADSManager", @[@"show",@"start",@"requestSplashAd",@"loadSplashAd",@"showSplashAd"]],
        @[@"SplashAdManager",    @[@"show",@"start",@"load",@"requestAd",@"showSplash"]],
        @[@"SplashAdLibHandler", @[@"load",@"show",@"requestAd"]],
        @[@"CheckOutAlertInsertADViewController", @[@"viewDidLoad",@"show",@"loadAd"]],
        @[@"InterstScrAdLibTaku", @[@"show",@"load",@"requestAd"]],
        @[@"InterstScrAdLibUBIX", @[@"show",@"load",@"requestAd"]],
        @[@"OpenScrAdLibToBid",   @[@"show",@"load",@"requestAd"]],
        @[@"OpenScrAdLibUBIX",    @[@"show",@"load",@"requestAd"]],
        // v17：淘宝 10.56.10 源头拦截——开屏/激励/联盟 SDK 的展示与请求入口
        @[@"SPSplashController",          @[@"show",@"start",@"load",@"showSplash"]],
        @[@"SPSplashView",                @[@"show",@"start",@"load"]],
        @[@"TBSplashTransitionContext",   @[@"show",@"start"]],
        @[@"TBRewardService",             @[@"show",@"load",@"requestReward"]],
        @[@"TBCashRewardService",         @[@"show",@"load",@"requestReward"]],
        @[@"MunionAdRequestMiddleware",   @[@"request",@"load",@"start"]],
        @[@"AKTsAlimamaAdAbility",        @[@"show",@"load",@"request"]],
        // v58：淘宝广告位（参考第三方淘宝去广告插件）
        @[@"MPMCMessageCenterViewController", @[@"_syncABGray"]],
    ];
    for (NSArray *row in table) FCSwizzleOwnMethods(row[0], row[1]);
    FCInstallTaobaoAdHooks();   // v58：淘宝 4 个带参/整型返回的广告位 hook
    FCInstallProbeHooks();   // v28：源头参数取证（只旁听、不改行为）
}
#endif

#pragma mark - 入口

__attribute__((constructor))
static void FCAdBlockInit(void) {
    @autoreleasepool {
        // v73：构造期不做任何 hook / 协议注册 / 网络监听，降低启动风控误判。
        FCLog(@"v77 载入，Bundle=%@ 包=%ld(0通用/1丰巢/2淘宝)",
              [[NSBundle mainBundle] bundleIdentifier], (long)FCPackForCurrentApp());
        gFCAttempts = [NSMapTable weakToStrongObjectsMapTable];
        FCEnableSystemHookIfNeeded();
        FCSanitizeRulesOnce();   // v77：启动即清掉历史过大/通用类/短词规则，保留正式 tpl:/path:/cls: 指纹
        dispatch_async(dispatch_get_main_queue(), ^{
            // v77：无条件 Bootstrap——协议注册/装 hook 本身无副作用，真正的门在 gNetOn 与规则表；
            // 否则「只加网络拦截规则、不开采集」时 NSURLProtocol 未注册，规则不生效。
            FCNetBootstrap();
            FCEnsureBadgeWindow();
            // v16：加载后自动吸附右边缘收成小白条，不遮挡页面（点小白条仍可展开操作）
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                if (!gFCBadgeCollapsed && !gFCBadgeWindow.picking) {
                    gFCBadgeSide = 1;
                    [gFCBadgeWindow collapseToEdge];
                    FCLog(@"浮标已自动吸附右边缘");
                }
            });
            // v10：App 从后台回前台/冷启动激活时，页面是新建 view，强制重扫+重注入，恢复隐藏
            [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification
                object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *n){
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{
                    FCScanOnce();
                    FCApplyNativeRules();
                    FCInjectWebViews(YES);
                    FCUpdateBadge();
                    FCLog(@"前台激活：强制重扫完成，规则 %lu 条", (unsigned long)FCUserRules().count);
                });
            }];
            // v73：常驻 0.28s 扫描定时器（去掉 1200 次硬失效），后台由系统节能自然降频；
            // 页面切换通知仍会立即补扫，兼顾首屏压制与长时使用。
            __block NSInteger scanTicks = 0;
            NSTimer *scan = [NSTimer scheduledTimerWithTimeInterval:0.28 repeats:YES
                              block:^(NSTimer *t){
                FCScanOnce();
                if (++scanTicks % 10 == 0) FCInjectWebViews(NO);
                if (scanTicks % 2 == 0) FCUpdateBadge();
            }];
            [[NSRunLoop mainRunLoop] addTimer:scan forMode:NSRunLoopCommonModes];
            // v16：页面 push/pop/tab 切换后立即重扫（视图刚创建是最容易闪现的时刻）
            [[NSNotificationCenter defaultCenter] addObserverForName:@"UINavigationControllerDidShowViewControllerNotification"
                object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *n){
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{ FCScanOnce(); });
            }];
            [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationWillEnterForegroundNotification
                object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *n){
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{ FCScanOnce(); });
            }];
#ifdef FC_DEEP_HOOKS
            // v73：Deep 档默认启用宿主广告源头 hook（v67 的网络注入/协议接管仍默认关闭）。
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{ FCInstallDeepHooks(); });
#endif
        });
    }
}
