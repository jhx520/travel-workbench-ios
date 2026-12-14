import Foundation

/* ============================================================
 * 同行人 · 分摊结算
 *
 * 逐行移植自 site/js/split.js 的 settle()，规则完全一致：
 *   · 分摊粒度是个人：每笔账单独立勾选参与人，不受分组约束；
 *   · 分组只在最后一步生效：先算每个人的垫付 / 应付 / 净额，
 *     把同组人的净额相加得到组净额，组内不转账，只在组与组之间做最简转账；
 *   · 没分组的人各自是一个单人组，退化成普通的两两转账；
 *   · 全程用「分」做整数运算 —— 收支永远严丝合缝。
 *
 * 移植时最容易出错的两处，都已经按原逻辑保留：
 *   1. 余数分给**前面**几个人（base + (i < rem ? 1 : 0)）；
 *   2. 已退出（retired）的人不出现在选择器里，但历史账单里垫的钱照样计入结算。
 * ============================================================ */

public struct PersonBalance: Identifiable, Equatable, Sendable {
  public var id: String
  public var name: String
  public var share: Bool
  public var retired: Bool
  /// 参与到此日期（含当天）
  public var until: String
  public var groupName: String
  public var paidCents: Int = 0
  public var owedCents: Int = 0
  public var netCents: Int = 0
  public var billCount: Int = 0
}

public enum SettlementEntityKind: String, Sendable {
  case group
  case solo
}

public struct SettlementEntity: Identifiable, Equatable, Sendable {
  public var id: String        // 结账用的 key：g:<groupId> / s:<companionId>
  public var kind: SettlementEntityKind
  public var name: String
  public var members: [String]
  public var memberNames: [String]
  public var paidCents: Int
  public var owedCents: Int
  public var netCents: Int
  public var size: Int
}

public struct Transfer: Equatable, Sendable {
  public var fromKey: String
  public var toKey: String
  public var fromName: String
  public var toName: String
  public var fromKind: SettlementEntityKind
  public var toKind: SettlementEntityKind
  public var cents: Int
}

public struct SettlementResult: Equatable, Sendable {
  public var ready: Bool
  public var totalCents: Int
  public var billCount: Int
  /// 参与人没填、退回全员均摊的账单数
  public var fallbackCount: Int
  public var people: [PersonBalance]
  public var entities: [SettlementEntity]
  public var transfers: [Transfer]
  public var perCapitaCents: Int
  public var shareCount: Int
  public var hasGroups: Bool

  public static let empty = SettlementResult(
    ready: false, totalCents: 0, billCount: 0, fallbackCount: 0,
    people: [], entities: [], transfers: [], perCapitaCents: 0,
    shareCount: 0, hasGroups: false
  )
}

public enum Settlement {

