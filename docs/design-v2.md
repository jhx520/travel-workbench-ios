# 山外山 · 改版方案 v2「山径手账」+ Swift / UIKit 最佳实践

> 范围：只改 **App/Design、App/GlassKit、App/Features** 的呈现层。
> 不改：接口、payload 字段、9 个集合结构、409 合并、`day = 0` / 数组顺序 / 按 name 去重 / 结算算法。
> 视觉稿：`docs/design-v2.html`（用浏览器打开，或直接在 WorkBuddy 预览面板看）。

---

## 0. 一句话结论

现在的问题不是「颜色不好看」，是**整套视觉语言是网页后台的**：冷蓝白底 + 白卡片 + 0.8pt 灰线 + 一种字号。改版把「旅行的感觉」补回来——**宋体标题、封套封面、等高线母题、晨雾渐变、纸感底色、只有浮动层用玻璃**——数据一个字段都不动，只换皮与骨架。

---

## 1. 诊断：为什么现在看着「像网页后台」

| 现状（代码里的事实） | 问题 | v2 对策 |
|---|---|---|
| `canvas #EEF2F8` + 白卡 + 0.8pt `line` | 层级全靠细线，卡片贴在底色上，没有纵深 | 暖纸底 `#F7F6F2` + 双层阴影 + 渐变发丝边 |
| 所有屏都是「标题 + 一列等宽卡片」 | 没有主次，扫一眼不知道先看哪 | 每屏一个 **Hero 焦点**（下一趟 / 合计 / 进度环） |
| 行程没有封面（`trip.cover` 字段根本没渲染） | 这是「目的地」产品，却没有目的地感 | `CoverView`：真图 / 确定性渐变+等高线兜底 |
| 字体只有默认 sans，标题只差字重 | 没有 display 字阶，像后台表单 | 宋体 Display + SF Pro + SF Rounded 数字三轨 |
| 数字用普通字体 | 金额变化会左右跳 | `.monospacedDigit()` + `.contentTransition(.numericText())` |
| 圆角 10/14/18/20/24 五档，间距 14/16/20 混用 | 节奏散 | 圆角 4 档 + 胶囊；间距 4pt 网格 |
| 玻璃只出现在状态胶囊和 tab bar | 没有材质层次，也没用足 Liquid Glass | 玻璃只给浮动层（FAB、快加条、图例、sheet 头） |
| 图标都是单色 SF Symbol | 记账分类一眼分不清 | 分类用「着色圆角方块 + 符号」 |
| 深色模式只是把颜色反过来 | 没有深度 | 墨夜底 + 抬升面 + 顶部高光渐变 |

---

## 2. 设计语言「山径手账」

### 2.1 三个母题

1. **等高线**——对应「山外山」。用 `Canvas` 画同心不规则闭合曲线，低透明度。出现在：封面兜底、空态、登录背景、分区大数字背后。
2. **晨雾渐变**——品牌色 `#2F6FED → #3E86F6 → #17B8A6`。只给「进度 / 主操作 / 选中态」用，不铺大面积。
3. **纸感底**——浅色不是灰蓝，是暖纸 `#F7F6F2`，叠三层极淡径向光（上白、右冷蓝、下暖琥珀）。

### 2.2 颜色 token

**浅色**

| token | 值 | 用途 |
|---|---|---|
| `paper` | `#F7F6F2` | 页面底 |
| `paperWash` | 径向 `#FFFFFF` / `#E8F0FF` / `#FFF1E2` | 背景氛围（Canvas 三层） |
| `card` | `#FFFFFF` | 卡片 |
| `cardAlt` | `#FBFAF7` | 输入底 / 次级块 |
| `line` | `#E8E5DB` | 发丝描边 |
| `ink` | `#101B2D` | 主文字 |
| `ink2` | `#3C4A5F` | 次文字 |
| `muted` | `#6C7A8E` | 辅助 |
| `faint` | `#A0A9B8` | 最弱（占位、装饰） |
| `brand` | `#2F6FED` | 主色 |
| `brandDeep` | `#1B49B8` | 按下 / 渐变起点 |
| `brandSoft` | `#E9F0FF` | 浅底 / 选中底 |
| `teal` | `#17B8A6` | 渐变尾 / 辅助成功 |
| `green` | `#17A673` | 完成 / 收入 |
| `amber` | `#E8963C` | 进行中 / 倒计时 |
| `orange` | `#D97706` | 警示文字（比 amber 深一档保对比度） |
| `red` | `#E5484D` | 超支 / 删除 |
| `violet` `#7C5CFC` / `rose` `#E8608F` | | 分类色 |

**深色**

