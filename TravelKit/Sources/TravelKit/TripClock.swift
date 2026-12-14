import Foundation

/* ============================================================
 * TripClock —— 日期只当「年-月-日」字符串处理
 *
 * 行程的天数、第几天、跨年分隔都基于字符串比较，
 * 不引入时区歧义：网页版也是 `"2026-12-05" > trip.start` 这种写法。
 * ============================================================ */
public enum TripClock {
  private static let utcCalendar: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC") ?? TimeZone(secondsFromGMT: 0)!
    c.locale = Locale(identifier: "en_US_POSIX")
    return c
  }()

  /// "yyyy-MM-dd" -> Date（UTC 零点）
  public static func parse(_ text: String) -> Date? {
    let head = String(text.prefix(10))
    let parts = head.split(separator: "-")
    guard parts.count == 3,
          let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]),
          (1...12).contains(m), (1...31).contains(d) else { return nil }
    var comps = DateComponents()
    comps.year = y
    comps.month = m
    comps.day = d
    return utcCalendar.date(from: comps)
  }

  /// 含首尾两天的天数；任一为空返回 0
  public static func days(start: String, end: String) -> Int {
    guard let a = parse(start), let b = parse(end) else { return 0 }
    let diff = utcCalendar.dateComponents([.day], from: a, to: b).day ?? 0
    return diff >= 0 ? diff + 1 : 0
  }

  /// 某天是行程的第几天（1 起）；不在区间内返回 nil
  public static func dayIndex(start: String, end: String, date: String) -> Int? {
    guard let a = parse(start), let d = parse(date) else { return nil }
    let diff = utcCalendar.dateComponents([.day], from: a, to: d).day ?? -1
    let total = days(start: start, end: end)
    guard diff >= 0, total > 0, diff < total else { return nil }
    return diff + 1
  }

  /// 按本地时区取「今天」，用于判断行程状态
  public static func todayString(_ now: Date = Date()) -> String {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone.current
    let c = cal.dateComponents([.year, .month, .day], from: now)
    return String(format: "%04d-%02d-%02d", c.year ?? 1970, c.month ?? 1, c.day ?? 1)
  }

  /// 明天 / 后天的字符串，做加一天用（不依赖 Date 运算）
  public static func addingDays(_ days: Int, to text: String) -> String? {
    guard let d = parse(text) else { return nil }
    guard let shifted = utcCalendar.date(byAdding: .day, value: days, to: d) else { return nil }
    let c = utcCalendar.dateComponents([.year, .month, .day], from: shifted)
    return String(format: "%04d-%02d-%02d", c.year ?? 1970, c.month ?? 1, c.day ?? 1)
  }
}
