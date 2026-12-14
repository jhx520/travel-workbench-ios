import XCTest
@testable import TravelKit

/* ============================================================
 * 写入层的回归测试
 *
 * 这些用例守的是「字段名与量纲」—— 一旦跟网页版对不上，
 * 数据不会报错，只会静默错掉：汇率乘错一个量级、余数分给错的人、
 * 或者一次保存就抹掉手机上设的分组。
 * 云端构建第一步就跑 swift test，所以这些错在打包前会被拦下来。
 * ============================================================ */

final class CurrencyTests: XCTestCase {

  func testBaseCurrencyReadsCurrencyKey() {
    /* 网页版的字段叫 settings.currency，不是 baseCurrency。
       读错键名的话，本位币永远是 CNY，外币账单全都换算错。 */
    let settings: [String: AnyJSON] = [
      "currency": .string("USD"),
      "rates": .object(["USD": .number(7.2)])
    ]
    XCTAssertEqual(Currency.base(settings), "USD")
    XCTAssertEqual(Currency.base([:]), "CNY")
    XCTAssertEqual(Currency.base(["currency": .string("XXX")]), "CNY")
  }

  func testRatesMergeWithDefaults() {
    /* settings.rates 只覆盖指定币种，其余仍走 DEFAULT_RATES —— 不是替换 */
    let settings: [String: AnyJSON] = [
      "rates": .object(["USD": .number(7.2)])
    ]
    let rates = Currency.rates(settings)
    XCTAssertEqual(rates["USD"]!, 7.2, accuracy: 0.0001)
    XCTAssertEqual(rates["JPY"]!, 0.047, accuracy: 0.0001)
    XCTAssertEqual(rates["CNY"]!, 1.0, accuracy: 0.0001)
  }

  func testRateFallsBackWhenMissing() {
    XCTAssertEqual(Currency.rate("CNY", [:]), 1)
    XCTAssertEqual(Currency.rate("USD", [:]), 7.10, accuracy: 0.0001)
    XCTAssertEqual(Currency.rate("VND", [:]), 0.00028, accuracy: 1e-9)
  }

  func testFxBetweenTwoForeignCurrencies() {
    /* 本位币是 USD 时记一笔日元：fx = rate(JPY)/rate(USD) */
    let rates = Currency.defaultRates
    let fx = Currency.fx("JPY", rates, base: "USD")
    XCTAssertEqual(fx, 0.047 / 7.10, accuracy: 1e-9)
    XCTAssertEqual(Currency.fx("USD", rates, base: "USD"), 1)
  }
}

final class BillDraftTests: XCTestCase {

  private let cnySettings: [String: AnyJSON] = [
    "currency": .string("CNY"),
    "rates": .object(["CNY": .number(1), "USD": .number(7.10)])
  ]

  func testCnyBillKeepsAmountAndFxOne() {
    let draft = BillDraft(date: "2026-12-05", category: "餐饮", amount: 88.5,
                          currency: "CNY", settings: cnySettings, tripId: "t_1",
                          participants: ["a", "b"], payer: "a")
    XCTAssertEqual(draft.amount, 88.5, accuracy: 0.001)
    XCTAssertEqual(draft.fx, 1, accuracy: 0.000001)
    XCTAssertEqual(draft.cny, 88.5, accuracy: 0.001)
    XCTAssertEqual(draft.note, "餐饮支出")
    XCTAssertTrue(draft.id.hasPrefix("bill_"))
  }

  func testForeignBillConvertsToBase() {
    let draft = BillDraft(date: "2026-12-05", category: "交通", amount: 10,
                          currency: "USD", settings: cnySettings)
    XCTAssertEqual(draft.fx, 7.10, accuracy: 0.000001)
    XCTAssertEqual(draft.cny, 71.0, accuracy: 0.001)
  }