| token | 值 |
|---|---|
| `paper` | `#0A0E14` |
| `card` | `#141A23` |
| `cardAlt` | `#1A212C` |
| `line` | `#232C39` |
| `ink` | `#EDF1F7` |
| `ink2` | `#C2CBD8` |
| `muted` | `#8D99AB` |
| `faint` | `#66717F` |
| `brand` | `#5B8DEF`（深色下亮一档，保证对比度） |
| `brandFill` | `#2F6FED`（实心填充仍用原色） |
| `brandSoft` | `#16233B` |
| `green` `#2BC48A` / `amber` `#F0A94E` / `red` `#F2686C` | |

**渐变**

- `gradBrand`：`135° #2F6FED → #3E86F6(45%) → #17B8A6`
- `gradWarm`：`135° #F2994A → #E8608F`（超支 / 倒计时强调）
- `gradScrim`：`180° rgba(8,15,30,.02) → rgba(8,15,30,.18)(45%) → rgba(8,15,30,.74)`（封面压字用）

### 2.3 字体（三轨，全部跟随 Dynamic Type）

| 角色 | 实现 | 默认大小 | 用途 |
|---|---|---|---|
| `display` | `Font.custom("STSongti-SC-Bold", size: 30, relativeTo: .largeTitle)` | 30 | 页面大标题、Hero 行程名 |
| `displayS` | `Font.custom("STSongti-SC-Bold", size: 22, relativeTo: .title2)` | 22 | 卡片标题、Day 大数字 |
| `title` | `.title3.weight(.semibold)` | 20 | 分区标题 |
| `headline` | `.headline` | 17 | 行标题、按钮 |
| `body` | `.subheadline` | 15 | 正文 |
| `caption` | `.footnote` | 13 | 元信息 |
| `eyebrow` | `.caption2.weight(.semibold)` + `tracking(0.8)` | 11 | 「下一趟」「合计」小标签 |
| `number` | `.system(.rounded, design: .rounded).weight(.semibold).monospacedDigit()` | 17–34 | 金额、天数、计数 |

> 宋体缺失时 `Font.custom` 会自动回退到系统字体，不会崩；但**必须真机看一眼**（模拟器/真机都自带 Songti SC）。中文正文一律不用宋体，只在 Display 用。

### 2.4 间距 / 圆角 / 阴影

- 间距：`4pt` 网格 —— `xs 4 / sm 8 / md 12 / lg 16 / page 20 / xl 24 / section 28`。卡片内边距 `18`，分区之间 `28`。
- 圆角：`sm 10`（小标签）/ `md 14`（缩略图、输入）/ `lg 18`（统计块）/ `card 22`（卡片）/ `hero 28` / `Capsule()`。
- 阴影（浅色；深色减半并去掉第一层）：
  - `card`：`y1 b2 .04` + `y12 b28 -12 .16`
  - `hero`：`y18 b36 -14 .28`
  - `floating`：`y10 b30 -8 .22`
- 描边：`inset 0.5pt` 的 `ink.opacity(0.05)`；卡片高光用 `linearGradient(white .9 → clear)` 做「上缘受光」。

### 2.5 材质：玻璃只给浮动层

| 层 | 用法 |
|---|---|
| tab bar | 系统 `TabView`（iOS 26 原生玻璃 / iOS 18 系统材质），不自己画 |
| 浮动按钮 / 快加条 / 地图图例 / 筛选条（滚动后） | `glassSurface(in:)`：iOS 26 `.glassEffect`，iOS 18 `ultraThinMaterial` + 高光 + 亮边 |
| 内容卡片 | **纯色 + 阴影**，绝不用玻璃（对比度会垮，也吃性能） |
| 每屏玻璃层 | ≤ 3 |

### 2.6 封面系统 `CoverView`

优先级：

1. `trip.cover` / `spot.cover` 是 `http(s)://` 或 `data:` → `AsyncImage`（配 `URLCache` 50MB 内存 / 200MB 磁盘；加载中显示兜底，失败也回兜底，不显示破图）。
2. 否则：**确定性兜底** —— 取 `name`（空则 `id`）做 `hash = (hash * 31 + charCode) % 9973`，从 8 组双色渐变里取 `hash % 8`，叠等高线 + 左上折角高光。同一趟行程永远是同一张。
3. **绝不把生成的占位写回 payload**（否则网页版也会被塞进一条本地颜色字符串）。

8 组兜底渐变：晨雾 `#5B8DEF→#22C1A5`、暮霞 `#F2994A→#E8608F`、远山 `#7C5CFC→#3B82F6`、湖光 `#17B8A6→#2F6FED`、花火 `#E8608F→#F2994A`、深海 `#2F6FED→#1B49B8`、云海 `#8AB4F8→#B5A8F0`、林间 `#34C759→#17B8A6`。

