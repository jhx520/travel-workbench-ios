import XCTest
@testable import TravelKit

/* ============================================================
 * 行程规划（地点）的测试
 *
 * 这一块最容易错的地方不是「能不能排」，而是**排完写回去别人能不能读**：
 *   · day = 0 是待规划，不能当成「第 0 天」排到最前面；
 *   · 数组顺序就是当天顺序，归一化必须稳定，否则同一天会随机打乱；
 *   · 地点挂在 trip.spots 上，未知字段（notes / custom / tags）不能被抹掉。
 * ============================================================ */

final class SpotsTests: XCTestCase {

  private func spot(_ id: String, _ name: String, day: Int, lat: Double? = nil, lng: Double? = nil) -> SpotView {
    var raw: [String: AnyJSON] = [
      "id": .string(id),
      "name": .string(name),
      "day": .number(Double(day))
    ]
    if let lat { raw["lat"] = .number(lat) }
    if let lng { raw["lng"] = .number(lng) }
    return SpotView(raw: .object(raw))
  }

  private func names(_ spots: [SpotView]) -> [String] { spots.map(\.name) }

  /* ---------- 读 ---------- */

  func testReadsNestedSpotsFromTrip() {
    let trip = AnyJSON.object([
      "id": .string("t1"),
      "name": .string("京都"),
      "spots": .array([
        .object(["id": .string("sp1"), "name": .string("清水寺"),
                 "city": .string("京都"), "day": .number(1),
                 "lat": .number(34.9948), "lng": .number(135.7850)]),
        .object(["id": .string("sp2"), "name": .string("伏见稻荷"),
                 "day": .number(0)])
      ])
    ])
    let spots = SpotPlan.spots(in: trip)
    XCTAssertEqual(spots.count, 2)
    XCTAssertEqual(spots[0].day, 1)
    XCTAssertTrue(spots[0].located)
    XCTAssertEqual(spots[0].subtitle, "京都")
    XCTAssertFalse(spots[1].located, "没有坐标的地点不该被地图当成有效点")
  }

  func testZeroCoordinateIsNotLocated() {
    /* 0,0 是大西洋上的一个点。网页版 hasXY 也把 0 当缺失，
       这里必须一致 —— 否则地图会飞到几内亚湾。 */
    XCTAssertFalse(spot("a", "A", day: 1, lat: 0, lng: 0).located)
    XCTAssertTrue(spot("a", "A", day: 1, lat: 35.0, lng: 139.0).located)
  }

  /* ---------- 分组 ---------- */

  func testGroupsPutUnplannedLast() {
    let list = [
      spot("a", "待定", day: 0),
      spot("b", "第二天", day: 2),
      spot("c", "第一天", day: 1)
    ]
    let groups = SpotPlan.groups(list)
    XCTAssertEqual(groups.map(\.day), [1, 2, 0])
    XCTAssertEqual(names(groups[2].spots), ["待定"])
  }

  func testNormalizeKeepsOrderWithinSameDay() {
    /* 稳定排序：同一天里谁先谁后不能因为排序被打乱 */
    let list = [
      spot("a", "一", day: 2),
      spot("b", "二", day: 1),
      spot("c", "三", day: 2),
      spot("d", "四", day: 2)
    ]
    XCTAssertEqual(names(SpotPlan.normalized(list)), ["二", "一", "三", "四"])
  }

  /* ---------- 当天内重排 ---------- */

  func testMoveWithinDayFollowsOnMoveSemantics() {
    /* SwiftUI 的 onMove(from:[0], to:2) 意思是「插到第二位之前」，
       也就是 [a,b,c] → [b,a,c]。这里自己实现了一份，语义必须一致。 */
    let list = [spot("a", "a", day: 1), spot("b", "b", day: 1), spot("c", "c", day: 1)]
    let moved = SpotPlan.move(list, day: 1, from: IndexSet(integer: 0), to: 2)
    XCTAssertEqual(names(moved), ["b", "a", "c"])
  }

  func testMoveWithinDayDoesNotTouchOtherDays() {
    let list = [
      spot("a", "d1-a", day: 1),
      spot("b", "d2-a", day: 2),
      spot("c", "d1-b", day: 1),
      spot("d", "d2-b", day: 2)
    ]
    /* day 1 里是 [a, c]，把它们对调 */
    let moved = SpotPlan.move(list, day: 1, from: IndexSet(integer: 0), to: 2)
    XCTAssertEqual(names(moved), ["c", "a", "b", "d"], "同一天的顺序变了，但天与天之间不能交叉")
    XCTAssertEqual(moved.map(\.day), [1, 1, 2, 2], "写回去必须还是「先按天」")
  }

  /* ---------- 跨天挪 ---------- */

