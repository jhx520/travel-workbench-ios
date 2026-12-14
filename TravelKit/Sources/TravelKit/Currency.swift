import Foundation

/* ============================================================
 * Currency —— 币种表与汇率
 *
 * 逐值移植自 site/js/store.js 的 CURRENCIES / DEFAULT_RATES / rateOf() / baseCurrency()。
 *
 * 三个容易搞错的点，这里按原版保留：
 *   1. 本位币存在 settings.currency，**不是** settings.baseCurrency；
 *   2. rateOf() 在 settings.rates 缺某个币种时会退回 DEFAULT_RATES，
 *      而不是当成 1 —— 否则新记一笔外币金额会凭空变大或变小一个量级；
 *   3. 人民币恒为 1，且 ensureRates() 会把 CNY 强行写成 1。
 * ============================================================ */

public struct CurrencyInfo: Identifiable, Equatable, Sendable {
  public var code: String
  public var symbol: String
  public var name: String
  /// 输入框旁边的单位字：元 / 日元 / 美元 …
  public var unit: String
  /// 小数位：日元、韩元、越南盾、印尼盾不写小数
  public var decimals: Int

  public var id: String { code }

  public init(code: String, symbol: String, name: String, unit: String, decimals: Int) {
    self.code = code
    self.symbol = symbol
    self.name = name
    self.unit = unit
    self.decimals = decimals
  }
}

public enum Currency {

  public static let all: [CurrencyInfo] = [
    CurrencyInfo(code: "CNY", symbol: "¥", name: "人民币", unit: "元", decimals: 2),
    CurrencyInfo(code: "JPY", symbol: "JP¥", name: "日元", unit: "日元", decimals: 0),
    CurrencyInfo(code: "USD", symbol: "$", name: "美元", unit: "美元", decimals: 2),
    CurrencyInfo(code: "EUR", symbol: "€", name: "欧元", unit: "欧元", decimals: 2),
    CurrencyInfo(code: "GBP", symbol: "£", name: "英镑", unit: "英镑", decimals: 2),
    CurrencyInfo(code: "HKD", symbol: "HK$", name: "港币", unit: "港币", decimals: 2),
    CurrencyInfo(code: "THB", symbol: "฿", name: "泰铢", unit: "泰铢", decimals: 2),
    CurrencyInfo(code: "CHF", symbol: "CHF", name: "瑞士法郎", unit: "瑞郎", decimals: 2),
    CurrencyInfo(code: "SGD", symbol: "S$", name: "新加坡元", unit: "新元", decimals: 2),
    CurrencyInfo(code: "KRW", symbol: "₩", name: "韩元", unit: "韩元", decimals: 0),
    CurrencyInfo(code: "AUD", symbol: "A$", name: "澳元", unit: "澳元", decimals: 2),
    CurrencyInfo(code: "CAD", symbol: "C$", name: "加元", unit: "加元", decimals: 2),
    CurrencyInfo(code: "MYR", symbol: "RM", name: "马来西亚林吉特", unit: "林吉特", decimals: 2),
    CurrencyInfo(code: "TWD", symbol: "NT$", name: "新台币", unit: "新台币", decimals: 2),
    CurrencyInfo(code: "MOP", symbol: "MOP$", name: "澳门元", unit: "澳门元", decimals: 2),
    CurrencyInfo(code: "RUB", symbol: "₽", name: "卢布", unit: "卢布", decimals: 2),
    CurrencyInfo(code: "VND", symbol: "₫", name: "越南盾", unit: "越南盾", decimals: 0),
    CurrencyInfo(code: "PHP", symbol: "₱", name: "菲律宾比索", unit: "比索", decimals: 2),
    CurrencyInfo(code: "IDR", symbol: "Rp", name: "印尼盾", unit: "印尼盾", decimals: 0),
    CurrencyInfo(code: "AED", symbol: "AED", name: "阿联酋迪拉姆", unit: "迪拉姆", decimals: 2)
  ]

  /// 参考汇率：1 外币 = ? 人民币
  public static let defaultRates: [String: Double] = [
    "CNY": 1, "JPY": 0.047, "USD": 7.10, "EUR": 7.75, "GBP": 9.10, "HKD": 0.91,
    "THB": 0.20, "CHF": 8.05, "SGD": 5.28, "KRW": 0.0051, "AUD": 4.65, "CAD": 5.10,
    "MYR": 1.60, "TWD": 0.225, "MOP": 0.88, "RUB": 0.078, "VND": 0.00028,
    "PHP": 0.12, "IDR": 0.00044, "AED": 1.93
  ]

  public static func info(_ code: String) -> CurrencyInfo {
    all.first { $0.code == code } ?? all[0]
  }

  public static func isKnown(_ code: String) -> Bool {
    all.contains { $0.code == code }
  }

  /* ---------- settings 读取 ---------- */

  /// 本位币：settings.currency，非法值退回 CNY
  public static func base(_ settings: [String: AnyJSON]) -> String {
    let c = settings["currency"]?.textValue ?? ""
    return isKnown(c) ? c : "CNY"
  }

  /// settings.rates 覆盖 DEFAULT_RATES，而不是替换 —— 缺的币种照样有汇率
  public static func rates(_ settings: [String: AnyJSON]) -> [String: Double] {
    var out = defaultRates
    if let raw = settings["rates"]?.objectValue {
      for (key, value) in raw {
        if let v = value.doubleValue, v > 0 { out[key] = v }
      }
    }
    out["CNY"] = 1
    return out
  }

  /// 单币种汇率，CNY 恒为 1
  public static func rate(_ code: String, _ rates: [String: Double]) -> Double {
    if code.isEmpty || code == "CNY" { return 1 }
    let r = rates[code] ?? 0
    return r > 0 ? r : (defaultRates[code] ?? 1)
  }

  /* ---------- 金额换算 ---------- */

  /// 折合人民币：本位币按本位币汇率，外币按外币汇率
  public static func cny(_ amount: Double, code: String, _ rates: [String: Double], base: String) -> Double {
    if code.isEmpty || code == base {
      return amount * rate(base, rates)
    }
    return amount * rate(code, rates)
  }

  /// 记一笔时写进 fx 的换算系数：1 单位此币种 = ? 单位本位币
  public static func fx(_ code: String, _ rates: [String: Double], base: String) -> Double {
    let c = code.isEmpty ? base : code
    if c == base { return 1 }
    return rate(c, rates) / rate(base, rates)
  }

  /// 金额四舍五入到分（网页版到处写 Math.round(x*100)/100）
  public static func round2(_ value: Double) -> Double {
    (value * 100).rounded() / 100
  }

  /// fx 保留 6 位（网页版 Math.round(fx*1e6)/1e6），太小会被抹成 0
  public static func round6(_ value: Double) -> Double {
    (value * 1_000_000).rounded() / 1_000_000
  }
}
