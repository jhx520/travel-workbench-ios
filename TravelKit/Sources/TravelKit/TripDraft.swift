import Foundation

/* ============================================================
 * TripDraft —— 新建 / 编辑行程
 *
 * 字段与网页版 site/js/pages/trips.js 的 openForm().onOk 写出的对象对齐：
 *   { name, days, start, end, people, budget, cover, note,
 *     companions, groups, shares, spent }
 *
 * 三个坑：
 *   1. budget 存的是**整数元**（Math.round(toCny(输入值))），不是分；
 *   2. start / end 只填一头时要把另一头补齐 —— 只给出发日就给个默认天数，
 *      只给返回日就往前倒推，保证两者要么都有、要么都没有；
 *   3. 分组要写两遍：trip.groups（网页版读）和 companion.group（手机旧版读），
 *      只写一处，另一端读到的就是空的。
 * ============================================================ */

public struct TripDraft: Equatable, Sendable {
  public var id: String
  public var name: String
  public var start: String
  public var end: String
  public var days: Int
  public var budget: Double          // 元
  public var cover: String
  public var note: String
  public var companions: [Companion]
  public var groups: [ParticipantGroup]

  public init(
    id: String = "",
    name: String,
    start: String = "",
    end: String = "",
    days: Int = 0,
    budget: Double = 0,
    cover: String = "",
    note: String = "",
    companions: [Companion] = [],
    groups: [ParticipantGroup] = []
  ) {
    self.id = id
    self.name = name
    self.start = start
    self.end = end
    self.days = days
    self.budget = budget
    self.cover = cover
    self.note = note
    self.companions = companions
    self.groups = groups
  }

  public static func from(_ trip: TripView) -> TripDraft {
    TripDraft(
      id: trip.id,
      name: trip.name,
      start: trip.start,
      end: trip.end,
      days: trip.totalDays,
      budget: trip.budget,
      cover: trip.cover,
      note: trip.raw["note"]?.textValue ?? "",
      companions: trip.companions,
      groups: trip.groups
    )
  }

  /// 覆盖字段后落成一条 trip；已有的其它字段（spent / 自定义字段）原样保留
  public func apply(to existing: AnyJSON?) -> AnyJSON {
    var start = self.start
    var end = self.end
    var days = max(1, self.days)

    /* 只填一头：把另一头按天数补齐 */
    if !start.isEmpty && end.isEmpty {
      end = TripClock.addingDays(max(1, days) - 1, to: start) ?? ""
    }
    if start.isEmpty && !end.isEmpty {
      start = TripClock.addingDays(-(max(1, days) - 1), to: end) ?? ""
    }
    if !start.isEmpty && !end.isEmpty {
      days = max(1, TripClock.days(start: start, end: end))
    }

    /* 分组写两遍：companion.group 供旧端读，trip.groups 供新端读 */
    var groupName: [String: String] = [:]
    for g in groups {
      for id in g.members where groupName[id] == nil { groupName[id] = g.name }
    }
    let comps = companions.map { c -> AnyJSON in
      var copy = c
      copy.group = groupName[c.id] ?? c.group
      return copy.raw
    }

    /* 人数以名单为准，已退出的人不算在同行人数里（网页版同口径） */
    let people = companions.isEmpty ? 1 : (liveCount > 0 ? liveCount : companions.count)

    var base = existing ?? .object([:])
    base = base.setting("name", .string(name))
    base = base.setting("start", .string(start))
    base = base.setting("end", .string(end))
    base = base.setting("days", .number(Double(days)))
    base = base.setting("budget", .number(budget.rounded()))
    base = base.setting("cover", .string(cover))
    base = base.setting("note", .string(note))
    base = base.setting("people", .number(Double(people)))
    base = base.setting("companions", .array(comps))
    base = base.setting("groups", .array(groups.map { g in
      AnyJSON.object([
        "id": .string(g.id),
        "name": .string(g.name),
        "members": .array(g.members.map { .string($0) })
      ])
    }))
    if base["spent"] == nil || base["spent"]?.isNull == true {
      base = base.setting("spent", .number(0))
    }
    if id.isEmpty {
      base = base.setting("id", .string(UID.next("trip")))
    }
    return base
  }

  /// 未退出的同行人数
  private var liveCount: Int {
    companions.filter { !$0.retired }.count
  }
}
