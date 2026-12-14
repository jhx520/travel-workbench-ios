import Foundation
import Observation
import TravelKit

/* ============================================================
 * AppModel + 写入
 *
 * 所有改动都走同一条路：改本地 doc（立刻可见）→ push()（后台同步）。
 * 不做「等服务器返回再刷新界面」—— 弱网下手机会像卡死一样。
 * 推送失败时界面已经改好了，状态条标成「待同步」，下次刷新再合并。
 *
 * 409 的处理在 push() 里：三方合并后重推一次，冲突数写进 conflictCount。
 * 所以这里的写方法都不需要自己判断版本号。
 * ============================================================ */

@MainActor
extension AppModel {

  /* ---------- 账单 ---------- */

  /// 新增或修改一笔。传进来的 draft 已有 id 就是改，没有就是加。
  @discardableResult
  func saveBill(_ draft: BillDraft) async -> String {
    let id = draft.id.isEmpty ? UID.next("bill") : draft.id
    var item = draft.json
    item = item.setting("id", .string(id))
    doc.upsert(PayloadDocument.Collections.bills, id: id, item)
    await push()
    return id
  }

  /// 只改金额：网页版双击金额单元格就是这个行为，顺带把 cny 重算写死
  func updateBillAmount(id: String, amount: Double) async {
    doc.update(PayloadDocument.Collections.bills, id: id) { raw in
      let cur = raw["cur"]?.textValue ?? ""
      let base = baseCurrency
      let cny = Currency.round2(Currency.cny(Currency.round2(amount), code: cur, rates, base: base))
      return raw
        .setting("amount", .number(Currency.round2(amount)))
        .setting("cny", .number(cny))
    }
    await push()
  }

  func deleteBill(id: String) async {
    doc.remove(PayloadDocument.Collections.bills, id: id)
    await push()
  }

  /* ---------- 打包清单 ---------- */

