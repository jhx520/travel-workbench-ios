import XCTest
@testable import TravelKit

final class SettlementTests: XCTestCase {

  /* ---------- 构造工具 ---------- */
  private func person(_ id: String, _ name: String, share: Bool = true,
                      until: String = "", retired: Bool = false, group: String = "") -> Companion {
    Companion(id: id, name: name, share: share, until: until, retired: retired, group: group)
  }

  private func trip(companions: [Companion], groups: [ParticipantGroup] = []) -> TripView {
    let raw = AnyJSON.make([
      ("id", .string("t1")),
      ("name", .string("成都")),
      ("start", .string("2026-12-01")),
      ("end", .string("2026-12-05")),
      ("companions", .array(companions.map(\.raw))),
      ("groups", .array(groups.map { g in
        AnyJSON.make([
          ("id", .string(g.id)),
          ("name", .string(g.name)),
          ("members", .array(g.members.map { .string($0) }))
        ])
      }))
    ])
    return TripView(raw: raw)
  }

  private func bill(_ id: String, date: String, amount: Double,
                    paidBy payer: String, participants: [String]) -> BillView {
    BillView(raw: AnyJSON.make([
      ("id", .string(id)),
      ("tripId", .string("t1")),
      ("date", .string(date)),
      ("amount", .number(amount)),
      ("payer", .string(payer)),
      ("participants", .array(participants.map { .string($0) }))
    ]))
  }

  /* ---------- 1. 余数分给前面几个人 ---------- */
  func testRemainderGoesToFirstPeople() {
    let t = trip(companions: [person("a", "小贾"), person("b", "xicheng"), person("c", "阿May")])
    let bills = [bill("b1", date: "2026-12-01", amount: 100, paidBy: "a", participants: [])]
    let r = Settlement.settle(trip: t, bills: bills)

    XCTAssertTrue(r.ready)
    XCTAssertEqual(r.totalCents, 10000)
    XCTAssertEqual(r.billCount, 1)
    XCTAssertEqual(r.fallbackCount, 1, "参与人留空 = 全员均摊")

    /* 10000 / 3 = 3333 余 1 -> 第一个人多一分 */
    XCTAssertEqual(r.people.map(\.owedCents), [3334, 3333, 3333])
    XCTAssertEqual(r.people[0].paidCents, 10000)
    XCTAssertEqual(r.people.map(\.netCents), [6666, -3333, -3333])
    XCTAssertEqual(r.perCapitaCents, 3333)

    XCTAssertEqual(r.transfers.count, 2)
    XCTAssertEqual(r.transfers.reduce(0) { $0 + $1.cents }, 6666)
    XCTAssertTrue(r.transfers.allSatisfy { $0.toName == "小贾" })
  }

  /* ---------- 2. 分组：只在组与组之间转账 ---------- */
  func testGroupCollapsesInternalTransfers() {
    let t = trip(
      companions: [person("a", "小贾"), person("b", "太太"), person("c", "老张")],
      groups: [ParticipantGroup(id: "g1", name: "家人", members: ["a", "b"])]
    )
    let bills = [bill("b1", date: "2026-12-02", amount: 90, paidBy: "a", participants: [])]
    let r = Settlement.settle(trip: t, bills: bills)

    XCTAssertTrue(r.hasGroups)
    XCTAssertEqual(r.entities.count, 2)

    /* 家人组净 +3000，老张 -3000，组内不落转账 */
    XCTAssertEqual(r.transfers.count, 1)
    XCTAssertEqual(r.transfers[0].fromName, "老张")
    XCTAssertEqual(r.transfers[0].toName, "家人")
    XCTAssertEqual(r.transfers[0].cents, 3000)
  }

  /* ---------- 3. 已退出的人：历史垫付不能凭空消失 ---------- */
  func testRetiredPersonKeepsHistoricalMoney() {
    let t = trip(companions: [person("a", "小贾"), person("d", "中途退出", retired: true)])
    let bills = [
      bill("b1", date: "2026-12-01", amount: 10, paidBy: "d", participants: ["a"])
    ]
    let r = Settlement.settle(trip: t, bills: bills)

    XCTAssertEqual(r.totalCents, 1000)
    let d = r.people.first { $0.id == "d" }
    XCTAssertEqual(d?.paidCents, 1000)
    XCTAssertEqual(d?.netCents, 1000, "垫的钱要能要回来")
    XCTAssertFalse(r.transfers.isEmpty)
  }

  /* ---------- 4. until：退出日之后的新账单不再算 TA ---------- */
  func testUntilStopsSharingAfterDate() {
    let t = trip(companions: [person("a", "小贾"), person("b", "中途加入", until: "2026-12-02")])
    let bills = [bill("b1", date: "2026-12-04", amount: 20, paidBy: "a", participants: [])]
    let r = Settlement.settle(trip: t, bills: bills)

    let b = r.people.first { $0.id == "b" }
    XCTAssertEqual(b?.owedCents, 0, "12-04 的账单不该摊到 12-02 就退出的人")
    let a = r.people.first { $0.id == "a" }
    XCTAssertEqual(a?.owedCents, 2000)
  }

  /* ---------- 5. share=false：仅同行，不参与分摊 ---------- */
  func testCompanionWithoutShareIsExcluded() {
    let t = trip(companions: [person("a", "小贾"), person("k", "小孩", share: false)])
    let bills = [bill("b1", date: "2026-12-01", amount: 30, paidBy: "a", participants: [])]
    let r = Settlement.settle(trip: t, bills: bills)

    XCTAssertEqual(r.shareCount, 1)
    XCTAssertEqual(r.people.first { $0.id == "k" }?.owedCents, 0)
    XCTAssertEqual(r.people.first { $0.id == "a" }?.owedCents, 3000)
  }

  /* ---------- 6. 没有账单时不该崩 ---------- */
  func testEmptyBills() {
    let t = trip(companions: [person("a", "小贾")])
    let r = Settlement.settle(trip: t, bills: [])
    XCTAssertFalse(r.ready)
    XCTAssertEqual(r.totalCents, 0)
    XCTAssertTrue(r.transfers.isEmpty)
  }
}