### 2.7 动效与触感

| 场景 | 动效 | 触感 |
|---|---|---|
| 卡片按下 | `scaleEffect(0.98)` + 透明度 0.92，`spring(response:.3, damping:.7)` | — |
| 金额变化 | `.contentTransition(.numericText())` | — |
| 勾选打包 | `symbolEffect(.bounce)` + 划线 | `.sensoryFeedback(.success)` |
| 切天 / 切范围 | `matchedGeometryEffect` 选中底 | `.selection` |
| 保存 / 同步成功 | 按钮内 `ProgressView` → 对勾 | `.success` |
| 超支 | 进度条变 `gradWarm` + 数字变红 | `.warning` |
| 减少动态效果 | `@Environment(\.accessibilityReduceMotion)` → 只做透明度淡入 | — |

---

## 3. 组件库（`App/Design/Components/`）

| 组件 | 说明 | 关键规格 |
|---|---|---|
| `CoverView` | 真图 / 渐变兜底 / 等高线 / 压字 scrim | `contentMode: fill`，`cornerRadius` 由外部给 |
| `ContourBackdrop` | `Canvas` 画等高线 | 线宽 1，透明度 0.10–0.20，随尺寸重绘 |
| `SurfaceCard` | 纯色卡 + 阴影 + 发丝边 | 圆角 22，内边距 18 |
| `HeroTripCard` | 首页「下一趟」 | 高 220，圆角 28，底部信息叠在 scrim 上 |
| `TripRowCard` | 列表行程卡 | 左 76×76 缩略图 + 右信息，高约 112 |
| `ProgressRing` | 环形进度 | 直径 44 / 72，线宽 5 / 7，圆头 |
| `ProgressBar` | 细进度条 | 高 6，胶囊，渐变填充 |
| `StatTile` | 三格统计 | 大数字 24 rounded + eyebrow 标签 |
| `Chip` / `ChipRail` | 筛选胶囊 | 高 34，选中 = 渐变填充白字 |
| `DayRail` | 天切换轨道 | 宽 62，选中渐变，待规划虚线边 |
| `TimelineStopRow` | 规划时间轴行 | 左轨 26pt：序号点 + 渐变连线 |
| `CategorySquircle` | 分类图标底 | 38×38，圆角 12，浅色底 + 同色系符号 |
| `AmountText` | 金额 | rounded + `monospacedDigit` + `numericText` 过渡 |
| `AvatarStack` | 同行人头像叠 | 直径 26，描边 2pt 卡片色，最多 3 + `+N` |
| `SectionHeader` | eyebrow + 标题 + 右侧动作 | — |
| `EmptyState` | 等高线插画 + 标题 + 说明 + 主按钮 | 不用灰色小图标 |
| `GlassIconButton` | 玻璃圆形图标按钮 | 44×44，命中区 ≥ 44 |
| `StatusPill` | 状态（圆点 + 文字） | 软底，不靠颜色单独表意（带文字） |
| `GlassBar` | 底部快加条（准备页） | 玻璃 + 输入框 + 发送钮 |

---

## 4. 各模块布局

> 统一约定：页面左右边距 20；状态栏下第一个元素是「eyebrow 小标签 + 宋体大标题」或直接 Hero；底部 tab bar 为系统原生（悬浮胶囊），内容底部留 96 安全距离。

### 4.1 登录

```
[等高线 + 晨雾渐变全屏背景，左上有灯塔光晕]
        [AppMark 68×68 玻璃圆角方块 + 柔光]
              山外山  (宋体 34)
        把一趟旅行，收进一个工作台  (caption)
  ┌──────────────────────────────────┐
  │ 服务器地址  [ https://…        ] │  玻璃卡片
  │ ● 连接正常 · 已记住这台设备      │
  │ [      进入山外山（渐变胶囊）    ] │
  └──────────────────────────────────┘
        先看看离线示例 · 没有账号？
```

- 背景不用纯色：`paperWash` + 等高线 + 顶部品牌径向光。
- 输入框：`cardAlt` 底、圆角 14、无边框；聚焦时外圈 `brand` 1.5pt。
- 「测试连接」结果用 **圆点 + 文案**（绿/橙/红），不用整条横幅。
- iPad：左右分栏——左 55% 品牌面板（渐变 + 等高线 + 灯塔），右 45% 表单。

### 4.2 行程列表（首页）