  public static func settle(
    trip: TripView,
    bills: [BillView],
    rates: [String: Double] = [:],
    baseCurrency: String = "CNY"
  ) -> SettlementResult {
    let all = trip.companions
    let partIDs = all.filter { $0.share }.map(\.id)
    guard !partIDs.isEmpty else { return .empty }

    let shareIDs = all.filter { $0.share && !$0.retired }.map(\.id)

    let merged = mergedGroups(trip: trip, companions: all)
    let groupNameOf: [String: String] = {
      var m: [String: String] = [:]
      for g in merged.groups {
        for id in g.members where m[id] == nil { m[id] = g.name }
      }
      return m
    }()

    var people: [String: PersonBalance] = [:]
    var order: [String] = []
    for c in all {
      people[c.id] = PersonBalance(
        id: c.id, name: c.name, share: c.share, retired: c.retired,
        until: c.until, groupName: groupNameOf[c.id] ?? ""
      )
      order.append(c.id)
    }

    var total = 0
    var billCount = 0
    var fallback = 0

    for bill in bills {
      let cents = bill.centsInBase(rates: rates, base: baseCurrency)
      if cents <= 0 { continue }
      let date = bill.date

      var parts = bill.participants.filter { id in
        guard let p = people[id] else { return false }
        return p.share && activeOn(p, date: date)
      }

      if parts.isEmpty {
        parts = shareIDs.filter { id in
          guard let p = people[id] else { return false }
          return activeOn(p, date: date)
        }
        if parts.isEmpty { parts = shareIDs }
        if parts.isEmpty { parts = partIDs }
        fallback += 1
      }
      guard !parts.isEmpty else { continue }

      var payer = bill.payer
      if payer.isEmpty || people[payer] == nil || people[payer]?.share != true {
        payer = parts[0]
      }
      guard !payer.isEmpty else { continue }

      /* 余数分给前面几个人：¥100 三个人 → 33.34 / 33.33 / 33.33 */
      let n = parts.count
      let base = cents / n
      let rem = cents - base * n
      for (i, id) in parts.enumerated() {
        people[id]?.owedCents += base + (i < rem ? 1 : 0)
      }
      people[payer]?.paidCents += cents
      people[payer]?.billCount += 1

      total += cents
      billCount += 1
    }

    for id in order {
      guard var p = people[id] else { continue }
      p.netCents = p.paidCents - p.owedCents
      people[id] = p
    }

    /* ---------- 结算主体：分组优先，没分组的人各自成组 ---------- */
    var ents: [Entity] = []
    var grouped: [String: Bool] = [:]
    var hasGroups = false

    for g in merged.groups {
      let mem = g.members.filter { people[$0]?.share == true }
      if mem.count < 2 { continue }
      for id in mem { grouped[id] = true }
      ents.append(Entity(key: "g:" + g.id, kind: .group, id: g.id,
                         name: g.name, members: mem, net: 0))
      hasGroups = true
    }
    for id in partIDs where grouped[id] == nil {
      ents.append(Entity(key: "s:" + id, kind: .solo, id: id,
                         name: people[id]?.name ?? "", members: [id], net: 0))
    }
    for i in ents.indices {
      ents[i].net = ents[i].members.reduce(0) { $0 + (people[$1]?.netCents ?? 0) }
    }
    let netSnapshot = ents.map(\.net)

    /* ---------- 组与组之间做最简转账：只动组级净额 ---------- */
    var transfers: [Transfer] = []
    let creditors = ents.indices.filter { ents[$0].net > 0 }
      .sorted { ents[$0].net > ents[$1].net }
    let debtors = ents.indices.filter { ents[$0].net < 0 }
      .sorted { ents[$0].net < ents[$1].net }

    var ci = 0
    var di = 0
    while ci < creditors.count && di < debtors.count {
      let c = creditors[ci]
      let d = debtors[di]
      let amount = Swift.min(ents[c].net, -ents[d].net)
      guard amount > 0 else { break }
      transfers.append(Transfer(
        fromKey: ents[d].key, toKey: ents[c].key,
        fromName: ents[d].name, toName: ents[c].name,
        fromKind: ents[d].kind, toKind: ents[c].kind,
        cents: amount
      ))
      ents[c].net -= amount
      ents[d].net += amount
      if ents[c].net <= 0 { ci += 1 }
      if ents[d].net >= 0 { di += 1 }
    }
    transfers.sort { $0.cents > $1.cents }

    let entities = ents.indices.map { i -> SettlementEntity in
      let e = ents[i]
      let paid = e.members.reduce(0) { $0 + (people[$1]?.paidCents ?? 0) }
      let owed = e.members.reduce(0) { $0 + (people[$1]?.owedCents ?? 0) }
      return SettlementEntity(
        id: e.key, kind: e.kind, name: e.name, members: e.members,
        memberNames: e.members.map { people[$0]?.name ?? "" },
        paidCents: paid, owedCents: owed, netCents: netSnapshot[i], size: e.members.count
      )
    }

    let shareCount = shareIDs.count
    let perCapita = shareCount > 0
      ? Int((Double(total) / Double(shareCount)).rounded())
      : 0

    return SettlementResult(
      ready: billCount > 0,
      totalCents: total,
      billCount: billCount,
      fallbackCount: fallback,
      people: order.compactMap { people[$0] },
      entities: entities,
      transfers: transfers,
      perCapitaCents: perCapita,
      shareCount: shareCount,
      hasGroups: hasGroups
    )
  }

  /// 某一天 TA 还算不算数：设了退出日期的，日期之后就不再分摊
  public static func activeOn(_ p: PersonBalance, date: String) -> Bool {
    guard p.share else { return false }
    guard !p.until.isEmpty, !date.isEmpty else { return true }
    return date <= p.until
  }

  /* ---------- 分组来源合并 ----------
     trip.groups（网页版建的，组名可改而 id 稳）+ companion.group（手机端只填组名）。
     只读前者的话，手机上设好的分组同步上来一个都看不见。 */
  private static func mergedGroups(
    trip: TripView,
    companions: [Companion]
  ) -> (groups: [ParticipantGroup], owner: [String: String]) {
    var out: [ParticipantGroup] = []
    var owner: [String: String] = [:]
    let exists = Set(companions.map(\.id))

    for g in trip.groups {
      let mem = g.members.filter { exists.contains($0) }
      if mem.isEmpty { continue }
      out.append(ParticipantGroup(id: g.id, name: g.name, members: mem))
      for id in mem { owner[id] = g.id }
    }

    var byName: [String: Int] = [:]
    for c in companions {
      if owner[c.id] != nil { continue }
      let name = c.group.trimmingCharacters(in: .whitespacesAndNewlines)
      if name.isEmpty { continue }
      if let idx = byName[name] {
        out[idx].members.append(c.id)
      } else {
        out.append(ParticipantGroup(id: "gn:" + name, name: name, members: [c.id]))
        byName[name] = out.count - 1
      }
      owner[c.id] = "gn:" + name
    }
    return (out, owner)
  }

  /// 内部可变结账主体（转账时要扣减 net）
  private struct Entity {
    var key: String
    var kind: SettlementEntityKind
    var id: String
    var name: String
    var members: [String]
    var net: Int
  }
}
