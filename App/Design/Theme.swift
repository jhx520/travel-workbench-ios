import SwiftUI
import TravelKit

/* ============================================================
 * Theme v2「山径手账」—— 设计 token
 *
 * 三个母题：等高线 / 晨雾渐变 / 暖纸底。
 * 旧 token 名（accent、canvas、hover、tiny、bigTitle…）保留为别名，
 * 这样改造是逐屏进行的，不会因为换 token 把还没改到的页面打崩。
 * ============================================================ */
enum Theme {

  /* ---------- 表面 ---------- */
  static let paper = adaptive(0xF7F6F2, 0x0A0E14)
  static let card = adaptive(0xFFFFFF, 0x141A23)
  static let cardAlt = adaptive(0xFBFAF7, 0x1A212C)
  static let line = adaptive(0xE8E5DB, 0x232C39)

  /* ---------- 文字 ---------- */
  static let ink = adaptive(0x101B2D, 0xEDF1F7)
  static let ink2 = adaptive(0x3C4A5F, 0xC2CBD8)
  static let muted = adaptive(0x6C7A8E, 0x8D99AB)
  static let faint = adaptive(0xA0A9B8, 0x66717F)

  /* ---------- 品牌 / 语义 ---------- */
  static let brand = adaptive(0x2F6FED, 0x5B8DEF)
  static let brandDeep = adaptive(0x1B49B8, 0x2F6FED)
  static let brandFill = Color(hex: 0x2F6FED)
  static let brandSoft = adaptive(0xE9F0FF, 0x16233B)

  static let teal = Color(hex: 0x17B8A6)
  static let green = adaptive(0x17A673, 0x2BC48A)
  static let greenSoft = adaptive(0xE7F6EF, 0x123227)
  static let amber = adaptive(0xE8963C, 0xF0A94E)
  static let orange = adaptive(0xD97706, 0xF0A94E)
  static let orangeSoft = adaptive(0xFFF3E2, 0x3A2A14)
  static let red = adaptive(0xE5484D, 0xF2686C)
  static let redSoft = adaptive(0xFFF1F0, 0x3A1F1E)
  static let violet = Color(hex: 0x7C5CFC)
  static let rose = Color(hex: 0xE8608F)

  /* ---------- 旧名兼容（逐屏改造期间保留） ---------- */
  static let canvas = paper
  static let hover = adaptive(0xF1EFE9, 0x222B38)
  static let accent = brandDeep
  static let accentFill = brandFill
  static let accentSoft = brandSoft
  static let purple = violet
  static let pink = rose

  /* ---------- 圆角 ---------- */
  enum Radius {
    static let sm: CGFloat = 10
    static let md: CGFloat = 14
    static let lg: CGFloat = 18
    static let xl: CGFloat = 24
    static let card: CGFloat = 22
    static let hero: CGFloat = 28
  }

  /* ---------- 间距（4pt 网格） ---------- */
  enum Space {
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let page: CGFloat = 20
    static let xl: CGFloat = 24
    static let section: CGFloat = 28
    static let card: CGFloat = 18
    static let tight: CGFloat = 8
  }

  /* ---------- 字阶（全部跟随 Dynamic Type） ---------- */
  enum Font {
    /// 宋体 Display：页面大标题 / Hero 行程名。缺字体会自动回退系统字体
    static let displayXL = SwiftUI.Font.custom("STSongti-SC-Bold", size: 34, relativeTo: .largeTitle)
    static let display = SwiftUI.Font.custom("STSongti-SC-Bold", size: 30, relativeTo: .largeTitle)
    static let displayHero = SwiftUI.Font.custom("STSongti-SC-Bold", size: 26, relativeTo: .title)
    static let displayS = SwiftUI.Font.custom("STSongti-SC-Bold", size: 22, relativeTo: .title2)
    /// 旧名兼容
    static let bigTitle = display

    static let title = SwiftUI.Font.title3.weight(.semibold)
    static let headline = SwiftUI.Font.headline
    static let body = SwiftUI.Font.subheadline
    static let caption = SwiftUI.Font.footnote
    static let eyebrow = SwiftUI.Font.caption2.weight(.semibold)
    static let tiny = SwiftUI.Font.caption2.weight(.semibold)

    /// SF Rounded 等宽数字：金额 / 天数 / 计数
    static func number(_ style: SwiftUI.Font.TextStyle, weight: SwiftUI.Font.Weight = .semibold) -> SwiftUI.Font {
      SwiftUI.Font.system(style, design: .rounded, weight: weight).monospacedDigit()
    }