```
山外山 · 旅行工作台        (eyebrow)
我的行程            [＋]  (宋体 30 / 玻璃圆钮)

┌─ 下一趟 Hero 220 ─────────────────┐
│ 封面 / 渐变 + 等高线 + scrim       │
│ [计划中]               [还有 12 天]│  玻璃胶囊
│ 日本 · 东京大阪      (宋体 26 白)  │
│ 5.12 – 5.18 · 7 天               │
│ ◯42%  已花 ¥3,240 / ¥8,000   ◎◎◎ │  进度环 + 头像叠
└──────────────────────────────────┘

[全部 5] [进行中 1] [计划中 2] [已结束 2]   (ChipRail)

┌──────────────────────────────────┐
│ ┌────┐ 瑞士 · 湖光山色    [计划中]│
│ │封面│ 苏黎世 / 因特拉肯         │
│ │76² │ 9.28 – 10.6 · 9 天       │
│ └────┘ 9天 · 6/12 地点 · ¥1,280  │
│        ▓▓▓▓▓▓░░░░░░ 36%          │
└──────────────────────────────────┘
（其余卡片同款，间距 12）
```

- 排序保持 `model.trips`（进行中 / 最近待出发在前），第一张满足「进行中或计划中」的做 Hero，其余进列表；**已结束的不做 Hero**。
- 无行程：`EmptyState` —— 等高线山形插画 + 「第一趟，从哪儿开始？」+ 渐变按钮「新建行程」。
- 下拉刷新保留系统 `.refreshable`；同步状态从工具栏左上的玻璃胶囊改为「标题下一行的小圆点 + 文案」，不抢视线。
- iPad：左栏就是这份列表（去掉 Hero，全部用 `TripRowCard`，列宽 320–380），右栏详情。

### 4.3 行程详情

```
┌─ 封面 Hero 260（含返回 / 更多 玻璃圆钮）──┐
│  [计划中]                                 │
│  日本 · 东京大阪   (宋体 26)              │
│  5.12 – 5.18 · 7 天 · 还有 12 天          │
└──────────────────────────────────────────┘
┌────────┐┌────────┐┌────────┐
│  4/9   ││ ¥3,240 ││  12    │  StatTile ×3
│ 已排地点││  已花   ││ 账单   │
└────────┘└────────┘└────────┘

┌─ 预算 ─────────────────────────┐
│  ◯ 41%    已花 ¥3,240           │
│           剩余 ¥4,760 · 日均 ¥463│
└────────────────────────────────┘

┌─ 结算 ─────────────────────────┐
│ 林深  →  苏晚            ¥320   │
│ 苏晚  →  陈屿            ¥180   │
│ 人均 ¥648 · 5 人分摊            │
└────────────────────────────────┘

[行程单] [路线] [编辑]   (玻璃胶囊 ×3，横排)

┌─ 同行人 ───────────────────────┐
│ (林)林深   (苏)苏晚   (陈)陈屿   │
│ 仅同行 / 已退出 / 分组色标        │
└────────────────────────────────┘
```

- 封面可折叠：上滑后缩成 88pt 的导航栏标题（`GeometryReader` 驱动，只动 `scale/opacity`）。
- 「更多」菜单保留三项（行程单 / 编辑 / 删除），图标不变。
- 超支时预算卡进度环变 `gradWarm`，文案「已超支 ¥320」用 `red`。

### 4.4 规划（时间轴）

```
规划                    [编辑] [＋]
[日本·东京大阪] [西安·古城四日] …    (范围 ChipRail)

[D1 5.12 3] [D2 5.13 4] [D3 5.14 2] … [待规划 2]   (DayRail)

第 1 天 · 5.12 周一              3 个   (宋体 20 + 计数)
 ●─┐ 1  浅草寺                          ¥50
 │ │    台东区 · 雷门 → 仲见世
 │ └─┐ 2  东京晴空塔
 │   │    墨田区 · 待定位 ⚠
 │   └─┐ 3  秋叶原
 │     │    千代田区
 ⋮
[＋ 加一个地点]  (虚线边行)
```

- 行结构：左轨 26pt（序号圆点 26pt + 2pt 渐变连线，颜色 = 当天色），右内容（名字 headline、副行 caption、门票 chip、待定位用橙色「待定位」文字 + 图标，**不只靠颜色**）。
- 序号圆点用当天色实心 + 白描边；「待规划」用虚线描边圆点。
- 手势保持：点击编辑、左滑删除、编辑模式拖拽排序（当天内）。跨天拖动仍不做（改天在编辑页 Picker）。
- 地图入口：工具栏左侧玻璃圆钮（宽屏时隐藏，因为右栏常驻地图）。
- iPad：左 400 列表 + 右地图（现有两栏结构，换皮即可）。