  func testNoteTruncatedTo60() {
    let long = String(repeating: "长", count: 100)
    let draft = BillDraft(date: "2026-12-05", category: "购物", amount: 1,
                          currency: "CNY", note: long, settings: cnySettings)
    XCTAssertEqual(draft.note.count, 60)
  }

  func testTripIdNullWhenNoTrip() {
    /* 网页版用 null 表示「不属于任何行程」，空字符串会被当成某个 id */
    let draft = BillDraft(date: "2026-12-05", category: "其他", amount: 1,
                          currency: "CNY", settings: cnySettings)
    XCTAssertEqual(draft.json["tripId"], AnyJSON.null)
  }

  func testJsonCarriesEveryFieldWebWrites() {
    let draft = BillDraft(date: "2026-12-05", category: "门票", amount: 120,
                          currency: "JPY", settings: cnySettings, tripId: "t_9",
                          participants: ["a"], payer: "a")
    let keys = Set((draft.json.objectValue ?? [:]).keys)
    XCTAssertEqual(keys, ["id", "date", "cat", "amount", "cur", "fx",
                          "cny", "note", "tripId", "participants", "payer"])
    XCTAssertEqual(draft.json["cat"]?.textValue, "门票")
  }

  func testJsonRoundTripsIntoBillView() throws {
    let draft = BillDraft(date: "2026-12-05", category: "住宿", amount: 320,
                          currency: "CNY", settings: cnySettings, tripId: "t_2",
                          participants: ["a", "b"], payer: "b")
    let data = try JSONEncoder().encode(draft.json)
    let back = try JSONDecoder().decode(AnyJSON.self, from: data)
    let view = BillView(raw: back)
    XCTAssertEqual(view.category, "住宿")
    XCTAssertEqual(view.amount, 320, accuracy: 0.001)
    XCTAssertEqual(view.participants, ["a", "b"])
    XCTAssertEqual(view.payer, "b")
    XCTAssertEqual(view.tripId, "t_2")
    XCTAssertEqual(view.centsInBase(rates: Currency.defaultRates, base: "CNY"), 32000)
  }

  func testCategoriesIncludeUserDefined() {
    let settings: [String: AnyJSON] = [
      "budgetCats": .array([
        .object(["name": .string("宠物"), "color": .string("#123456")]),
        .object(["name": .string("交通"), "color": .string("#ffffff")])
      ])
    ]
    let list = BillCategory.resolve(settings)
    XCTAssertEqual(list.count, 7)                       // 6 内置 + 1 自建
    XCTAssertEqual(BillCategory.colorHex(of: "宠物", in: list), "#123456")
    XCTAssertEqual(BillCategory.colorHex(of: "交通", in: list), "#3b82f6")   // 重名以内置为准
  }
}

final class TripDraftTests: XCTestCase {

  func testFillsEndFromStart() {
    let draft = TripDraft(name: "京都", start: "2026-12-01", days: 5)
    let json = draft.apply(to: nil)
    XCTAssertEqual(json["start"]?.textValue, "2026-12-01")
    XCTAssertEqual(json["end"]?.textValue, "2026-12-05")
    XCTAssertEqual(json["days"]?.intValue, 5)
  }

  func testFillsStartFromEnd() {
    let draft = TripDraft(name: "京都", end: "2026-12-05", days: 5)
    let json = draft.apply(to: nil)
    XCTAssertEqual(json["start"]?.textValue, "2026-12-01")
  }

  func testRecomputesDaysFromRange() {
    /* 表单里天数可能跟日期区间不一致，落盘以区间为准（含首尾） */
    let draft = TripDraft(name: "京都", start: "2026-12-01", end: "2026-12-10", days: 3)
    let json = draft.apply(to: nil)
    XCTAssertEqual(json["days"]?.intValue, 10)
  }

  func testBothEmptyStaysEmpty() {
    let draft = TripDraft(name: "待定", days: 7)
    let json = draft.apply(to: nil)
    XCTAssertEqual(json["start"]?.textValue, "")
    XCTAssertEqual(json["end"]?.textValue, "")
    XCTAssertEqual(json["days"]?.intValue, 7)
  }

