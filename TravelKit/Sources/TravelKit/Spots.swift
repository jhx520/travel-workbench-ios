import Foundation

/* ============================================================
 * Spots —— 行程规划（地点 / 按天排布）
 *
 * 数据在网页版里是**挂在行程上的**：`trip.spots = [...]`，
 * 不是独立集合（`db.spots` 那个是「我的地点」库，两回事）。
 * 所以这里所有操作都是「改 trip.spots 再整条写回 trips」，
 * 不新建集合 —— 不这么做的话网页版读不到，老数据也不兼容。
 *
 * 三条必须照抄的约定（site/js/pages/spots.js）：
 *   1. `day = 0` 表示「待规划」，1..N 对应第几天；
 *   2. **数组顺序就是当天顺序**，没有 order 字段，拖完按
 *      「先按天、再按卡片顺序」写回；
 *   3. 同一条行程里地点名不重复（网页版是按 name 去重）。
 * ============================================================ */

public struct SpotView: Identifiable, Equatable, Sendable {
  public var raw: AnyJSON

  public init(raw: AnyJSON) { self.raw = raw }

  public var id: String { raw["id"]?.textValue ?? "" }
  public var name: String { raw["name"]?.textValue ?? "" }
  public var city: String { raw["city"]?.textValue ?? "" }
  public var note: String { raw["note"]?.textValue ?? "" }
  /// 0 = 待规划
  public var day: Int { raw["day"]?.intValue ?? 0 }
  /// 指向「我的地点」库里的那条（可能为空：直接手填的地点没有来源）
  public var sid: String { raw["sid"]?.textValue ?? "" }
  public var photo: String { raw["photo"]?.textValue ?? "" }
  public var cover: String { raw["cover"]?.textValue ?? "" }
  public var price: Double? { raw["price"]?.doubleValue }
  public var lat: Double? { raw["lat"]?.doubleValue }
  public var lng: Double? { raw["lng"]?.doubleValue }
  public var addedAt: String { raw["addedAt"]?.textValue ?? "" }
  /// 「我的地点」里收藏的笔记（网页版可能为空数组，也可能没有这个键）
  public var notes: [AnyJSON] { raw["notes"]?.arrayValue ?? [] }

  /// 坐标是否可用：网页版的 hasXY 也只认「既非空又非 0」
  public var located: Bool {
    guard let la = lat, let lo = lng else { return false }
    guard la != 0 || lo != 0 else { return false }
    return abs(la) <= 90 && abs(lo) <= 180
  }

  /// 卡片副标题：城市 · 备注，都没有就留空
  public var subtitle: String {
    [city, note].filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
      .joined(separator: " · ")
  }
}

public struct SpotGroup: Identifiable, Equatable, Sendable {
  /// 0 = 待规划
  public var day: Int
  public var spots: [SpotView]

  public init(day: Int, spots: [SpotView]) {
    self.day = day
    self.spots = spots
  }

  public var id: Int { day }
}

public enum SpotPlan {

  public static let unplanned = 0

  /* ---------- 读 ---------- */

  public static func spots(in trip: AnyJSON) -> [SpotView] {
    (trip["spots"]?.arrayValue ?? []).map(SpotView.init(raw:))
  }

  /// 按天分组，天序升序，「待规划」沉到最后（跟网页版规划板同序）
  public static func groups(_ spots: [SpotView]) -> [SpotGroup] {
    var out: [SpotGroup] = []
    for spot in normalized(spots) {
      if let i = out.firstIndex(where: { $0.day == spot.day }) {
        out[i].spots.append(spot)
      } else {
        out.append(SpotGroup(day: spot.day, spots: [spot]))
      }
    }
    return out
  }

