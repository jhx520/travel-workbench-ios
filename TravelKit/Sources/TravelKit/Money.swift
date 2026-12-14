import Foundation

/* ============================================================
 * 金额格式化
 *
 * 内部一律用「分」的整数运算；只有展示时才换回元。
 * 结算表里出现 ¥1,862.02 这种带分的数字是正常的 —— 余数分给前几个人，
 * 保证 Σ支付 = Σ应付，永远对得上。
 * ============================================================ */
public enum Money {
  public static func yuan(cents: Int, symbol: String = "¥") -> String {
    let negative = cents < 0
    let abs = Swift.abs(cents)
    let whole = abs / 100
    let frac = abs % 100
    let wholeText = grouped(whole)
    let sign = negative ? "-" : ""
    return "\(sign)\(symbol)\(wholeText).\(String(format: "%02d", frac))"
  }

  /// 不带小数（预算、总额概览用）
  public static func yuanShort(cents: Int, symbol: String = "¥") -> String {
    let negative = cents < 0
    let abs = Swift.abs(cents)
    let whole = Int((Double(abs) / 100).rounded())
    return "\(negative ? "-" : "")\(symbol)\(grouped(whole))"
  }

  public static func grouped(_ value: Int) -> String {
    let digits = String(value)
    guard digits.count > 3 else { return digits }
    var out = ""
    var count = 0
    for ch in digits.reversed() {
      if count == 3 {
        out.append(",")
        count = 0
      }
      out.append(ch)
      count += 1
    }
    return String(out.reversed())
  }

  public static func double(fromCents cents: Int) -> Double {
    Double(cents) / 100.0
  }
}