### 4.5 路线地图

- 全屏 `Map`，底部玻璃图例卡（圆角 24，内边距 16）：
  - 第一行：`N 个点` + `驾车 12.3 km · 约 25 分钟` + 右侧分段控件「驾车 / 直线」。
  - 第二行：状态说明（正在计算 / 部分路段用直线代替 / 已触发限速），左侧 `ProgressView` 小号。
  - 第三行：天色彩点横排。
- 标记：当天色实心圆 28pt + 白描边 2 + 序号白字 + 阴影；选中放大到 34 并显示玻璃气泡（站名）。
- 线：驾车实线 4.5pt，兜底虚线 3pt `[7,6]`；线色 = 当天色。
- 顶部不设导航栏，左上角一个玻璃「完成」圆钮；下拉不关闭（地图要拖）。

### 4.6 记账

```
记账                  [⇄]  [＋]

[全部] [日本·东京大阪] [瑞士…]   (ChipRail)

┌─ 合计 ─────────────────────────┐
│ 合计支出                        │
│ ¥3,240.50   (rounded 34)       │
│ ▓▓▓▓▓▓▓▓▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒     │  分类堆叠条
│ ● 交通 38%  ● 住宿 26%  ● 餐饮… │
└────────────────────────────────┘

5月12日 · 周一                 ¥320
┌────────────────────────────────┐
│ [✈] 新干线 东京→京都     ¥280  │
│     林深垫付 · 交通            │
├────────────────────────────────┤
│ [🍜] 拉面              ¥40     │
│     苏晚垫付 · 餐饮            │
└────────────────────────────────┘
```

- 分类图标：`CategorySquircle`（浅色底 = 分类色 12% + 符号用分类色）；金额右对齐 `AmountText`。
- 日期分组头吸顶（`Section` header + `.textCase(nil)`），右侧当天小计。
- 记一笔 sheet：`.presentationDetents([.large])`；顶部大金额（rounded 40）+ 分类 4 列网格（选中 = 外圈 2pt 分类色 + 浅底）+ 标题 / 日期 / 付款人 / 分摊人 + 底部渐变「保存」。
- 结算 sheet：保持现有转账列表，换 `SurfaceCard` + 头像；顶部加一行「3 笔转账 · 人均 ¥648」。
- 空态：「这一趟还没有账单」+ 等高线 + 「记第一笔」。

### 4.7 准备

```
准备
┌─ 打包进度 ─────────────────────┐
│  ◯ 18/26    已打包 18 件        │
│             还差 8 件 · 衣物最多 │
└────────────────────────────────┘

证件与文件                2/4
┌────────────────────────────────┐
│ ◉ 护照                          │
│ ○ 身份证                        │
│ ○ 签证                          │
└────────────────────────────────┘

衣物                      6/8
┌────────────────────────────────┐
│ ◉ 冲锋衣   ○ 速干衣  …          │
└────────────────────────────────┘

[ ＋ 添加物品…            (发送) ]  玻璃快加条（贴在 tab bar 上方）
```

- 勾选：`○` 空心圆 → `◉` 渐变实心 + 白勾，文字划线变 `muted`，行高不变（不跳）。
- 分类头：eyebrow + 计数，右侧细进度条。
- 快加条用 `.safeAreaInset(edge: .bottom)`，键盘弹出自动上移。

### 4.8 我的

```
我的
┌────────────────────────────────┐
│  (林)  林深                    │
│        家庭共享空间 · 已同步 ●  │
└────────────────────────────────┘
┌─ 同步 ─────────────────────────┐
│ 状态      已同步 (绿)           │
│ 版本      rev 128              │
│ 上次同步  12月17日 15:20        │
│ [ 立即同步 ]  (玻璃胶囊)        │
└────────────────────────────────┘
┌─ 开发 ─────────────────────────┐
│ 设计画廊                     ›  │
└────────────────────────────────┘
┌────────────────────────────────┐
│ 退出登录 (red)                  │
└────────────────────────────────┘
```

- 头像：渐变环 + 首字；空间类型用胶囊标签。
- 同步异常（离线 / 待同步 / 过期）在头像行右侧直接给圆点 + 文案，卡片内再给解释与操作。

### 4.9 行程单导出

- 预览区：720pt 纸面等比缩到容器宽，外圈 `hero` 阴影 + 圆角 12，像一张真的纸。
- 开关卡：`SurfaceCard` 内一行 Toggle + 两行说明（对外版 / 内部版）。
- 底部分享条：玻璃 + 渐变胶囊按钮「分享 / 存到相册」。
- 纸张内部（`TripSheetPage`）已写死浅色，改版只调字阶与留白，不改内容与两版口径。

