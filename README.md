# 山外山 · iOS 原生版

把 `D:/WorkBuddy/travel` 那个网页版工作台做成一台真正装在 iPhone 上的原生 App：
SwiftUI 写界面，数据仍然和网页版读写同一份 payload。

> 和 `../ios-app/`（Scripting 里的 WebView 版）不是一回事：
> 那个是把网页套进 WebView，这个是原生控件 + 原生手势 + 原生动画。
> 两者并存互不影响，`../site` 和 `../server` 一行都没动。

---

## 1. 目录

```
app-dev/
├─ App/                     # SwiftUI 应用
│  ├─ TravelApp.swift       # @main
│  ├─ Info.plist            # ATS 放开明文（局域网 http）、手机竖屏 / iPad 四方向
│  ├─ Design/Theme.swift    # 设计 token v2「山径手账」：暖纸底 / 晨雾渐变 / 宋体 Display / 圆体数字
│  ├─ Design/Components/    # v2 组件库：CoverView(封面兜底+等高线) / SurfaceCard / Progress / Chips / Cards / Controls
│  ├─ GlassKit/Glass.swift  # 玻璃层：iOS 26 原生 / iOS 18 降级；cardSurface / elevation
│  ├─ Assets.xcassets/      # AppIcon（网页版 favicon 重画）+ AppMark
│  ├─ Net/
│  │  ├─ APIClient.swift    # Cookie 会话 + ETag 304 + 409 冲突
│  │  ├─ AppModel.swift     # 会话 / 数据 / 同步状态
│  │  └─ Mutations.swift    # 写入路径：改本地 doc → push()
│  ├─ Support/
│  │  ├─ AppDate.swift      # DatePicker ↔ "yyyy-MM-dd"（本地时区）
│  │  ├─ CategoryStyle.swift # 账单分类 → SF Symbol
│  │  └─ ImageCache.swift   # 远程封面：actor 内存缓存 + ImageIO 降采样
│  └─ Features/
│     ├─ Login/LoginView.swift    # 晨雾渐变 + 等高线；iPad 左右分栏
│     ├─ Root/RootView.swift      # 5 个 tab + 我的（卡片化）
│     ├─ Trips/TripsView.swift    # 行程列表：Hero 卡 + 筛选胶囊 + 行卡；iPad 分栏
│     ├─ Trips/TripDetailView.swift  # 行程详情：封面 Hero / 三格统计 / 预算环 / 结算 / 同行人
│     ├─ Trips/TripEditorView.swift  # 新建 / 编辑 + 同行人明细（卡片式表单）
│     ├─ Trips/TripSheetView.swift   # 行程单导出（ImageRenderer → PNG；纸面固定 720 浅色）
│     ├─ Spots/SpotsView.swift       # 规划：地点按天排布 + 当天内排序（iPad 右栏常驻地图）
│     ├─ Spots/TripRouteSheet.swift  # 路线页外壳 + TripRouteMap（地图本体，可嵌入）
│     ├─ Spots/DrivingRoutes.swift   # MKDirections 驾车路径：串行 + 限速降级 + 缓存
│     ├─ Budget/LedgerView.swift     # 记账流水 + 合计 + 支出结构
│     ├─ Budget/BillSheets.swift     # 记一笔 + 结算方案
│     ├─ Pack/PackView.swift         # 打包清单（分组勾选 + 底部输入）
│     └─ Gallery/DesignGalleryView.swift   # 设计画廊（代替 Preview）
├─ TravelKit/               # 跨平台核心包（无 SwiftUI 依赖，Windows 可测）
│  ├─ Sources/TravelKit/
│  │  ├─ AnyJSON.swift      # 无损 JSON 树
│  │  ├─ Payload.swift      # 9 个集合的结构保证 + upsert/update/remove
│  │  ├─ Views.swift        # Trip / Bill / Companion 视图
│  │  ├─ Settlement.swift   # 分摊结算（移植 site/js/split.js）
│  │  ├─ Currency.swift     # 币种表 + 汇率（含默认汇率兜底）
│  │  ├─ Bills.swift        # BillDraft / BillCategory
│  │  ├─ TripDraft.swift    # 新建行程的字段规则
│  │  ├─ Spots.swift        # 地点视图 / 按天归一化 / onMove 语义
│  │  ├─ TripChecks.swift   # 出行核验（没订住宿 / 同天两城 …）
│  │  ├─ Packing.swift      # 打包条目 + 四个分类
│  │  ├─ TripClock.swift    # 天数 / 第几天
│  │  ├─ Money.swift        # 分 <-> 元
│  │  ├─ UID.swift          # id 生成（与网页版同约定）
│  │  ├─ CoverPalette.swift # 封面兜底色板：按名字确定性取 8 组之一（同网页版 hash）
│  │  ├─ DiskStore.swift    # 本地快照：整份 payload + base 落盘
│  │  └─ PayloadMerge.swift # 三方合并（409 之后用）
│  └─ Tests/TravelKitTests/ # 写入 / 落盘 / 合并 / 结算 / 币种
├─ project.yml              # XcodeGen 工程描述（不手写 .pbxproj）
├─ codemagic.yaml           # 云构建：出未签名 IPA
├─ docs/
│  ├─ design-v2.md          # 设计 v2 方案（S1→S6 实施清单）
│  └─ design-v2.html        # 视觉稿
└─ scripts/
   ├─ push.sh               # 推送重试（SSH 443）
   ├─ make_icon.py          # 按 favicon.svg 重画 AppIcon（1024）+ AppMark
   └─ resign.sh             # 7 天过期后重签（macOS；Windows 见 README）
```