  /// 归一化：先按天，再按原顺序。稳定排序用原下标兜底 ——
  /// Swift 的 sort 不保证稳定，只比 day 的话同一天顺序会被打乱。
  public static func normalized(_ spots: [SpotView]) -> [SpotView] {
    spots.enumerated().sorted { lhs, rhs in
      let a = rank(lhs.element.day), b = rank(rhs.element.day)
      if a != b { return a < b }
      return lhs.offset < rhs.offset
    }.map { $0.element }
  }

  private static func rank(_ day: Int) -> Int {
    day == unplanned ? Int.max : max(1, day)
  }

  /* ---------- 写 ---------- */

  /// 把地点数组写回行程，顺手归一化 —— 数组顺序就是当天顺序，
  /// 这一步不做的话，网页版那边看到的次序会飘。
  public static func replacing(_ spots: [SpotView], in trip: AnyJSON) -> AnyJSON {
    var root = trip.objectValue ?? [:]
    root["spots"] = .array(normalized(spots).map { $0.raw })
    return .object(root)
  }

  /// 同一条行程里按名字去重（网页版就是这么挡的）
  public static func contains(name: String, in spots: [SpotView], except id: String = "") -> Bool {
    let target = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !target.isEmpty else { return false }
    return spots.contains { $0.id != id && $0.name == target }
  }

  /* ---------- 排序 ---------- */

  /// 当天内重排。语义对齐 SwiftUI 的 `onMove`：
  /// `to` 是「插入到剩余元素里的第几位」，删完元素后要按被删掉的数量修正。
  /// 那个 `move(fromOffsets:toOffset:)` 定义在 SwiftUI 里，TravelKit 不依赖
  /// SwiftUI（Windows 要能跑单测），所以自己实现一份。
  public static func move(_ spots: [SpotView], day: Int, from: IndexSet, to: Int) -> [SpotView] {
    let group = spots.filter { $0.day == day }
    let others = spots.filter { $0.day != day }
    return normalized(others + reorder(group, from: from, to: to))
  }

  /// 挪到另一天（或挪进/挪出待规划）。`at` 为 nil 表示放到那天末尾。
  public static func move(_ spots: [SpotView], id: String, toDay day: Int, at index: Int? = nil) -> [SpotView] {
    guard let picked = spots.first(where: { $0.id == id }) else { return spots }
    var rest = spots.filter { $0.id != id }
    var moved = picked
    moved.raw = setValue(.number(Double(max(0, day))), key: "day", in: picked.raw)

    /* 插到目标那天的第 index 位；那天的子序列在归一化后会连成一片，
       所以先算出「归一化后该插在整体数组的第几个」 */
    let grouped = normalized(rest + [moved])
    guard let cursor = grouped.firstIndex(where: { $0.id == moved.id }) else { return grouped }
    /* 先摘出来，再按目标那天的位置插回去 */
    rest = grouped
    rest.remove(at: cursor)
    let dayStart = rest.firstIndex { $0.day == day } ?? rest.endIndex
    let dayCount = rest.filter { $0.day == day }.count
    let slot = min(max(0, index ?? dayCount), dayCount)
    rest.insert(moved, at: dayStart + slot)
    return normalized(rest)
  }

  /// 天数改了（行程从 5 天缩到 3 天）时把越界的地点收回待规划，
  /// 而不是默默显示「第 7 天」——那种卡片点进去是没有日期的。
  public static func clamped(_ spots: [SpotView], days: Int) -> [SpotView] {
    guard days > 0 else { return spots }
    return spots.map { spot in
      guard spot.day > days else { return spot }
      var fixed = spot
      fixed.raw = setValue(.number(Double(unplanned)), key: "day", in: spot.raw)
      return fixed
    }
  }

  /* ---------- 底层 ---------- */