### 4.10 iPad

| 页 | 布局 |
|---|---|
| 行程 | `NavigationSplitView`：左列表（去 Hero，全用 `TripRowCard`）+ 右详情（含封面 Hero） |
| 规划 | 左 400 时间轴 + 右常驻地图 |
| 记账 | 左流水 + 右「合计 / 分类占比 / 结算入口」宽屏卡（可选，第二期） |
| 准备 / 我的 / 登录 | 单列但限宽 640 居中；登录走左右分栏 |
| 行程单 | sheet 预览限宽 520 |

---

## 5. 无障碍与自适应（改版必须同时满足）

- **Dynamic Type**：全部文本样式 + `Font.custom(_, size:, relativeTo:)`；图形尺寸用 `@ScaledMetric`；AX 档位下 Hero 卡文字改用 `ViewThatFits` 竖排。
- **对比度**：封面白字一律压在 `gradScrim` 上（底 0.74）；浅色 `orange` 文字用 `#D97706` 而不是 `#E8963C`；分类浅底 + 深色符号 ≥ 4.5:1。
- **不只靠颜色**：状态有文字；待定位有图标 + 文字；直线有虚线样式；超支有文案。
- **VoiceOver**：装饰（等高线、色点、阴影）`accessibilityHidden(true)`；卡片合成一句（`accessibilityElement(children: .combine)` + 自定义 label）；进度环给 `accessibilityValue("41%")`。
- **Reduce Motion**：关掉缩放/弹簧，只保留透明度过渡。
- **命中区**：所有图标按钮 ≥ 44×44；DayRail 胶囊高 ≥ 44。
- **深色模式**：不用纯黑，卡片比底亮一档，封面 scrim 更深一档。

---

## 6. Swift / UIKit 最佳实践

### 6.1 分层与目录（保持现有骨架，只加不加乱）

```
App/
├─ Design/           # 只放 token 与纯样式
│  ├─ Theme.swift        # 颜色 / 字阶 / 间距 / 圆角 / 阴影 / 渐变 / 动效
│  └─ Components/        # CoverView、SurfaceCard、ProgressRing、Chip…
├─ GlassKit/         # 玻璃层（iOS 26 / iOS 18 降级）
├─ Features/<模块>/  # Screen / Sections / Sheets，一屏一文件，≤ 300 行
├─ Net/              # APIClient / AppModel / Mutations
└─ Support/          # 日期、格式化、ImageCache
TravelKit/           # 纯逻辑、无 SwiftUI、可单测
```

规则：
1. View 不直接碰 `AnyJSON`；需要新派生值就加到 `TravelKit` 并写单测。
2. 一屏拆 `Screen` + 私有 `Section` 子视图 + 私有 `@ViewBuilder func row(...)`；`TripsView`（483 行）与 `SpotsView`（402 行）改版时顺势拆到 ≤ 300 行。
3. 颜色/字号/间距**只从 `Theme` 取**，组件里不写字面量（封面兜底渐变的 8 组色除外，放 `Theme.Cover.pairs`）。
4. 设计 token 与组件分离：改视觉只动 `Theme` + `Components`，不碰 Feature。

### 6.2 Swift 语言与并发

- **值类型优先**：`TripView` / `SpotView` / `BillView` / `DayStats` 全是 struct；UI 状态用 `@State`，业务状态只在 `AppModel`。
- **`@Observable` + `@MainActor`**：`AppModel`、`DrivingRoutes` 已如此；新加的 `ImageCache` 用 `actor`（非 MainActor，避免解码阻塞主线程）。
- **Swift 6 严格并发**：`project.yml` 加 `SWIFT_STRICT_CONCURRENCY: complete`；App target 可开 `SWIFT_DEFAULT_ACTOR_ISOLATION: MainActor`（Xcode 16+），`TravelKit` 保持 `nonisolated` + 模型 `Sendable`。
- **结构化并发**：独立请求用 `async let` / `withTaskGroup`；UI 生命周期绑 `.task`（自动取消）；`Task { }` 里必须 `[weak self]` 或先 `guard let self`。
- **错误处理**：网络层用类型化 `APIError`；UI 层**降级不弹窗**（驾车路径退回直线、图片退回兜底）；只在用户主动操作失败时给提示。
- **依赖注入**：`AppModel` 通过 `.environment` 注入；需要替换的（时钟、网络、缓存）走协议 + 默认实现，测试注入假实现。
- **格式化**：金额走 `Money`（`TravelKit`），日期走 `FormatStyle`；**不要**在 `body` 里 new `DateFormatter`/`NumberFormatter`（每帧重建，滚动会卡）。
- **命名**：类型 `UpperCamel`，方法/属性 `lowerCamel`，布尔用 `is/has/should`；不缩写（`vc`、`mgr` 一律不用）。