`.xcodeproj` 是生成物，不进版本库。

---

## 2. 现在到哪一步了

已完成 **P0（链路验证）+ P0.5（地基）+ 写入层**：

- [x] 核心逻辑包 + 单测：结算、日期、三方合并、JSON 无损、币种与草稿字段
- [x] 设计 token、玻璃组件（含 iOS 18 降级）、设计画廊
- [x] 登录页（服务器地址 / 测试连接 / 离线使用）
- [x] 4 tab 骨架、行程列表与详情（含结算摘要）
- [x] APIClient：Cookie 会话、ETag 304、409 冲突合并
- [x] XcodeGen + Codemagic 配置
- [x] 写入路径：记一笔、改金额、删账单、打包清单增删勾选、新建/编辑/删除行程
- [x] 结算页（转账方案 + 每人净额）、支出结构条、预算进度
- [x] 本地快照：整份 payload + base 写进 Application Support，冷启动同步读盘；离线记的账杀了进程也在
- [x] 恢复网络自动补推：进 App、切回前台、点「立即同步」三处补推；401 不再把人踢出已缓存的空间
- [x] 规划页：地点按天排布（待规划沉底）、当天内拖拽排序、改名/改天/填坐标、左滑删除
- [x] 路线地图：MapKit + MKDirections 真实驾车路径（按天分色、站点编号、里程与耗时）；算不出的段退回虚线直线
- [x] iPad：行程左右两栏、规划页右边常驻地图、四方向旋转、行程单预览限宽
- [x] 行程单导出：离屏渲染成长图，对外版/内部版两套，走系统分享面板
- [x] App 名「山外山」+ 图标按网页版 favicon 重画；登录页与启动页用同一个标记
- [x] Dynamic Type：字体全部换成文本样式（固定字号不跟系统放大）；图标按钮补朗读标签

设计 v2「山径手账」（方案见 `docs/design-v2.md`，S1→S6 已落地）：

