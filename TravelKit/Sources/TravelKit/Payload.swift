import Foundation

/* ============================================================
 * PayloadDocument —— 服务端那一份 payload 的本地表示
 *
 * 形状固定为 9 个集合 + settings + version（见 server/payload.js 的白名单）。
 * 这里不做字段级建模，只做「集合级」的结构保证：
 * 无论服务端给过来缺了哪几个集合，本地都补齐成空数组，
 * 免得每个调用点都要写 `?? []`。
 * ============================================================ */
public struct PayloadDocument: Codable, Equatable, Sendable {
  public enum Collections {
    public static let trips = "trips"
    public static let bookings = "bookings"
    public static let bills = "bills"
    public static let packing = "packing"
    public static let events = "events"
    public static let favorites = "favorites"
    public static let footprints = "footprints"
    public static let hotels = "hotels"
    public static let spots = "spots"

    /// 顺序与 server/payload.js 的 COLLECTIONS 一致
    public static let all = [trips, bookings, bills, packing, events,
                             favorites, footprints, hotels, spots]
  }

  public var root: [String: AnyJSON]

  public init(root: [String: AnyJSON] = [:]) {
    self.root = root
    normalize()
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.singleValueContainer()
    self.root = try c.decode([String: AnyJSON].self)
    normalize()
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.singleValueContainer()
    try c.encode(root)
  }

  /// 补齐 9 个集合 + settings + version，与服务端保证的形状对齐
  public mutating func normalize() {
    for key in Collections.all {
      if root[key]?.arrayValue == nil {
        root[key] = .array([])
      }
    }
    if root["settings"]?.objectValue == nil {
      root["settings"] = .object([:])
    }
    if root["version"]?.intValue == nil {
      root["version"] = .number(3)
    }
  }

  /* ---------- 集合读写 ---------- */
  public func items(_ collection: String) -> [AnyJSON] {
    root[collection]?.arrayValue ?? []
  }

  public mutating func setItems(_ collection: String, _ items: [AnyJSON]) {
    root[collection] = .array(items)
  }

  public subscript(collection: String) -> [AnyJSON] {
    get { items(collection) }
    set { setItems(collection, newValue) }
  }

  public func item(_ collection: String, id: String) -> AnyJSON? {
    items(collection).first { $0["id"]?.textValue == id }
  }

  /* ---------- settings ---------- */
  public var settings: [String: AnyJSON] {
    get { root["settings"]?.objectValue ?? [:] }
    set { root["settings"] = .object(newValue) }
  }

  public var version: Int {
    get { root["version"]?.intValue ?? 3 }
    set { root["version"] = .number(Double(newValue)) }
  }

  /* ---------- 常用集合的强类型替身 ---------- */
  public var trips: [TripView] {
    items(Collections.trips).map { TripView(raw: $0) }.filter { !$0.id.isEmpty }
  }

  public var bills: [BillView] {
    items(Collections.bills).map { BillView(raw: $0) }.filter { !$0.id.isEmpty }
  }

  public func bills(forTrip tripId: String) -> [BillView] {
    bills.filter { $0.tripId == tripId }
  }

  public var packing: [PackingItem] {
    items(Collections.packing).map { PackingItem(raw: $0) }.filter { !$0.id.isEmpty }
  }

  public func packing(forTrip tripId: String) -> [PackingItem] {
    packing.filter { $0.tripId == tripId }
  }

  /* ---------- 写回 ---------- */
  /// 按 id 替换一条；不存在则追加。用于编辑后落盘。
  public mutating func upsert(_ collection: String, id: String, _ item: AnyJSON) {
    var list = items(collection)
    if let idx = list.firstIndex(where: { $0["id"]?.textValue == id }) {
      list[idx] = item
    } else {
      list.append(item)
    }
    setItems(collection, list)
  }

  public mutating func remove(_ collection: String, id: String) {
    setItems(collection, items(collection).filter { $0["id"]?.textValue != id })
  }

  /// 就地改一条：拿到原始 JSON 改完再写回，没碰的字段一律不动。
  /// 勾选 / 改金额都走这里 —— 用结构体重建会把网页版写进去的字段洗掉。
  @discardableResult
  public mutating func update(_ collection: String, id: String,
                              _ transform: (AnyJSON) -> AnyJSON) -> Bool {
    var list = items(collection)
    guard let idx = list.firstIndex(where: { $0["id"]?.textValue == id }) else { return false }
    list[idx] = transform(list[idx])
    setItems(collection, list)
    return true
  }
}

/* ---------- 便捷构造（测试与预览用） ---------- */
public extension PayloadDocument {
  static func empty() -> PayloadDocument { PayloadDocument() }

  static func with(trips: [AnyJSON] = [], bills: [AnyJSON] = []) -> PayloadDocument {
    var doc = PayloadDocument()
    doc.setItems(Collections.trips, trips)
    doc.setItems(Collections.bills, bills)
    return doc
  }
}