  func testMoveToAnotherDayAtPosition() {
    let list = [
      spot("a", "d1-a", day: 1),
      spot("b", "d2-a", day: 2),
      spot("c", "d2-b", day: 2)
    ]
    let moved = SpotPlan.move(list, id: "a", toDay: 2, at: 1)
    XCTAssertEqual(moved.map(\.day), [2, 2, 2])
    XCTAssertEqual(names(moved), ["b", "a", "c"], "挪到第 2 天第 1 位，落在 b 后面、c 前面")
  }

  func testMoveBackToUnplanned() {
    let list = [spot("a", "d1-a", day: 1), spot("b", "d1-b", day: 1)]
    let moved = SpotPlan.move(list, id: "a", toDay: 0)
    XCTAssertEqual(moved.last?.day, 0, "待规划永远沉在最后")
    XCTAssertEqual(names(moved), ["b", "a"])
  }

  func testMoveUnknownIdIsNoop() {
    let list = [spot("a", "a", day: 1)]
    XCTAssertEqual(SpotPlan.move(list, id: "nope", toDay: 3), list)
  }

  /* ---------- 写回 ---------- */

  func testReplacingWritesNormalizedArrayIntoUnknownTrip() {
    var trip = AnyJSON.object([
      "id": .string("t1"),
      "name": .string("京都"),
      "wx": .object(["color": .string("#abcdef")])
    ])
    let list = [spot("b", "第二", day: 2), spot("a", "第一", day: 1)]
    trip = SpotPlan.replacing(list, in: trip)

    let read = SpotPlan.spots(in: trip)
    XCTAssertEqual(names(read), ["第一", "第二"], "写回去要按天排好")
    XCTAssertEqual(trip["wx"]?["color"]?.textValue, "#abcdef", "行程上别的字段不能丢")
  }

  func testClampedPullsOutOfRangeSpotsBackToUnplanned() {
    let list = [spot("a", "第 7 天", day: 7), spot("b", "第 2 天", day: 2)]
    let fixed = SpotPlan.clamped(list, days: 3)
    XCTAssertEqual(fixed.first { $0.id == "a" }?.day, 0)
    XCTAssertEqual(fixed.first { $0.id == "b" }?.day, 2)
  }

  /* ---------- 去重 ---------- */

  func testDuplicateNameIsBlockedButSelfIsAllowed() {
    let list = [spot("a", "清水寺", day: 1)]
    XCTAssertTrue(SpotPlan.contains(name: "清水寺", in: list))
    XCTAssertTrue(SpotPlan.contains(name: " 清水寺 ", in: list), "手输多打了空格也算重复")
    XCTAssertFalse(SpotPlan.contains(name: "清水寺", in: list, except: "a"), "编辑自己不算重复")
    XCTAssertFalse(SpotPlan.contains(name: "金阁寺", in: list))
  }

  /* ---------- 草稿 ---------- */

  func testDraftWritesEveryContractKey() {
    let draft = SpotDraft(name: "  清水寺 ", city: "京都", day: 2, price: 400)
    let json = draft.json
    for key in ["id", "sid", "name", "city", "note", "price", "photo",
                "cover", "lng", "lat", "notes", "day", "addedAt"] {
      XCTAssertNotNil(json[key], "网页版读的是这些键，少一个就是 undefined：\(key)")
    }
    XCTAssertEqual(json["name"]?.textValue, "清水寺", "名字要 trim")
    XCTAssertEqual(json["price"]?.doubleValue, 400)
    XCTAssertEqual(json["notes"]?.arrayValue?.count, 0)
    XCTAssertTrue(json["lng"]?.isNull ?? false, "没有坐标要写 null，不能写 0")
  }

  func testDraftEditingKeepsIdAndUnknownFields() {
    let existing = AnyJSON.object([
      "id": .string("sp9"),
      "name": .string("旧名字"),
      "day": .number(1),
      "addedAt": .string("2026-01-01"),
      "custom": .bool(true),
      "notes": .array([.object(["url": .string("https://x")])])
    ])
    let draft = SpotDraft(editing: SpotView(raw: existing))
    XCTAssertEqual(draft.id, "sp9")
    XCTAssertEqual(draft.addedAt, "2026-01-01")

    draft.name = "新名字"
    let merged = draft.applied(to: existing)
    XCTAssertEqual(merged["name"]?.textValue, "新名字")
    XCTAssertEqual(merged["custom"]?.boolValue, true, "网页版塞的字段不能被编辑抹掉")
    XCTAssertEqual(merged["notes"]?.arrayValue?.count, 1, "改个名字不能把收藏的笔记抹了")
  }

  func testDraftWithoutNameIsInvalid() {
    XCTAssertFalse(SpotDraft(name: "   ").isValid)
    XCTAssertTrue(SpotDraft(name: "金阁寺").isValid)
  }
}