- [x] Theme v2 token：暖纸底 `#F7F6F2`、晨雾渐变 `#2F6FED → #3E86F6 → #17B8A6`、宋体 Display 三轨字阶、圆体等宽数字
- [x] 组件库 `Design/Components/`：封面兜底（8 组渐变 + 等高线）、SurfaceCard / SectionHeader / EmptyState、ProgressRing/Bar/StatTile、Chip/ChipRail/DayRail、HeroTripCard/TripRowCard、PrimaryButton/GlassIconButton/GlassBar
- [x] 逐屏换皮：行程列表 / 详情 / 规划 / 路线地图 / 记账 / 记一笔 / 结算 / 准备 / 登录 / 我的 / 行程单预览 / 新建编辑行程
- [x] 封面：远程图走 `ImageCache` actor + ImageIO 降采样（缩略 400px / 大图 1400px），`data:` 只解一次，兜底只画不写回
- [x] 玻璃只给浮动层（tab bar、玻璃圆钮、快加条、地图图例、sheet 头）；卡片 = 纯色 + 双层阴影 + 发丝边
- [x] 深浅色：`CardElevation` / `ElevationModifier` / `FallbackGlass` / `PaperBackdrop` 按 colorScheme 收敛
- [x] 无障碍：状态/待定位/超支带文字不只靠颜色、命中区 ≥ 44、装饰 `accessibilityHidden`、Reduce Motion 分支

没做：后台刷新与远程推送（免费账号没有 APNs）。

---

## 3. Windows 上能做什么

界面改动用云构建看效果；**逻辑改动在 Windows 本地就能测**，不用等十几分钟：

```bash
# 一次性：装 swift.org 的 Windows 工具链（需要 VS2022 Build Tools）
# https://www.swift.org/install/windows/

cd D:/WorkBuddy/travel/app-dev/TravelKit
swift test
```

能测的都是最容易悄悄算错的东西：分摊的余数分配、`until` 退出日、分组只在组间转账、409 之后的三方合并、未建模字段是否会丢。

> 当前这台机器上**没有** Swift 工具链，所以这份代码还没跑过 `swift test`，也没跑过 `xcodebuild`。
> 第一次云构建时优先看这一步的报错——单测比界面回归便宜得多。

---

## 4. 云构建出包

1. 把 `app-dev/` 推到 GitHub（建议独立仓库或作为 `travel` 仓库的子目录）。
2. 在 Codemagic 里 Add application → 选中仓库 → 它会自动读到 `codemagic.yaml`。
3. 跑 `ios-unsigned` 工作流，产物里拿 `TravelApp-unsigned.ipa`。

流水线做四件事：跑单测 → `xcodegen generate` → `xcodebuild` 不签名编译 → 打成 `Payload/*.app` 的 zip（就是 IPA 结构）。

要开真·液态玻璃：把 `project.yml` 里那段 `OTHER_SWIFT_FLAGS: -DLIQUID_GLASS` 的注释去掉，并把 `xcode` 固定到 26 系列。

---

## 5. 装到手机（无开发者账号，自签）

Windows 侧用 **Sideloadly**（需先装 iTunes）或 **AltStore**：

1. 下 `TravelApp-unsigned.ipa`
2. Sideloadly 里填 Apple ID（免费账号即可）→ Start
3. 手机上 **设置 → 通用 → VPN与设备管理** 信任该描述文件
4. 打开 App，在登录页填服务器地址

三条硬约束，设计上已经避开：

| 约束 | 影响 | 我们的处理 |
|---|---|---|
| 证书 **7 天**过期，App 直接打不开 | 出门旅行前必须重签 | 功能上不依赖长驻后台；重签会重装但不丢数据（数据在服务端 + 后续本地库） |
| 免费账号**没有 APNs** | `server/push.js` 用不上 | 不做远程推送；改成进 App 拉取 + 本地通知，挪到 P4 之后 |
| 多 target（Widget / 扩展）签名易失败 | 不能顺手加小组件 | v1 全程单 target |

> 顺带一句：如果打算长期用，99 美元/年换 TestFlight（90 天有效、免重签、有推送）比每 7 天折腾一次便宜。

### 7 天后过期怎么办

不是 App 坏了，是免费证书到期。重签一次再装一遍，**数据不丢**：本体在服务端，本地那份快照在 `Application Support/TravelWorkbench/`，同一 bundle id 覆盖安装不会清它。

Windows（当前环境）：

1. Sideloadly 拖入 `TravelApp-unsigned.ipa` → 填 Apple ID → Start
2. 手机上 **设置 → 通用 → VPN与设备管理 → 开发者 App** 重新信任
3. 打开 App，直接就是上次的数据；没网也会先显示本地快照