### 6.3 SwiftUI 视图层

- **身份稳定**：`ForEach` 用稳定 `id`（`trip.id` / `spot.id`），禁止 `id: \.offset` 做可增删列表（`settlement.transfers` 这种只读短列表可以）。
- **拆分与惰性**：长列表 `LazyVStack` / `List`；重子视图抽成 `Equatable` 的独立 `View`，避免父视图一改全量重算。
- **body 要纯**：不做排序/过滤/求和的重复计算——派生值放 `AppModel` 或 `TravelKit`，用 `@State` 缓存或 `let` 提前算一次。
- **动画局部化**：用 `.animation(_:value:)` 绑到具体值，不用全局 `withAnimation` 包整块；只动 `transform` / `opacity`；`matchedGeometryEffect` 只用在选中态。
- **布局**：`GeometryReader` 只放在叶子；优先 `frame(maxWidth:)` + `Spacer`；iPad 用 `horizontalSizeClass` 分支，不写死屏宽。
- **状态归属**：`@State` 私有；父子传值用 `let`；双向用 `@Binding`；可观察模型用 `@Environment(Type.self)` / `@Bindable`。
- **导航**：value-based `NavigationLink(value:)` + `navigationDestination(for:)`；`NavigationSplitView` 只在 regular；sheet 用 `sheet(item:)` 避免布尔 + 可选双状态。
- **图片**：`AsyncImage` 或自写 `CachedAsyncImage`（`actor ImageCache` + `URLCache`）；列表缩略图用 `byPreparingThumbnail(ofSize:)` 降采样；封面容器固定尺寸 + `.clipped()`，防止布局抖动。
- **地图**：`Map` 内元素数量可控（≤ 60 个 annotation）；大量点位用 `MKMapView` 聚类（见 6.4）。
- **可测试的样式**：`Theme` 是纯静态值，`CoverView` 的 hash 与色对选择抽成 `TravelKit` 函数（`CoverPalette.index(for:)`）以便单测。
- **Preview / 设计画廊**：`DesignGalleryView` 升级为 v2 组件画廊，能切浅色/深色与 Dynamic Type 档位，取代零散 `#Preview`。

### 6.4 UIKit：哪里用、怎么用才不砸招牌

主栈是 SwiftUI，UIKit 只在 SwiftUI 覆盖不到或做不好的地方出现：

| 场景 | 方案 |
|---|---|
| 分享面板 | `ShareLink`（内部就是 `UIActivityViewController`），不自己包 |
| 图片降采样 / 缓存 | `CGImageSourceCreateThumbnailAtIndex`（ImageIO）或 `UIGraphicsImageRenderer` |
| 大量标注点聚类 | `MKMapView` + `MKClusterAnnotation`，用 `UIViewRepresentable` 包 |
| 自定义金额键盘 | `UIInputView` 或纯 SwiftUI 数字键盘（优先后者） |
| 精细触感 | `UIImpactFeedbackGenerator` / `UINotificationFeedbackGenerator`（或 SwiftUI `.sensoryFeedback`） |

**UIKit 最佳实践清单**（以后真用到时照这个来）：

1. **布局**：SnapKit 约束只写一次，`translatesAutoresizingMaskIntoConstraints = false`；优先 `layoutMarginsGuide` / `safeAreaLayoutGuide`；不写死宽高，用内容 hugging / compression resistance。
2. **列表**：`UICollectionView` + `DiffableDataSource` + `CompositionalLayout`；cell 必须 `prepareForReuse` 重置状态；`prefetchItemsAt` 预取图片；self-sizing 用 `.estimated`。
3. **Dynamic Type**：`UIFontMetrics(forTextStyle:).scaledFont(for:)`；`adjustsFontForContentSizeCategory = true`；`UILabel.numberOfLines = 0`。
4. **颜色**：Asset Catalog 动态色或 `UIColor { trait in ... }`；不用固定 RGB；深色模式切换用 `registerForTraitChanges`（iOS 17+）而不是 `traitCollectionDidChange`。
5. **生命周期**：`viewDidLoad` 只搭骨架；`viewWillAppear` 刷新数据；`deinit` 移除通知/KVO；闭包捕获 `[weak self]`。
6. **动画**：`UIView.animate(withDuration:delay:options:animations:completion:)` 只动 `transform` / `alpha`；`CASpringAnimation` 做弹簧；尊重 `UIAccessibility.isReduceMotionEnabled`。
7. **无障碍**：`isAccessibilityElement`、`accessibilityLabel/Value/Traits`、`accessibilityElements` 排序；图标按钮 44×44 命中区；`UIAccessibility.post` 播报变更。
8. **导航**：不覆盖系统边缘返回手势；`hidesBottomBarWhenPushed` 按需；`modalPresentationStyle` 显式声明；pop 前取消未完成的网络任务。
9. **SF Symbols**：用 `UIImage(systemName:withConfiguration:)` + `preferredSymbolConfigurationForImage`，让符号跟随字重与字号。
10. **内存**：图片缓存用 `NSCache` + 磁盘 LRU；`viewDidDisappear` 释放大图；Instrument 里看 Leaks 与 Allocations。

