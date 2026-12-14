import Foundation

/* ============================================================
 * TripChecks —— 行程单上的「出行核验」
 *
 * 逐条照搬网页版 `site/js/trip-sheet.js` 的 gaps()：
 * 这张单子最有用的地方不是好看，是在出发前把「还没订住宿」
 * 「第 3 天排了两个城市」这种漏项摆出来。
 *
 * 为什么放进 TravelKit：这些规则是纯判断，改了要用单测守着
 * （网页版没有测试，口径只能靠抄）。界面只负责画，不负责想。
 * ============================================================ */

public enum TripChecks {

  /// 一天的统计口径 —— 全部由调用方按行程过滤好再传进来，
  /// 这里不猜「哪些算这次的」（网页版也是先 scoped 再统计）
  public struct Stats: Equatable, Sendable {
    public var budget: Double
    public var spent: Double
    /// 只算 flight / train（网页版就这么定的，顺风车不算「订了交通」）
    public var transportCount: Int
    public var hotelCount: Int
    public var spotCount: Int
    /// day > 0 的地点数量
    public var plannedCount: Int
    public var packTotal: Int
    public var packed: Int

    public init(budget: Double = 0, spent: Double = 0,
                transportCount: Int = 0, hotelCount: Int = 0,
                spotCount: Int = 0, plannedCount: Int = 0,
                packTotal: Int = 0, packed: Int = 0) {
      self.budget = budget
      self.spent = spent
      self.transportCount = transportCount
      self.hotelCount = hotelCount
      self.spotCount = spotCount
      self.plannedCount = plannedCount
      self.packTotal = packTotal
      self.packed = packed
    }

    /// 从网页版的字段名直接建：bookings 的 cat 只有
    /// flight / train / hotel / ticket / other，交通只认前两个
    public static func make(
      trip: TripView,
      bookings: [AnyJSON],
      bills: [BillView],
      packing: [PackingItem],
      spentInBase: Double
    ) -> Stats {
      let cats = bookings.map { $0["cat"]?.textValue ?? "" }
      return Stats(
        budget: trip.budget,
        spent: spentInBase,
        transportCount: cats.filter { $0 == "flight" || $0 == "train" }.count,
        hotelCount: cats.filter { $0 == "hotel" }.count,
        spotCount: trip.allSpotCount,
        plannedCount: trip.plannedSpotCount,
        packTotal: packing.count,
        packed: packing.filter(\.done).count
      )
    }
  }

  public struct DayCities: Equatable, Sendable {
    public var day: Int
    public var cities: [String]

    public init(day: Int, cities: [String]) {
      self.day = day
      self.cities = cities
    }
  }

  /// 同一天排了两个以上城市 —— 当天基本赶不及，是最该提醒的一条
  public static func conflictingDays(_ spots: [SpotView]) -> [DayCities] {
    var byDay: [Int: [String]] = [:]
    for spot in spots {
      guard spot.day > 0 else { continue }
      let city = spot.city.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !city.isEmpty else { continue }
      var list = byDay[spot.day] ?? []
      if !list.contains(city) { list.append(city) }
      byDay[spot.day] = list
    }
    return byDay.keys.sorted().compactMap { day in
      guard let cities = byDay[day], cities.count >= 2 else { return nil }
      return DayCities(day: day, cities: cities)
    }
  }

  /// 核验清单。`includeMoney == false` 是「对外版」：
  /// 预算、超支这类自家事不发给同行者看（网页版也做这个区分）
  public static func gaps(_ stats: Stats, includeMoney: Bool, spots: [SpotView]) -> [String] {
    var out: [String] = []

    /* 冲突最要紧，排在最前面 */
    for conflict in conflictingDays(spots) {
      out.append("第 \(conflict.day) 天排了 \(conflict.cities.joined(separator: " / ")) 两个城市，当天赶不及")
    }

    if stats.transportCount == 0 {
      out.append("还没订交通，去程和返程都要有")
    } else if stats.transportCount < 2 {
      out.append("只订了 1 段交通，返程订了吗")
    }

    if stats.hotelCount == 0 {
      out.append("还没订住宿，行程里这几天要住哪")
    }

    if stats.spotCount == 0 {
      out.append("还没排行程，去搜几个地点加进来")
    } else if stats.plannedCount == 0 {
      out.append("\(stats.spotCount) 个地点还在待规划里，挪到某一天")
    }

    if includeMoney {
      if stats.budget <= 0 {
        out.append("还没给这次行程设预算")
      } else if stats.spent > stats.budget {
        out.append("预算已超支 " + money(stats.spent - stats.budget))
      }
    }

    if stats.packTotal == 0 {
      out.append("打包清单是空的，套个模板更快")
    } else if stats.packed < stats.packTotal {
      out.append("还有 \(stats.packTotal - stats.packed) 件物品没打包")
    }

    return out
  }

  /// 元 → 「¥1,234」，整数不带小数
  public static func money(_ yuan: Double) -> String {
    Money.yuanShort(cents: Int((yuan * 100).rounded()))
  }
}