  @discardableResult
  func addPackingItem(name: String, cat: String = "life", tripId: String = "") async -> String {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return "" }
    let item = PackingItem(raw: AnyJSON.object([
      "id": .string(UID.next("pack")),
      "name": .string(String(trimmed.prefix(40))),
      "cat": .string(cat.isEmpty ? "life" : cat),
      "done": .bool(false),
      "tripId": .string(tripId)
    ]))
    doc.upsert(PayloadDocument.Collections.packing, id: item.id, item.json)
    await push()
    return item.id
  }

  func togglePacking(id: String) async {
    doc.update(PayloadDocument.Collections.packing, id: id) { raw in
      PackingItem(raw: raw).toggled()
    }
    await push()
  }

  func deletePackingItem(id: String) async {
    doc.remove(PayloadDocument.Collections.packing, id: id)
    await push()
  }

  /// 未勾选的挪到后面 —— 勾完的东西不占视线
  func packing(for tripId: String) -> [PackingItem] {
    let list = tripId.isEmpty
      ? doc.packing.filter { $0.tripId.isEmpty }
      : doc.packing.filter { $0.tripId == tripId }
    return list.sorted { lhs, rhs in
      if lhs.done != rhs.done { return !lhs.done }
      return false
    }
  }

  /* ---------- 行程 ---------- */

  @discardableResult
  func saveTrip(_ draft: TripDraft) async -> String {
    let existing = draft.id.isEmpty
      ? nil
      : doc.item(PayloadDocument.Collections.trips, id: draft.id)
    var item = draft.apply(to: existing)
    /* 天数缩了就把越界的地点收回待规划：留着「第 7 天」的卡片，
       点进去改的是不存在的日期，用户只能猜 */
    let days = item["days"]?.intValue ?? 0
    if days > 0 {
      let spots = SpotPlan.spots(in: item)
      if spots.contains(where: { $0.day > days }) {
        item = SpotPlan.replacing(SpotPlan.clamped(spots, days: days), in: item)
      }
    }
    let id = item["id"]?.textValue ?? UID.next("trip")
    doc.upsert(PayloadDocument.Collections.trips, id: id, item)
    await push()
    return id
  }

  func deleteTrip(id: String) async {
    doc.remove(PayloadDocument.Collections.trips, id: id)
    /* 行程没了，挂在它下面的账单和清单不该变成孤儿：
       网页版也是这个口径（按 tripId 一并清掉） */
    let bills = doc.bills.filter { $0.tripId == id }.map(\.id)
    for billId in bills {
      doc.remove(PayloadDocument.Collections.bills, id: billId)
    }
    let packs = doc.packing.filter { $0.tripId == id }.map(\.id)
    for packId in packs {
      doc.remove(PayloadDocument.Collections.packing, id: packId)
    }
    await push()
  }

  /* ---------- 行程规划（地点） ----------

     地点是**内嵌在行程上的**（trip.spots），没有独立集合。
     所以每次改动都是「改数组 → 整条 trip 写回」，不新建集合：
     网页版读的就是这个位置，另起炉灶等于两端各存一份。 */

  func spots(in tripId: String) -> [SpotView] {
    guard !tripId.isEmpty,
          let trip = doc.item(PayloadDocument.Collections.trips, id: tripId) else { return [] }
    return SpotPlan.spots(in: trip)
  }

  /// 写回时顺手归一化（先按天、再按卡片顺序），照抄网页版拖完的写法
  private func writeSpots(_ spots: [SpotView], tripId: String) {
    doc.update(PayloadDocument.Collections.trips, id: tripId) { raw in
      SpotPlan.replacing(spots, in: raw)
    }
  }

  /// 加一个地点。名字重复或没名字返回空串（网页版也是按 name 挡的）
  @discardableResult
  func addSpot(_ draft: SpotDraft, tripId: String) async -> String {
    guard draft.isValid, !tripId.isEmpty else { return "" }
    var list = spots(in: tripId)
    guard !SpotPlan.contains(name: draft.trimmedName, in: list) else { return "" }
    var item = draft
    if item.id.isEmpty { item.id = UID.next("sp") }
    list.append(SpotView(raw: item.json))
    writeSpots(list, tripId: tripId)
    await push()
    return item.id
  }

  /// 改一个地点：只覆盖草稿拥有的字段，网页版塞进来的 notes/custom 原样留着
  func updateSpot(_ draft: SpotDraft, tripId: String) async {
    guard draft.isValid, !tripId.isEmpty else { return }
    let list = spots(in: tripId)
    guard !SpotPlan.contains(name: draft.trimmedName, in: list, except: draft.id) else { return }
    writeSpots(list.map { spot in
      spot.id == draft.id ? SpotView(raw: draft.applied(to: spot.raw)) : spot
    }, tripId: tripId)
    await push()
  }

  func deleteSpot(id: String, tripId: String) async {
    guard !tripId.isEmpty else { return }
    writeSpots(spots(in: tripId).filter { $0.id != id }, tripId: tripId)
    await push()
  }

  /// 当天内拖拽排序（承接 List 的 onMove 索引）
  func moveSpot(day: Int, from: IndexSet, to: Int, tripId: String) async {
    guard !tripId.isEmpty else { return }
    writeSpots(SpotPlan.move(spots(in: tripId), day: day, from: from, to: to), tripId: tripId)
    await push()
  }

  /// 挪到另一天 / 挪进待规划
  func moveSpot(id: String, toDay day: Int, at index: Int? = nil, tripId: String) async {
    guard !tripId.isEmpty else { return }
    writeSpots(SpotPlan.move(spots(in: tripId), id: id, toDay: day, at: index), tripId: tripId)
    await push()
  }

  /* ---------- 汇总 ---------- */

  func trip(withId id: String) -> TripView? {
    doc.trips.first { $0.id == id }
  }

  /// 一笔账单折合本位币（元）
  func amountInBase(_ bill: BillView) -> Double {
    Money.double(fromCents: bill.centsInBase(rates: rates, base: baseCurrency))
  }

  /// 某趟行程的支出合计（元，两位小数）
  func totalInBase(for trip: TripView) -> Double {
    Currency.round2(bills(for: trip).reduce(0.0) { $0 + amountInBase($1) })
  }
}
