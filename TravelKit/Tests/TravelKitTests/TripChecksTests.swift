import XCTest
@testable import TravelKit

/* ============================================================
 * 出行核验的测试
 *
 * 这些文案是网页版 `trip-sheet.js` 的口径，抄错了不会报错，
 * 只会让出发前该被提醒的事漏掉。所以逐条钉住。
 * ============================================================ */

final class TripChecksTests: XCTestCase {

  private func stats(_ build: (inout TripChecks.Stats) -> Void = { _ in }) -> TripChecks.Stats {
    var s = TripChecks.Stats(budget: 0, spent: 0,
                             transportCount: 2, hotelCount: 1,
                             spotCount: 3, plannedCount: 3,
                             packTotal: 2, packed: 2)
    build(&s)
    return s
  }

  private func spot(_ name: String, day: Int, city: String) -> SpotView {
    SpotView(raw: .object([
      "id": .string(name), "name": .string(name),
      "city": .string(city), "day": .number(Double(day))
    ]))
  }

  func testFullyPreparedTripHasNoGaps() {
    XCTAssertEqual(TripChecks.gaps(stats(), includeMoney: true, spots: []), [])
  }

  func testTransportAndHotel() {
    let noTransport = TripChecks.gaps(stats { $0.transportCount = 0 }, includeMoney: true, spots: [])
    XCTAssertEqual(noTransport.first, "还没订交通，去程和返程都要有")

    let oneWay = TripChecks.gaps(stats { $0.transportCount = 1 }, includeMoney: true, spots: [])
    XCTAssertEqual(oneWay.first, "只订了 1 段交通，返程订了吗")

    let noHotel = TripChecks.gaps(stats { $0.hotelCount = 0 }, includeMoney: true, spots: [])
    XCTAssertEqual(noHotel.first, "还没订住宿，行程里这几天要住哪")
  }

  func testUnplannedSpotsAreCalledOut() {
    let none = TripChecks.gaps(stats { $0.spotCount = 0; $0.plannedCount = 0 },
                               includeMoney: true, spots: [])
    XCTAssertTrue(none.contains("还没排行程，去搜几个地点加进来"))

    let stuck = TripChecks.gaps(stats { $0.spotCount = 4; $0.plannedCount = 0 },
                                includeMoney: true, spots: [])
    XCTAssertTrue(stuck.contains("4 个地点还在待规划里，挪到某一天"))
  }

  func testMoneyOnlyInInternalVersion() {
    /* 对外版不出现「还没设预算」—— 自家事不该发给同行者 */
    let external = TripChecks.gaps(stats { $0.budget = 0 }, includeMoney: false, spots: [])
    XCTAssertTrue(external.isEmpty)

    let internalNoBudget = TripChecks.gaps(stats { $0.budget = 0 }, includeMoney: true, spots: [])
    XCTAssertEqual(internalNoBudget, ["还没给这次行程设预算"])

    let over = TripChecks.gaps(stats { $0.budget = 5000; $0.spent = 6200 },
                               includeMoney: true, spots: [])
    XCTAssertEqual(over, ["预算已超支 ¥1,200"])
  }

  func testPackingProgress() {
    let empty = TripChecks.gaps(stats { $0.packTotal = 0; $0.packed = 0 },
                                includeMoney: true, spots: [])
    XCTAssertTrue(empty.contains("打包清单是空的，套个模板更快"))

    let partial = TripChecks.gaps(stats { $0.packTotal = 7; $0.packed = 3 },
                                  includeMoney: true, spots: [])
    XCTAssertTrue(partial.contains("还有 4 件物品没打包"))
  }

  func testConflictingDaysNeedTwoDifferentCities() {
    let spots = [
      spot("a", day: 2, city: "京都"),
      spot("b", day: 2, city: "大阪"),
      spot("c", day: 3, city: "奈良"),
      spot("d", day: 3, city: "奈良"),   // 同城两次不算冲突
      spot("e", day: 0, city: "神户")    // 待规划不参与
    ]
    let conflicts = TripChecks.conflictingDays(spots)
    XCTAssertEqual(conflicts.count, 1)
    XCTAssertEqual(conflicts.first?.day, 2)
    XCTAssertEqual(conflicts.first?.cities, ["京都", "大阪"])
  }

  func testConflictsComeFirst() {
    let spots = [spot("a", day: 1, city: "京都"), spot("b", day: 1, city: "大阪")]
    let gaps = TripChecks.gaps(stats { $0.hotelCount = 0; $0.transportCount = 0 },
                               includeMoney: true, spots: spots)
    XCTAssertTrue(gaps.first?.hasPrefix("第 1 天排了") ?? false,
                  "最要紧的那条排在最前，别沉在五行以后")
  }

  func testStatsFromTripUsesFlightAndTrainOnly() {
    let trip = TripView(raw: .object([
      "id": .string("t1"), "name": .string("关西"),
      "start": .string("2026-12-20"), "end": .string("2026-12-23"),
      "budget": .number(8000),
      "spots": .array([
        .object(["id": .string("s1"), "name": .string("a"), "day": .number(1)]),
        .object(["id": .string("s2"), "name": .string("b"), "day": .number(0)])
      ])
    ]))
    let bookings: [AnyJSON] = [
      .object(["cat": .string("flight")]),
      .object(["cat": .string("train")]),
      .object(["cat": .string("rideshare")]),   // 顺风车不算订了交通
      .object(["cat": .string("hotel")])
    ]
    let packing = [
      PackingItem(raw: .object(["id": .string("p1"), "name": .string("护照"), "done": .bool(true)])),
      PackingItem(raw: .object(["id": .string("p2"), "name": .string("充电器"), "done": .bool(false)]))
    ]
    let s = TripChecks.Stats.make(trip: trip, bookings: bookings, bills: [],
                                  packing: packing, spentInBase: 1200)
    XCTAssertEqual(s.transportCount, 2)
    XCTAssertEqual(s.hotelCount, 1)
    XCTAssertEqual(s.spotCount, 2)
    XCTAssertEqual(s.plannedCount, 1)
    XCTAssertEqual(s.packTotal, 2)
    XCTAssertEqual(s.packed, 1)
    XCTAssertEqual(s.budget, 8000)
    XCTAssertEqual(s.spent, 1200)
  }
}
