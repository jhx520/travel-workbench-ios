import Foundation

/* ============================================================
 * AppDate —— DatePicker 与 "yyyy-MM-dd" 字符串之间的桥
 *
 * 注意时区：TravelKit 的 TripClock 用 UTC 做「天差」计算（避免夏令时干扰），
 * 但 DatePicker 给出的 Date 是本地零点。如果用 UTC 去格式化，晚上 8 点选的日子
 * 会被写成前一天。所以这里一律用本地时区，两边各管一段：
 *   · 界面上选日期 / 显示日期  → AppDate（本地）
 *   · 算「第几天」「一共几天」 → TripClock（UTC）
 * ============================================================ */
enum AppDate {
  private static let formatter: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = TimeZone.current
    f.dateFormat = "yyyy-MM-dd"
    return f
  }()

  private static let display: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "zh_CN")
    f.timeZone = TimeZone.current
    f.dateFormat = "M月d日"
    return f
  }()

  static func text(_ date: Date) -> String {
    formatter.string(from: date)
  }

  static func date(_ text: String) -> Date? {
    guard text.count >= 10 else { return nil }
    return formatter.date(from: String(text.prefix(10)))
  }

  /// "2026-12-01" -> "12月1日"
  static func display(_ text: String) -> String {
    guard let d = date(text) else { return text }
    return display.string(from: d)
  }

  /// 今天的本地零点
  static var today: Date {
    Calendar.current.startOfDay(for: Date())
  }

  static func days(_ from: Date, _ to: Date) -> Int {
    let cal = Calendar.current
    let a = cal.startOfDay(for: from)
    let b = cal.startOfDay(for: to)
    return (cal.dateComponents([.day], from: a, to: b).day ?? 0) + 1
  }
}