    /// 需要特定大字号时用（配合 @ScaledMetric 或固定展示位）
    static func number(size: CGFloat, weight: SwiftUI.Font.Weight = .semibold) -> SwiftUI.Font {
      SwiftUI.Font.system(size: size, weight: weight, design: .rounded).monospacedDigit()
    }

    static let mono = SwiftUI.Font.system(.subheadline, design: .rounded).weight(.medium).monospacedDigit()
  }

  /* ---------- 渐变 ---------- */
  static let gradBrand = LinearGradient(
    colors: [Color(hex: 0x2F6FED), Color(hex: 0x3E86F6), Color(hex: 0x17B8A6)],
    startPoint: .topLeading,
    endPoint: .bottomTrailing
  )

  static let gradWarm = LinearGradient(
    colors: [Color(hex: 0xF2994A), Color(hex: 0xE8608F)],
    startPoint: .topLeading,
    endPoint: .bottomTrailing
  )

  /// 封面压字用：底部最深
  static let gradScrim = LinearGradient(
    stops: [
      .init(color: Color(hex: 0x080F1E).opacity(0.02), location: 0),
      .init(color: Color(hex: 0x080F1E).opacity(0.18), location: 0.45),
      .init(color: Color(hex: 0x080F1E).opacity(0.74), location: 1)
    ],
    startPoint: .top,
    endPoint: .bottom
  )

  /* ---------- 封面兜底色对（8 组） ---------- */
  enum Cover {
    static let pairs: [(Color, Color)] = [
      (Color(hex: 0x5B8DEF), Color(hex: 0x22C1A5)),   // 晨雾
      (Color(hex: 0xF2994A), Color(hex: 0xE8608F)),   // 暮霞
      (Color(hex: 0x7C5CFC), Color(hex: 0x3B82F6)),   // 远山
      (Color(hex: 0x17B8A6), Color(hex: 0x2F6FED)),   // 湖光
      (Color(hex: 0xE8608F), Color(hex: 0xF2994A)),   // 花火
      (Color(hex: 0x2F6FED), Color(hex: 0x1B49B8)),   // 深海
      (Color(hex: 0x8AB4F8), Color(hex: 0xB5A8F0)),   // 云海
      (Color(hex: 0x34C759), Color(hex: 0x17B8A6))    // 林间
    ]

    /// 同名同 id 永远同一组色（与网页版 hash 公式一致）
    static func pair(for name: String, id: String = "") -> (Color, Color) {
      let i = CoverPalette.index(for: name, id: id)
      return pairs[i % pairs.count]
    }
  }

  /* ---------- 动效 ---------- */
  enum Motion {
    static let press = Animation.spring(response: 0.3, dampingFraction: 0.7)
    static let select = Animation.spring(response: 0.35, dampingFraction: 0.8)
    static let fade = Animation.easeOut(duration: 0.2)
  }

  /// 每天一个颜色（时间轴 / 地图线 / 天轨道共用）；待规划用橙色
  static func dayColor(_ day: Int) -> Color {
    if day == 0 { return orange }
    let palette: [UInt32] = [
      0x2F7FED, 0x14B8A6, 0x6366F1, 0x0EA5E9,
      0x8B5CF6, 0x0891B2, 0x7C93F0, 0x2DD4BF
    ]
    let index = ((day - 1) % palette.count + palette.count) % palette.count
    return Color(hex: palette[index])
  }

  /* ---------- 阴影档位 ---------- */
  enum Elevation {
    case none
    case card
    case hero
    case floating
  }

  /// 深浅色分别取两个色值，跟随系统
  static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
    Color(uiColor: UIColor { trait in
      UIColor(rgb: trait.userInterfaceStyle == .dark ? dark : light)
    })
  }
}

extension Color {
  init(hex: UInt32) {
    self.init(uiColor: UIColor(rgb: hex))
  }

  /// "#3b82f6" / "3b82f6" → Color。分类色来自服务端数据，格式不可控，认不出来就用灰
  init(hexString: String) {
    var s = hexString.trimmingCharacters(in: .whitespacesAndNewlines)
    if s.hasPrefix("#") { s.removeFirst() }
    if s.count == 8 { s = String(s.prefix(6)) }   // 带 alpha 的一律忽略
    guard s.count == 6, let v = UInt32(s, radix: 16) else {
      self.init(hex: 0xC3CBD8)
      return
    }
    self.init(hex: v)
  }
}

extension UIColor {
  convenience init(rgb: UInt32) {
    self.init(
      red: CGFloat((rgb >> 16) & 0xFF) / 255,
      green: CGFloat((rgb >> 8) & 0xFF) / 255,
      blue: CGFloat(rgb & 0xFF) / 255,
      alpha: 1
    )
  }
}
