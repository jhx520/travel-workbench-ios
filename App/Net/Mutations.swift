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
    let item = draft.apply(to: existing)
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
