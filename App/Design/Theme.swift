import SwiftUI

/* ============================================================
 * Theme —— 设计 token
 *
 * 色值直接沿用网页版 site/css/style.css 的 CSS 变量，
 * 这样同一趟行程在网页和手机上看起来是同一个东西，
 * 而不是「两个产品用了相似的颜色」。
 * ============================================================ */
enum Theme {

  /* ---------- 品牌色 ---------- */
  static let accent = Color(hex: 0x245BD0)
  static let accentFill = Color(hex: 0x2F6FED)
  static let accentSoft = adaptive(0xE9F0FF, 0x16233B)

  /* ---------- 表面 ---------- */
  static let canvas = adaptive(0xEEF2F8, 0x0B0D11)
  static let card = adaptive(0xFFFFFF, 0x15181E)
  static let cardAlt = adaptive(0xF7FAFE, 0x1B1F27)
  static let hover = adaptive(0xF2F5FA, 0x232833)
  static let line = adaptive(0xE8EDF6, 0x252A34)

  /* ---------- 文字 ---------- */
  static let ink = adaptive(0x16233B, 0xF1F4F9)
  static let muted = adaptive(0x6E7C92, 0x9AA6B8)
  static let faint = adaptive(0xA3AFC1, 0x6C7788)

  /* ---------- 语义色 ---------- */
  static let green = Color(hex: 0x22B573)
  static let greenSoft = adaptive(0xE7F9F0, 0x11342A)
  static let teal = Color(hex: 0x22C1A5)
  static let orange = Color(hex: 0xE7821C)
  static let orangeSoft = adaptive(0xFFF5E6, 0x3A2A14)
  static let red = Color(hex: 0xEF5350)
  static let redSoft = adaptive(0xFFF1F0, 0x3A1F1E)
  static let purple = Color(hex: 0x8B5CF6)
  static let pink = Color(hex: 0xEC6F9C)

  /* ---------- 圆角 ---------- */
  enum Radius {
    static let sm: CGFloat = 10
    static let md: CGFloat = 14
    static let lg: CGFloat = 18
    static let xl: CGFloat = 24
    static let card: CGFloat = 20
  }

  /* ---------- 间距 ---------- */
  enum Space {
    static let page: CGFloat = 20
    static let card: CGFloat = 16
    static let tight: CGFloat = 8
    static let section: CGFloat = 24
  }

  /* ---------- 字阶（跟随 Dynamic Type） ---------- */
  enum Font {
    /* 一律用**文本样式**而不是固定字号：固定 size 的系统字体不跟「文字大小」
       设置走，用户把字调大 App 里一行都不变 —— 那等于没做无障碍。
       这些样式在默认档位上正好是原来那几号字（title2 22 / headline 17 /
       subheadline 15 / footnote 13 / caption2 11），默认观感不变，
       调大才跟着放大。 */
    static let bigTitle = SwiftUI.Font.title.weight(.bold)
    static let title = SwiftUI.Font.title2.weight(.semibold)
    static let headline = SwiftUI.Font.headline
    static let body = SwiftUI.Font.subheadline
    static let caption = SwiftUI.Font.footnote
    static let tiny = SwiftUI.Font.caption2.weight(.medium)
    static let mono = SwiftUI.Font.system(.subheadline, design: .rounded).weight(.medium)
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
