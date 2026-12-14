import XCTest
@testable import TravelKit

final class PayloadMergeTests: XCTestCase {

  private func trip(_ id: String, _ name: String, extra: [String: AnyJSON] = [:]) -> AnyJSON {
    var base = AnyJSON.make([
      ("id", .string(id)),
      ("name", .string(name)),
      ("start", .string("2026-12-01")),
      ("end", .string("2026-12-05"))
    ])
    for (k, v) in extra { base = base.setting(k, v) }
    return base
  }

  private func doc(_ trips: [AnyJSON]) -> PayloadDocument {
    PayloadDocument.with(trips: trips)
  }

  /* 两边各改各的行程：都要保住，不该算冲突 */
  func testConcurrentEditsOnDifferentTripsBothSurvive() {
    let base = doc([trip("t1", "成都"), trip("t2", "西安")])
    let local = doc([trip("t1", "成都·改"), trip("t2", "西安")])
    let remote = doc([trip("t1", "成都"), trip("t2", "西安·改")])

    let out = PayloadMerge.merge(base: base, local: local, remote: remote)
    let names = out.document.trips.map { "\($0.id):\($0.name)" }

    XCTAssertTrue(out.conflicts.isEmpty)
    XCTAssertEqual(names, ["t1:成都·改", "t2:西安·改"])
  }

  /* 同一行程两边都改：本地优先，并留下一条冲突 */
  func testSameTripConflictKeepsLocalAndReports() {
    let base = doc([trip("t1", "成都")])
    let local = doc([trip("t1", "成都·本地")])
    let remote = doc([trip("t1", "成都·远端")])

    let out = PayloadMerge.merge(base: base, local: local, remote: remote)

    XCTAssertEqual(out.document.trips.first?.name, "成都·本地")
    XCTAssertEqual(out.conflicts.count, 1)
    XCTAssertEqual(out.conflicts.first?.itemId, "t1")
    XCTAssertEqual(out.conflicts.first?.collection, "trips")
  }

  /* 远端删除、本地没动：跟着删 */
  func testRemoteDeletionAppliesWhenLocalUntouched() {
    let base = doc([trip("t1", "成都")])
    let local = doc([trip("t1", "成都")])
    let remote = doc([])

    let out = PayloadMerge.merge(base: base, local: local, remote: remote)
    XCTAssertTrue(out.document.trips.isEmpty)
    XCTAssertTrue(out.conflicts.isEmpty)
  }

  /* 本地新建 + 远端新建：都在 */
  func testBothSidesAddDifferentItems() {
    let base = doc([])
    let local = doc([trip("t1", "成都")])
    let remote = doc([trip("t2", "西安")])

    let out = PayloadMerge.merge(base: base, local: local, remote: remote)
    XCTAssertEqual(Set(out.document.trips.map(\.id)), ["t1", "t2"])
  }

  /* 关键回归：没建模的字段不能在合并 / 回写时丢掉 */
  func testUnknownFieldsArePreserved() {
    let wx = AnyJSON.make([("days", .array([.number(21), .number(18)]))])
    let base = doc([trip("t1", "成都", extra: ["wx": wx])])
    let local = doc([trip("t1", "成都", extra: ["wx": wx])])
    let remote = doc([trip("t1", "成都", extra: ["wx": wx])])

    let out = PayloadMerge.merge(base: base, local: local, remote: remote)
    let first = out.document.trips[0]
    XCTAssertEqual(first.raw["wx"]?["days"]?.arrayValue?.count, 2)
  }

  /* 空 base（首次同步）时，以远端为准，本地新增保留 */
  func testNilBaseActsAsFirstSync() {
    let local = doc([trip("t1", "成都")])
    let remote = doc([trip("t2", "西安")])

    let out = PayloadMerge.merge(base: nil, local: local, remote: remote)
    XCTAssertEqual(Set(out.document.trips.map(\.id)), ["t1", "t2"])
  }

  /* settings 浅合并：不同键互不覆盖 */
  func testSettingsShallowMerge() {
    var base = PayloadDocument()
    base.settings = ["a": .string("1"), "b": .string("1")]
    var local = PayloadDocument()
    local.settings = ["a": .string("2"), "b": .string("1")]
    var remote = PayloadDocument()
    remote.settings = ["a": .string("1"), "b": .string("2")]

    let out = PayloadMerge.merge(base: base, local: local, remote: remote)
    XCTAssertEqual(out.document.settings["a"]?.stringValue, "2")
    XCTAssertEqual(out.document.settings["b"]?.stringValue, "2")
  }
}

final class AnyJSONTests: XCTestCase {

  /* 数字 1 不能被解码成 true（老数据里 share / day 存在数字形态） */
  func testNumberDoesNotBecomeBool() throws {
    let json = #"{"day":1,"share":0}"#.data(using: .utf8)!
    let value = try JSONDecoder().decode(AnyJSON.self, from: json)
    XCTAssertEqual(value["day"]?.intValue, 1)
    XCTAssertEqual(value["share"]?.intValue, 0)
  }

  /* 编解码一轮后内容不变 */
  func testRoundTrip() throws {
    let original = #"{"id":"t1","name":"成都","n":3,"ok":true,"tags":["a"],"nested":{"x":null}}"#
      .data(using: .utf8)!
    let value = try JSONDecoder().decode(AnyJSON.self, from: original)
    let again = try JSONEncoder().encode(value)
    let back = try JSONDecoder().decode(AnyJSON.self, from: again)
    XCTAssertEqual(value, back)
  }

  /* 集合级结构补齐：缺的集合要补成空数组，否则 PUT 上去服务端少键 */
  func testNormalizeFillsCollections() {
    let doc = PayloadDocument(root: ["trips": .array([])])
    for key in PayloadDocument.Collections.all {
      XCTAssertNotNil(doc.root[key]?.arrayValue, "\(key) 应被补齐")
    }
    XCTAssertNotNil(doc.root["settings"]?.objectValue)
  }

  func testTripDaysInclusive() {
    XCTAssertEqual(TripClock.days(start: "2026-12-01", end: "2026-12-05"), 5)
    XCTAssertEqual(TripClock.days(start: "2026-12-01", end: "2026-12-01"), 1)
    XCTAssertEqual(TripClock.days(start: "", end: "2026-12-01"), 0)
    XCTAssertEqual(TripClock.dayIndex(start: "2026-12-01", end: "2026-12-05", date: "2026-12-03"), 3)
    XCTAssertNil(TripClock.dayIndex(start: "2026-12-01", end: "2026-12-05", date: "2026-12-09"))
  }

  func testMoneyFormatting() {
    XCTAssertEqual(Money.yuan(cents: 186202), "¥1,862.02")
    XCTAssertEqual(Money.yuan(cents: -3333), "-¥33.33")
    XCTAssertEqual(Money.yuan(cents: 5), "¥0.05")
  }
}
