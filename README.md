# 旅行工作台 · iOS 原生版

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
│  ├─ Info.plist            # ATS 放开明文（局域网 http）、竖屏
│  ├─ Design/Theme.swift    # 设计 token，色值沿用 site/css/style.css
│  ├─ GlassKit/Glass.swift  # 玻璃层：iOS 26 原生 / iOS 18 降级
│  ├─ Net/
│  │  ├─ APIClient.swift    # Cookie 会话 + ETag 304 + 409 冲突
│  │  └─ AppModel.swift     # 会话 / 数据 / 同步状态
│  └─ Features/
│     ├─ Login/LoginView.swift
│     ├─ Root/RootView.swift      # 4 个 tab + 我的
│     ├─ Trips/TripsView.swift    # 行程列表 / 卡 / 详情
│     └─ Gallery/DesignGalleryView.swift   # 设计画廊（代替 Preview）
├─ TravelKit/               # 跨平台核心包（无 SwiftUI 依赖，Windows 可测）
│  ├─ Sources/TravelKit/
│  │  ├─ AnyJSON.swift      # 无损 JSON 树
│  │  ├─ Payload.swift      # 9 个集合的结构保证
│  │  ├─ Views.swift        # Trip / Bill / Companion 视图
│  │  ├─ Settlement.swift   # 分摊结算（移植 site/js/split.js）
│  │  ├─ TripClock.swift    # 天数 / 第几天
│  │  ├─ Money.swift        # 分 <-> 元
│  │  └─ PayloadMerge.swift # 三方合并（409 之后用）
│  └─ Tests/TravelKitTests/
├─ project.yml              # XcodeGen 工程描述（不手写 .pbxproj）
└─ codemagic.yaml           # 云构建：出未签名 IPA
```

`.xcodeproj` 是生成物，不进版本库。

---

## 2. 现在到哪一步了

已完成 **P0（链路验证）+ P0.5（地基）**：

- [x] 核心逻辑包 + 单测：结算、日期、三方合并、JSON 无损
- [x] 设计 token、玻璃组件（含 iOS 18 降级）、设计画廊
- [x] 登录页（服务器地址 / 测试连接 / 离线使用）
- [x] 4 tab 骨架、行程列表与详情（含结算摘要）
- [x] APIClient：Cookie 会话、ETag 304、409 冲突合并
- [x] XcodeGen + Codemagic 配置

没做（按 P1–P5 排）：新建行程、路线地图与拖拽排序、记一笔、SwiftData 离线、推送、行程单导出。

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

| 阶段 | 内容 | 验收 |
|---|---|---|
| P1 | 骨架补完：空态插画、错误提示、服务器地址校验、设置页 | 冷启动到进 tab 全程原生手感 |
| P2 | 行程：新建/编辑、MapKit 路线、长按拖拽排序、地点详情 sheet | 建行程 → 加地点 → 调序 → 回写全通 |
| P3 | 记账：记一笔、按行程账单、结算页（复用 `Settlement`）、打包清单 | 与网页版 `split.js` 逐分对齐 |
| P4 | 离线：SwiftData 本地真源、变更队列、后台刷新、冲突提示 | 飞行模式可写，恢复网络自动补推 |
| P5 | 打磨：行程单（ImageRenderer）、Dynamic Type、VoiceOver、重签流程写进脚本 | 真机走完一趟完整旅行 |