  func testBudgetRoundedToWholeYuan() {
    let draft = TripDraft(name: "京都", budget: 3200.6)
    XCTAssertEqual(draft.apply(to: nil)["budget"]?.doubleValue, 3201)
  }

  func testPeopleCountsOnlyLiveCompanions() {
    let draft = TripDraft(name: "京都", companions: [
      Companion(id: "a", name: "老张"),
      Companion(id: "b", name: "小李"),
      Companion(id: "c", name: "小王", retired: true)
    ])
    XCTAssertEqual(draft.apply(to: nil)["people"]?.intValue, 2)
  }

  func testGroupWrittenToBothPlaces() {
    /* trip.groups 给网页版读，companion.group 给旧版手机读 —— 两处都得写 */
    let draft = TripDraft(
      name: "京都",
      companions: [Companion(id: "a", name: "老张"), Companion(id: "b", name: "小李")],
      groups: [ParticipantGroup(id: "g1", name: "老张家", members: ["a", "b"])]
    )
    let json = draft.apply(to: nil)
    let comps = json["companions"]?.arrayValue ?? []
    XCTAssertEqual(comps.count, 2)
    XCTAssertEqual(comps[0]["group"]?.textValue, "老张家")
    XCTAssertEqual(comps[1]["group"]?.textValue, "老张家")
    XCTAssertEqual(json["groups"]?.arrayValue?.count, 1)
    XCTAssertEqual(json["groups"]?.arrayValue?.first?["name"]?.textValue, "老张家")
  }

  func testEditKeepsUnknownFieldsAndId() {
    let existing = AnyJSON.object([
      "id": .string("t_keep"),
      "name": .string("旧名字"),
      "spent": .number(1234),
      "days": .number(3),
      "wx": .object(["color": .string("#abcdef")])
    ])
    let json = TripDraft(id: "t_keep", name: "新名字").apply(to: existing)
    XCTAssertEqual(json["id"]?.textValue, "t_keep")
    XCTAssertEqual(json["name"]?.textValue, "新名字")
    XCTAssertEqual(json["spent"]?.doubleValue, 1234)
    XCTAssertEqual(json["wx"]?["color"]?.textValue, "#abcdef")
  }

  func testNewTripGetsId() {
    let json = TripDraft(name: "新行程").apply(to: nil)
    XCTAssertTrue((json["id"]?.textValue ?? "").hasPrefix("trip_"))
  }
}

final class PackingWriteTests: XCTestCase {

  func testToggleKeepsOtherFields() {
    let raw = AnyJSON.object([
      "id": .string("p1"),
      "name": .string("护照"),
      "cat": .string("doc"),
      "done": .bool(false),
      "tripId": .string("t1"),
      "custom": .string("别丢")
    ])
    let toggled = PackingItem(raw: raw).toggled()
    XCTAssertEqual(toggled["done"]?.boolValue, true)
    XCTAssertEqual(toggled["custom"]?.textValue, "别丢")
  }

  func testDefaultCategoryIsLife() {
    let raw = AnyJSON.object(["id": .string("p1"), "name": .string("牙刷")])
    XCTAssertEqual(PackingItem(raw: raw).cat, "life")
  }

  func testDocumentUpdateLeavesUnknownFields() {
    var doc = PayloadDocument.with(trips: [], bills: [
      AnyJSON.object([
        "id": .string("b1"),
        "amount": .number(10),
        "cny": .number(10),
        "srcBooking": .string("bk_1")
      ])
    ])
    doc.update(PayloadDocument.Collections.bills, id: "b1") { $0.setting("amount", .number(20)) }
    let bill = doc.item(PayloadDocument.Collections.bills, id: "b1")
    XCTAssertEqual(bill?["amount"]?.doubleValue, 20)
    XCTAssertEqual(bill?["srcBooking"]?.textValue, "bk_1")
  }
}