macOS（将来有 Mac 时）：`./scripts/resign.sh TravelApp-unsigned.ipa`，它会解包、先签 `Frameworks/` 里的嵌套项再签外层、重新打包（顺序反了外层签名会失效）。Windows 上这个脚本只打印上面那三步 —— 没有 `codesign`，别指望命令行能签。

出门前先看一眼 App 还能不能打开，比在机场发现打不开强。

---

## 6. 后端契约（照抄，不要自己发明）

| 行为 | 细节 |
|---|---|
| 登录 | `POST /api/auth/login {username, password}`，服务端下发 HttpOnly Cookie `td_sid`，**7 天固定过期**、不滑动续期 |
| 读数据 | `GET /api/data`，返回 `{rev, updatedAt, datasetId, shared, payload}`；带 `If-None-Match` 时内容没变回 **304** |
| 写数据 | `PUT /api/data {payload, rev}`；`rev` 与服务端不一致回 **409** + 当前 payload |
| 失败 | 未登录 **401**；审核中/停用 **403**；登录尝试过多 **429** |

客户端对应实现：

- Cookie 交给 `HTTPCookieStorage`，不自己存 token；
- 304 视为「已同步」，不重画；
- 409 **不是错误**，是「该合并了」：`PayloadMerge` 按集合 + id 三方合并，再用新 rev 重推一次，只把真正同字段对撞的记录成冲突。

### 为什么后端这次没改

乐观锁**本来就有**（`server/routes/data.js:67` 传 `body.rev`，`server/db.js:323` 比对 `row.rev`）。
再加一个 `baseVersion` 会和网页端正在用的 `rev` 语义打架，所以后端一行没动。

---

## 7. 两个关键设计决定

**① 模型层用 JSON 树，不用 Codable 结构体**

服务端存的是整份 payload，网页版往里塞了很多客户端字段（`trip.wx`、`spot.notes`、`bill.__masked`…）。
如果 iOS 端把它们解码成固定字段的结构体再 encode 回去 PUT，**没声明的字段会整批消失** —— 一次保存静默删数据。
所以 `AnyJSON` 保留原始树，只有要读要改的字段用 `TripView` / `BillView` 包一层，写回只覆盖那个键。
单测 `testUnknownFieldsArePreserved` 守的就是这条。

**② 玻璃只做浮层，不做内容底**

tab bar、浮动按钮、toolbar、sheet 顶栏才用玻璃；内容卡片是纯色 + 0.8pt 描边。
理由：整屏玻璃会把文字对比度拉垮，也吃性能（旧 WebView 版横滑发涩就是滤镜层数太多）。
每屏玻璃层控制在 3 层以内。

---

## 8. 下一步

| 阶段 | 内容 | 状态 |
|---|---|---|
| P1 | 骨架补完：空态、错误提示、服务器地址校验 | ✅ 登录页有「测试连接」，各页有引导式空态 |
| P2 | 行程：新建/编辑、同行人与分组、地点规划、MapKit 路线 | ✅ 地点按天排布 + 当天排序 + MKDirections 驾车路径（直线兜底）；iPad 两栏 |
| P3 | 记账：记一笔、按行程账单、结算页、打包清单 | ✅ 三块都可写，与网页版字段逐项对齐 |
| P4 | 离线：本地快照、恢复网络补推 | 🚧 第一层已通（整份快照落盘 + 三处补推）；后台刷新与本地通知未做 |
| P5 | 打磨：行程单（ImageRenderer）、Dynamic Type、VoiceOver、重签脚本 | ✅ 行程单双版本导出、字体改文本样式、图标按钮与状态有朗读标签、重签流程成文 |

### 写入层到底写了什么

App 原来只能读。这一版补上了写入路径，所有改动都是「先改本地 doc（界面立刻生效）→ 再 push()」：