  /// 数组重排（SwiftUI `move(fromOffsets:toOffset:)` 的等价实现）
  private static func reorder<T>(_ list: [T], from: IndexSet, to: Int) -> [T] {
    let valid = from.filter { $0 >= 0 && $0 < list.count }
    guard !valid.isEmpty else { return list }
    let moving = valid.sorted().map { list[$0] }
    var rest = list
    for i in valid.sorted(by: >) { rest.remove(at: i) }
    /* 被挪走的元素里，本来就排在插入点之前的那些会让插入点前移 */
    let shift = valid.filter { $0 < to }.count
    let at = min(max(0, to - shift), rest.count)
    rest.insert(contentsOf: moving, at: at)
    return rest
  }

  static func setValue(_ value: AnyJSON, key: String, in raw: AnyJSON) -> AnyJSON {
    var root = raw.objectValue ?? [:]
    root[key] = value
    return .object(root)
  }
}

/* ============================================================
 * SpotDraft —— 新建 / 编辑一个地点
 *
 * 字段对齐网页版 addToPlan() 生成的条目：id/sid/name/city/note/
 * price/photo/cover/lng/lat/notes/day/addedAt。少写一个键，
 * 网页版那一侧读出来就是 undefined，所以宁可显式写全。
 * ============================================================ */

public struct SpotDraft: Identifiable {
  public var id: String
  public var sid: String
  public var name: String
  public var city: String
  public var note: String
  public var day: Int
  /// 门票价，空就留 nil（网页版写空串）
  public var price: Double?
  public var lat: Double?
  public var lng: Double?
  public var photo: String
  public var cover: String
  public var addedAt: String
  /// 「我的地点」里收藏的小红书笔记，跟着地点一起走。
  /// 草稿必须**带着它**，否则改个名字就把笔记抹了（那是网页版的真数据）。
  public var notes: [AnyJSON]

  public init(
    id: String = UID.next("sp"),
    sid: String = "",
    name: String = "",
    city: String = "",
    note: String = "",
    day: Int = 0,
    price: Double? = nil,
    lat: Double? = nil,
    lng: Double? = nil,
    photo: String = "",
    cover: String = "",
    addedAt: String = TripClock.todayString(),
    notes: [AnyJSON] = []
  ) {
    self.id = id
    self.sid = sid
    self.name = name
    self.city = city
    self.note = note
    self.day = max(0, day)
    self.price = price
    self.lat = lat
    self.lng = lng
    self.photo = photo
    self.cover = cover
    self.addedAt = addedAt
    self.notes = notes
  }

  /// 从已有地点进编辑：id 和 addedAt 必须沿用，改了等于换了个人
  public init(editing spot: SpotView) {
    self.init(
      id: spot.id,
      sid: spot.sid,
      name: spot.name,
      city: spot.city,
      note: spot.note,
      day: spot.day,
      price: spot.price,
      lat: spot.lat,
      lng: spot.lng,
      photo: spot.photo,
      cover: spot.cover,
      addedAt: spot.addedAt.isEmpty ? TripClock.todayString() : spot.addedAt,
      notes: spot.notes
    )
  }

  public var trimmedName: String {
    name.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  public var isValid: Bool { !trimmedName.isEmpty }

  public var json: AnyJSON {
    AnyJSON.object([
      "id": .string(id),
      "sid": .string(sid),
      "name": .string(trimmedName),
      "city": .string(city.trimmingCharacters(in: .whitespacesAndNewlines)),
      "note": .string(note.trimmingCharacters(in: .whitespacesAndNewlines)),
      "price": price.map { AnyJSON.number($0) } ?? .string(""),
      "photo": .string(photo),
      "cover": .string(cover),
      "lng": lng.map { AnyJSON.number($0) } ?? .null,
      "lat": lat.map { AnyJSON.number($0) } ?? .null,
      "notes": .array(notes),
      "day": .number(Double(day)),
      "addedAt": .string(addedAt)
    ])
  }

  /// 编辑时保留原有未知字段（notes / custom / tags 这些网页版塞进来的）
  public func applied(to existing: AnyJSON) -> AnyJSON {
    var root = existing.objectValue ?? [:]
    for (key, value) in json.objectValue ?? [:] { root[key] = value }
    return .object(root)
  }
}
