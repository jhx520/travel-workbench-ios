import Foundation

/* ============================================================
 * BillDraft —— 记一笔
 *
 * 字段与网页版 site/js/pages/budget.js 里 onOk 写出的 patch 完全对齐：
 *   { date, cat, amount, cur, fx, cny, note, participants, payer, tripId }
 *
 * 三条不能改的规则：
 *   · cat 存的是**中文名**（"餐饮"），不是 key —— 网页版 BUDGET_CATS 只有 name 没有 key；
 *   · note 最长 60 字，空的就写「餐饮支出」，列表里才不会出现无标题行；
 *   · tripId 为空时写 null，不是空字符串 —— 网页版按 null 判断「不属于任何行程」。
 * ============================================================ */

public struct BillDraft: Equatable, Sendable {
  public var id: String
  public var date: String
  public var category: String
  public var amount: Double
  public var currency: String
  public var fx: Double
  public var cny: Double
  public var note: String
  public var tripId: String
  public var participants: [String]
  public var payer: String

  public init(
    id: String = "",
    date: String,
    category: String,
    amount: Double,
    currency: String = "CNY",
    fx: Double = 1,
    cny: Double = 0,
    note: String = "",
    tripId: String = "",
    participants: [String] = [],
    payer: String = ""
  ) {
    self.id = id
    self.date = date
    self.category = category
    self.amount = amount
    self.currency = currency
    self.fx = fx
    self.cny = cny
    self.note = note
    self.tripId = tripId
    self.participants = participants
    self.payer = payer
  }

  /// 按 settings 自动算 fx / cny / note，调用方只给「日期 + 分类 + 金额 + 币种」
  public init(
    date: String,
    category: String,
    amount: Double,
    currency: String,
    note: String = "",
    settings: [String: AnyJSON],
    tripId: String = "",
    participants: [String] = [],
    payer: String = ""
  ) {
    let rates = Currency.rates(settings)
    let base = Currency.base(settings)
    let cur = currency.isEmpty ? base : currency
    let amount2 = Currency.round2(amount)
    self.init(
      id: UID.next("bill"),
      date: date,
      category: category,
      amount: amount2,
      currency: cur,
      fx: Currency.round6(Currency.fx(cur, rates, base: base)),
      cny: Currency.round2(Currency.cny(amount2, code: cur, rates, base: base)),
      note: BillDraft.noteText(note: note, category: category),
      tripId: tripId,
      participants: participants,
      payer: payer
    )
  }

  public static func noteText(note: String, category: String) -> String {
    let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
    let fallback = category + "支出"
    if trimmed.isEmpty { return fallback }
    return String(trimmed.prefix(60))
  }

  public var json: AnyJSON {
    AnyJSON.object([
      "id": .string(id),
      "date": .string(date),
      "cat": .string(category),
      "amount": .number(amount),
      "cur": .string(currency),
      "fx": .number(fx),
      "cny": .number(cny),
      "note": .string(note),
      "tripId": tripId.isEmpty ? .null : .string(tripId),
      "participants": .array(participants.map { .string($0) }),
      "payer": .string(payer)
    ])
  }
}

/* ============================================================
 * BillCategory —— 费用分类
 *
 * 网页版内置六类固定在 BUDGET_CATS，用户自建的追加在 settings.budgetCats 后面。
 * id 就是中文名本身，因为账单里的 cat 存的就是中文名。
 * ============================================================ */

public struct BillCategory: Identifiable, Equatable, Sendable {
  public var name: String
  public var colorHex: String

  public var id: String { name }

  public init(name: String, colorHex: String) {
    self.name = name
    self.colorHex = colorHex
  }

  public static let builtin: [BillCategory] = [
    BillCategory(name: "交通", colorHex: "#3b82f6"),
    BillCategory(name: "住宿", colorHex: "#22c1a5"),
    BillCategory(name: "餐饮", colorHex: "#f5a623"),
    BillCategory(name: "门票", colorHex: "#8b5cf6"),
    BillCategory(name: "购物", colorHex: "#ef6b8b"),
    BillCategory(name: "其他", colorHex: "#c3cbd8")
  ]

  /// 内置六类 + settings.budgetCats 里用户自建的（重名以内置为准）
  public static func resolve(_ settings: [String: AnyJSON]) -> [BillCategory] {
    var out = builtin
    let used = Set(out.map(\.name))
    for item in settings["budgetCats"]?.arrayValue ?? [] {
      let name = item["name"]?.textValue ?? ""
      if name.isEmpty || used.contains(name) { continue }
      out.append(BillCategory(name: name, colorHex: item["color"]?.textValue ?? "#c3cbd8"))
    }
    return out
  }

  public static func colorHex(of name: String, in list: [BillCategory]) -> String {
    list.first { $0.name == name }?.colorHex ?? "#c3cbd8"
  }
}