- `App/Net/Mutations.swift`：`saveBill` / `updateBillAmount` / `deleteBill` / `addPackingItem` / `togglePacking` / `deletePackingItem` / `saveTrip` / `deleteTrip`
- `TravelKit/Bills.swift`：`BillDraft`（对齐网页版 `budget.js` 的 patch 字段与量纲）、`BillCategory`
- `TravelKit/TripDraft.swift`：`TripDraft`（日期只填一头自动补齐、budget 取整、分组写两遍）
- `TravelKit/Currency.swift`：币种表 + 汇率，`rateOf()` 的「settings 缺项退回默认值」也照抄了

**顺手修掉一个真 bug**：本位币字段是 `settings.currency`，不是 `settings.baseCurrency`。写错的话本位币永远是 CNY，外币账单的合计与结算全错 —— 现在有 `testBaseCurrencyReadsCurrencyKey` 盯着。

### 离线为什么只用一个 dirty 标记，而没有变更队列

写入接口是**整份 payload 的 PUT**（带 `rev`），没有字段级增量。所以离线期间攒了多少笔，语义上都只是「本地这一份 doc 还没推上去」：一个 `dirty` 就够，不需要按操作排队 —— 恢复网络时整份重推，再让 `rev` 撞一次 409 走三方合并，和在线时的代码路径完全一样。

真正容易错的是**存什么**。`Snapshot` 必须同时存 `payload`（本地当前这份，可能含未推送改动）和 `base`（上一次已知的服务端那份）：

| 状态 | payload | base | 后果 |
|---|---|---|---|
| 干净 | 服务端那份 | 同一份 | 下次 409 有合并依据 |
| 脏 | 本地改过的 | **保持不动** | 合并时能分清「我改的」和「别人改的」 |
| 脏 + base 被本地顶掉 | 本地改过的 | 本地改过的 | 别人设备的改动会被整段覆盖，**且不报错** |

`DiskStoreTests.testDirtyKeepsBaseUnchanged` 守的就是这张表的第二行。落盘用 `.atomic`（先写临时文件再替换），半截 JSON 不会留在盘上；文件真坏了就当没有并删掉 —— 服务端那份还在，比每次启动都解码失败强。

补推有三个入口：`bootstrap()`（上次没推完的，且**先推再拉**，顺序反了会把本地改动拉没）、`scenePhase == .active`（后台被挂起时那次 push 没跑完）、以及「我的 → 立即同步」。401 不再直接踢回登录页：有本地数据就留在 tab 里，只标 `needsSignIn`，改动继续存本机 —— 在路上被登出，比数据看起来旧一点糟得多。

### 地点为什么不另建一个集合

网页版把规划数据**挂在行程上**（`trip.spots = [...]`），`db.spots` 那个是「我的地点」库，两回事。iOS 版照抄这个位置，不新建集合 —— 另起炉灶等于两端各存一份，谁也不会去读对方那份。

三条必须一起照抄的约定（`site/js/pages/spots.js`）：

| 约定 | 为什么不能改 |
|---|---|
| `day = 0` 是「待规划」 | 当成「第 0 天」排到最前，整块板子的顺序就错了 |
| **数组顺序就是当天顺序**，没有 order 字段 | 网页版拖完是「先按天、再按卡片顺序」写回，iOS 也必须写这个次序 |
| 同一条行程里地点名不重复 | 网页版按 `name` 去重，绕过去会出现两行同名卡片 |

跨天拖动故意没做：`List` 的 `onMove` 只在自己那一段里生效，硬做跨段手势要么脆弱、要么骗用户。改「第几天」放在编辑页的选择器里，一步到位。「当天内排序」则必须精确复刻 SwiftUI 的 `onMove` 语义 —— 那个 `move(fromOffsets:toOffset:)` 定义在 SwiftUI 里，而 `TravelKit` 不依赖 SwiftUI（Windows 上要能跑单测），所以自己实现了一份，`SpotsTests` 逐条对齐语义。


### 地图为什么要「先算驾车、算不出才画直线」

网页版用高德瓦片 + `/api/drive` 驾车规划。iOS 版不照搬瓦片（key 要跟着安装包发出去，境外还没数据），但**驾车路径本身是接上的**：`DrivingRoutes` 逐段调 `MKDirections`，拿到贴着道路走的 polyline、里程和耗时。

