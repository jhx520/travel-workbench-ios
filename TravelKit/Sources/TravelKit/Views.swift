import Foundation

/* ============================================================
 * 视图层模型：包在 AnyJSON 外面的一层「只读窗口 + 写回」
 *
 * 每个 View 持有一份原始 JSON，读字段走计算属性；
 * 改字段用 `setting(...)` 返回一份新的，调用方再 upsert 回文档。
 * 这样没有声明的字段永远不会被丢掉。
 * ============================================================ */

/* ---------- 同行人 ---------- */
public struct Companion: Identifiable, Equatable, Sendable {
  public var id: String
  public var name: String
  /// false = 仅同行、不参与分摊
  public var share: Bool
  /// 参与到此日期（含当天），之后的新账单不再算 TA
  public var until: String
  /// 已退出，但历史账单里垫的钱原样保留
  public var retired: Bool
  /// 手机端只填组名时的分组来源
  public var group: String

  public init(id: String, name: String, share: Bool = true,
              until: String = "", retired: Bool = false, group: String = "") {
    self.id = id
    self.name = name
    self.share = share
    self.until = until
    self.retired = retired
    self.group = group
  }

  public init(raw: AnyJSON) {
    self.id = raw["id"]?.textValue ?? ""
    self.name = raw["name"]?.textValue ?? ""
    self.share = raw["share"]?.boolValue ?? true
    self.until = raw["until"]?.textValue ?? ""
    self.retired = raw["retired"]?.boolValue ?? false
    self.group = raw["group"]?.textValue ?? ""
  }

  public var raw: AnyJSON {
    AnyJSON.make([
      ("id", .string(id)),
      ("name", .string(name)),
      ("share", .bool(share)),
      ("until", .string(until)),
      ("retired", .bool(retired)),
      ("group", .string(group))
    ])
  }
}

/* ---------- 分组 ---------- */
public struct ParticipantGroup: Identifiable, Equatable, Sendable {
  public var id: String
  public var name: String
  public var members: [String]

  public init(id: String, name: String, members: [String]) {
    self.id = id
    self.name = name
    self.members = members
  }

  public init(raw: AnyJSON) {
    self.id = raw["id"]?.textValue ?? ""
    self.name = raw["name"]?.textValue ?? ""
    self.members = (raw["members"]?.arrayValue ?? []).compactMap { $0.textValue }
  }
}

/* ---------- 行程 ---------- */
public struct TripView: Identifiable, Equatable, Sendable {
  public var raw: AnyJSON

  public init(raw: AnyJSON) { self.raw = raw }

  public var id: String { raw["id"]?.textValue ?? "" }
  public var name: String { raw["name"]?.textValue ?? "" }
  public var city: String { raw["city"]?.textValue ?? "" }
  public var start: String { raw["start"]?.textValue ?? "" }
  public var end: String { raw["end"]?.textValue ?? "" }
  public var cover: String { raw["cover"]?.textValue ?? "" }

  public var budget: Double { raw["budget"]?.doubleValue ?? 0 }

  public var companions: [Companion] {
    (raw["companions"]?.arrayValue ?? []).map { Companion(raw: $0) }
      .filter { !$0.id.isEmpty && !$0.name.isEmpty }
  }

  public var groups: [ParticipantGroup] {
    (raw["groups"]?.arrayValue ?? []).map { ParticipantGroup(raw: $0) }
      .filter { !$0.id.isEmpty && !$0.name.isEmpty }
  }

  /// 已排进某天的地点数 / 地点总数（概览卡的「行程规划」口径）
  public var plannedSpotCount: Int {
    (raw["spots"]?.arrayValue ?? []).filter { ($0["day"]?.intValue ?? 0) > 0 }.count
  }

  public var allSpotCount: Int {
    (raw["spots"]?.arrayValue ?? []).count
  }

  public var totalDays: Int {
    max(1, TripClock.days(start: start, end: end))
  }

  /// 进行中 / 待出发 / 已完成
  public var status: TripStatus {
    let today = TripClock.todayString()
    if start.isEmpty { return .planned }
    if end.isEmpty { return start <= today ? .ongoing : .planned }
    if today < start { return .planned }
    if today > end { return .completed }
    return .ongoing
  }

  public func setting(_ key: String, _ value: AnyJSON) -> TripView {
    TripView(raw: raw.setting(key, value))
  }
}

public enum TripStatus: String, Sendable {
  case ongoing
  case planned
  case completed

  public var label: String {
    switch self {
    case .ongoing: return "进行中"
    case .planned: return "待出发"
    case .completed: return "已完成"
    }
  }
}

/* ---------- 账单 ---------- */
public struct BillView: Identifiable, Equatable, Sendable {
  public var raw: AnyJSON

  public init(raw: AnyJSON) { self.raw = raw }

  public var id: String { raw["id"]?.textValue ?? "" }
  public var tripId: String { raw["tripId"]?.textValue ?? "" }
  public var date: String { raw["date"]?.textValue ?? "" }
  public var title: String {
    raw["title"]?.textValue ?? raw["note"]?.textValue ?? raw["cat"]?.textValue ?? ""
  }
  public var category: String { raw["cat"]?.textValue ?? "" }

  public var amount: Double { raw["amount"]?.doubleValue ?? 0 }

  /// 原币种，空 = 本位币
  public var currency: String { raw["cur"]?.textValue ?? "" }

  /// 录入时锁定的本位币金额；有值就以它为准，不再按汇率换算
  public var fixedCNY: Double? {
    guard let v = raw["cny"], !v.isNull, !v.isEmptyValue else { return nil }
    return v.doubleValue
  }

  public var participants: [String] {
    (raw["participants"]?.arrayValue ?? []).compactMap { $0.textValue }
  }

  public var payer: String { raw["payer"]?.textValue ?? "" }

  /// 换成本位币后的「分」——结算全程用整数分，收支不会差一分钱
  public func centsInBase(rates: [String: Double], base: String = "CNY") -> Int {
    let value: Double
    if let fixed = fixedCNY {
      value = fixed
    } else if !currency.isEmpty && currency != base {
      value = amount * (rates[currency] ?? 1)
    } else {
      value = amount
    }
    return Int((value * 100).rounded())
  }
}