**决策表**

| 需求 | 选 SwiftUI | 选 UIKit |
|---|---|---|
| 常规页面、列表、表单、卡片 | ✅ | |
| 地图标注聚类、超大集合视图 | | ✅ |
| 精细手势 / 自定义输入视图 | | ✅（`UIViewRepresentable`） |
| 离屏渲染出图 | ✅ `ImageRenderer` | 备选 `UIGraphicsImageRenderer` |
| 已有 UIKit 组件要复用 | 包 `UIViewRepresentable` | 保留 |

### 6.5 数据 / 网络层（定型，不动）

- 整份 payload PUT + `rev` 乐观锁；409 → `PayloadMerge` 后重推一次；`Snapshot` 同时存 `payload` 与 `base`；先推再拉；401 不踢出已缓存空间。
- 地点挂在 `trip.spots`，`day = 0` 待规划，数组顺序即当天顺序，同行程按 `name` 去重。
- 新视觉**只读**这些字段：`trip.cover`、`trip.budget`、`trip.status`、`spot.photo/cover/price/lat/lng`、`bill.*`、`packing.*`；派生数字（倒计时、日均、百分比）都在 View 层用已有数据算，不写回。

### 6.6 质量

- 单测（Windows 可跑）：`TravelKit` 现有 24 条 + 新增 `CoverPaletteTests`（hash 稳定、同输入同色对、空名不崩）、`SheetMetricsTests`（倒计时/日均/百分比边界）。
- 视觉验收：设计画廊 + 真机浅/深色 + Dynamic Type 最小/最大档 + iPad 横竖屏各一遍。
- 构建：Codemagic 云构建；`SWIFT_STRICT_CONCURRENCY` 开完先清警告再合。
- 性能基线：冷启动到可交互 < 1.2s（已有本地快照）；列表滚动 60fps；封面图内存 ≤ 30MB。

---

## 7. 落地顺序（每步都能单独构建验收）

| 步 | 内容 | 验收 |
|---|---|---|
| **S1** | `Theme` v2 token + `Components/` 基础件 + 设计画廊改版 | 画廊里浅/深色、各组件齐活；现有页面不变（只换 token） |
| **S2** | 行程列表（Hero + ChipRail + TripRowCard）+ 空态 | 首页「眼前一亮」第一眼 |
| **S3** | 行程详情（封面 Hero + StatTile + 预算环 + 结算卡） | 超支/无预算/无账单三种状态 |
| **S4** | 规划时间轴 + 地图图例玻璃卡 + 记一笔/结算 sheet | 拖拽/左滑/加地点/地图切换都正常 |
| **S5** | 准备 + 我的 + 登录 + 行程单预览换皮 | 深浅色 + Dynamic Type 走查 |
| **S6** | iPad 分栏细节 + 无障碍补漏 + 性能收尾 | 真机横竖屏 + VoiceOver 走一遍 |

---

## 8. 与网页版的不变量（改版期间一条都不许破）

| 不变量 | 原因 |
|---|---|
| payload 键名与嵌套结构 | 两端读写同一份 `db`，多写一个字段就可能被网页版原样存回去或丢掉 |
| 9 个集合与 `PayloadDocument` 结构保证 | 已有单测与合并逻辑依赖它 |
| `rev` 乐观锁 + 409 合并语义 | 换皮不影响同步 |
| `day = 0` / 数组顺序 / `name` 去重 | 规划页排序与两端一致性 |
| 结算算法与币种口径 | 钱不能因为好看而算错 |
| `spot.notes`、`trip.wx`、`bill.__masked` 等透传字段 | 无损 JSON 树的意义 |
| 行程单「对外版 / 内部版」口径 | 发给同行者的单子不能带自家账目 |
| 生成的封面占位**不写回** payload | 只影响本机显示 |

---

*视觉稿：`docs/design-v2.html`。文档与稿子都只是方案；确认后按第 7 节 S1→S6 改代码。*