三个坑必须一起处理，少一个就会在真机上翻车：

1. **限速**：Apple 对这个接口有速率上限，超了回 `MKError.loadingThrottled`。所以逐段串行、每段之间让 350ms、整体封顶 30 段；一旦被限速，剩下的段停止请求、直接按直线画，不再继续撞墙。
2. **太短的段不请求**：同一条街上的两个点，算出来的路线还不如直线清楚（小于 30m 直接跳）。
3. **失败不弹错**：用户要的是一条路线，不是「网络错误」对话框。境外、无路线、没网一律退回两点直线，并在图例里写「部分路段用直线代替」。

**虚实就是准确度**：算出来的段画 4.5pt 实线，退回的段画 3pt 虚线。不用读文案就知道哪一截是估的。图例里另有「驾车 / 直线」切换，切到直线等于关掉驾车视角再看一眼全局方向。

坐标不转换是对的：网页版存的是高德 POI 的 GCJ-02，国内 MapKit 底图与坐标同一口径，钉点不偏；出了境网页版拿到的是 WGS-84 一类值，同样对得上。

### iPad 布局：哪里分栏，哪里不分

只给「本来就有主从关系」的地方分栏，别的地方不硬凑。记账是一列流水、准备是一张勾选清单、「我的」是一页设置 —— 给它们加一条空的分栏只会让人多戳一下。

- **行程**：`NavigationSplitView`，左栏行程卡、右栏详情。手机仍然是 `NavigationStack`，同一个列表用 `NavigationLink(value:)` 同时喂两边 —— 维护两套界面就等着两套 bug。
- **规划**：左边按天排队、右边常驻地图（`TripRouteMap`），改一个地点右栏立刻重算。这也是把地图从 sheet 里拆成独立视图的原因：同一份地图逻辑只能有一处实现。

两个容易被忽略的点：

- 分栏只在 `horizontalSizeClass == .regular` 时开。iPad 的 Slide Over / 分屏被压窄时会自动退回单栏，不用手写宽度断点。
- `TARGETED_DEVICE_FAMILY` 从 `"1"` 改成 `"1,2"`，`Info.plist` 补 `UISupportedInterfaceOrientations~ipad` 四方向；**不要**设 `UIRequiresFullScreen`，设了就直接失去分屏。
- 行程单预览限宽 520pt：720pt 的纸面撑满 iPad 会大到一屏看不完整。

### 行程单为什么分两版

网页版那张长图（`site/js/trip-sheet.js`）近 800 行样式，本版只做「真的会被用到的部分」：封面、出发前核验、按天行程、打包进度、费用、同行人。

对外版关掉预算/已花/超支 —— 这张单子经常直接发给同行者甚至发朋友圈，自家账目不该跟着出去。iOS 侧把「核验规则」抽进 `TravelKit/TripChecks.swift` 并加了单测：`trip-sheet.js` 里那几条判断没有测试，抄错不会报错，只会让「还没订住宿」这种提醒静默消失。

导出走的链路是 `ImageRenderer` → `UIImage` → 临时 PNG → `ShareLink`，不自己写分享面板。页面宽度写死 720pt、颜色写死浅色：长图不该因为手机开着深色模式就变成一张黑底图。

### 无障碍：固定字号是个真坑

`Theme.Font` 原来是 `.system(size:)`，**完全不跟「文字大小」设置走** —— 用户把系统字体调到最大，App 里一行都不变大，等于没做 Dynamic Type。这一版全部换成文本样式（`.title2` / `.headline` / `.subheadline` / `.footnote` / `.caption2`），这些样式在默认档位正好是原来那几号字，默认观感不变，调大才跟着放大。

VoiceOver 侧补了两类：图标按钮（记一笔、结算、加地点、更多、加入清单）都有 `accessibilityLabel`；状态要合成一句话读的（打包是否完成、第几站去哪）用 `accessibilityLabel` 覆盖，装饰性图标（色点、地图钉、箭头）`accessibilityHidden(true)`。
