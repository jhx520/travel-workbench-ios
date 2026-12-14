import SwiftUI
import TravelKit

/* ============================================================
 * LedgerView —— 记账
 *
 * 结构上跟网页版预算页对齐：顶部圈定范围（全部 / 某趟），
 * 中间一条合计，下面按日期倒序的支出流水。
 * 交互上全部用系统原生的：List 的 swipeActions 删除、sheet 记账、Form 输入。
 * 自绘只出现在「分类色点」和「预算进度条」这种没有系统对应物的地方。
 * ============================================================ */

struct LedgerView: View {
  @Environment(AppModel.self) private var model
  @State private var scope = ""          // "" = 全部行程
  @State private var adding = false
  @State private var settling = false

  private var bills: [BillView] {
    let all = scope.isEmpty
      ? model.doc.bills
      : model.doc.bills.filter { $0.tripId == scope }
    return all.sorted { lhs, rhs in
      if lhs.date != rhs.date { return lhs.date > rhs.date }
      return lhs.id > rhs.id               // 同一天后记的在上
    }
  }

  /// 按日期分组，保持倒序
  private var days: [BillDay] {
    var out: [BillDay] = []
    for bill in bills {
      if let i = out.firstIndex(where: { $0.date == bill.date }) {
        out[i].bills.append(bill)
      } else {
        out.append(BillDay(date: bill.date, bills: [bill]))
      }
    }
    return out
  }

  private var total: Double {
    Currency.round2(bills.reduce(0.0) { $0 + model.amountInBase($1) })
  }

  private var scopedTrip: TripView? {
    scope.isEmpty ? nil : model.trip(withId: scope)
  }

  private var categories: [BillCategory] { model.billCategories }

  var body: some View {
    NavigationStack {
      List {
        Section {
          scopeBar
            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 8, trailing: 0))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)

          summaryCard
            .listRowInsets(EdgeInsets(top: 0, leading: Theme.Space.page, bottom: 8, trailing: Theme.Space.page))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }

        if bills.isEmpty {
          Section {
            emptyState
              .listRowBackground(Color.clear)
              .listRowSeparator(.hidden)
          }
        } else {
          ForEach(days) { day in
            Section {
              ForEach(day.bills) { bill in
                BillRow(bill: bill, amount: model.amountInBase(bill),
                        categoryColor: Color(hexString: BillCategory.colorHex(of: bill.category, in: categories)),
                        payerName: name(of: bill.payer))
                  .listRowBackground(Theme.card)
                  .listRowInsets(EdgeInsets(top: 10, leading: Theme.Space.card,
                                            bottom: 10, trailing: Theme.Space.card))
                  .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button(role: .destructive) {
                      Task { await model.deleteBill(id: bill.id) }
                    } label: {
                      Label("删除", systemImage: "trash")
                    }
                  }
              }
            } header: {
              HStack {
                Text(AppDate.display(day.date))
                Spacer()
                Text(Money.yuan(cents: Int((day.bills.reduce(0.0) { $0 + model.amountInBase($1) } * 100).rounded())))
              }
              .font(Theme.Font.tiny)
              .foregroundStyle(Theme.muted)
              .textCase(nil)
            }
          }
        }
      }
      .listStyle(.insetGrouped)
      .scrollContentBackground(.hidden)
      .background(Theme.canvas)
      .navigationTitle("记账")
      .toolbar {
        ToolbarItem(placement: .topBarLeading) {
          Button {
            settling = true
          } label: {
            Image(systemName: "arrow.left.arrow.right")
          }
          .accessibilityLabel("结算")
          .disabled(scopedTrip == nil)
        }
        ToolbarItem(placement: .topBarTrailing) {
          Button {
            adding = true
          } label: {
            Image(systemName: "plus")
          }
          .accessibilityLabel("记一笔")
        }
      }
      .sheet(isPresented: $adding) {
        AddBillSheet(presetTripId: scope)
      }
      .sheet(isPresented: $settling) {
        if let trip = scopedTrip {
          SettlementSheet(trip: trip)
        }
      }
      .refreshable {
        do { try await model.refresh() } catch { }
      }
    }
  }

  /* ---------- 顶部范围选择 ---------- */
  private var scopeBar: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 8) {
        scopeChip(title: "全部", value: "")
        ForEach(model.trips) { trip in
          scopeChip(title: trip.name, value: trip.id)
        }
      }
      .padding(.horizontal, Theme.Space.page)
      .padding(.vertical, 2)
    }
  }

  private func scopeChip(title: String, value: String) -> some View {
    let on = scope == value
    return Button {
      withAnimation(.snappy(duration: 0.2)) { scope = value }
    } label: {
      Text(title)
        .font(Theme.Font.caption.weight(on ? .semibold : .regular))
        .foregroundStyle(on ? Color.white : Theme.muted)
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(on ? Theme.accentFill : Theme.card, in: Capsule())
        .overlay(Capsule().strokeBorder(on ? Color.clear : Theme.line, lineWidth: 0.8))
    }
    .buttonStyle(.plain)
  }

  /* ---------- 合计卡 ---------- */
  private var summaryCard: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        Text(Money.yuan(cents: Int((total * 100).rounded())))
          .font(.system(size: 30, weight: .bold, design: .rounded))
          .foregroundStyle(Theme.ink)
        Text("合计")
          .font(Theme.Font.caption)
          .foregroundStyle(Theme.muted)
        Spacer()
        Text("\(bills.count) 笔")
          .font(Theme.Font.caption)
          .foregroundStyle(Theme.muted)
      }

      if let trip = scopedTrip {
        budgetLine(trip)
      } else {
        moneyStructure
      }
    }
    .padding(Theme.Space.card)
    .frame(maxWidth: .infinity, alignment: .leading)
    .cardSurface()
  }

  /// 指定行程时显示预算进度
  @ViewBuilder
  private func budgetLine(_ trip: TripView) -> some View {
    if trip.budget > 0 {
      let pct = min(1, total / max(1, trip.budget))
      VStack(alignment: .leading, spacing: 6) {
        HStack {
          Text("预算 \(Money.yuanShort(cents: Int((trip.budget * 100).rounded())))")
          Spacer()
          Text(total > trip.budget ? "超支 \(Money.yuanShort(cents: Int(((total - trip.budget) * 100).rounded())))"
                                   : "还剩 \(Money.yuanShort(cents: Int(((trip.budget - total) * 100).rounded())))")
            .foregroundStyle(total > trip.budget ? Theme.red : Theme.green)
        }
        .font(Theme.Font.tiny)
        .foregroundStyle(Theme.muted)

        GeometryReader { geo in
          ZStack(alignment: .leading) {
            Capsule().fill(Theme.hover)
            Capsule()
              .fill(total > trip.budget ? Theme.red : Theme.accentFill)
              .frame(width: geo.size.width * pct)
          }
        }
        .frame(height: 7)
      }
    }
  }

  /// 全部范围时用一条比例条看支出结构
  private var moneyStructure: some View {
    let rows: [CatSlice] = Dictionary(grouping: bills, by: \.category)
      .map { CatSlice(name: $0.key, amount: $0.value.reduce(0.0) { $0 + model.amountInBase($1) }) }
      .filter { $0.amount > 0 }
      .sorted { $0.amount > $1.amount }
    let top = Array(rows.prefix(4))

    return VStack(alignment: .leading, spacing: 8) {
      GeometryReader { geo in
        HStack(spacing: 2) {
          ForEach(top) { row in
            let share = total > 0 ? row.amount / total : 0
            Rectangle()
              .fill(Color(hexString: BillCategory.colorHex(of: row.name, in: categories)))
              .frame(width: max(CGFloat(2), geo.size.width * share))
          }
        }
        .clipShape(Capsule())
      }
      .frame(height: 7)

      HStack(spacing: 12) {
        ForEach(top) { row in
          HStack(spacing: 5) {
            Circle()
              .fill(Color(hexString: BillCategory.colorHex(of: row.name, in: categories)))
              .frame(width: 6, height: 6)
            Text(row.name)
              .font(Theme.Font.tiny)
              .foregroundStyle(Theme.muted)
          }
        }
        Spacer(minLength: 0)
      }
    }
  }

  private var emptyState: some View {
    VStack(spacing: 10) {
      Image(systemName: "yensign.circle")
        .font(.system(size: 30))
        .foregroundStyle(Theme.faint)
      Text("还没有支出记录")
        .font(Theme.Font.headline)
        .foregroundStyle(Theme.ink)
      Text("点右上角 + 记一笔，金额按勾选的参与人平摊")
        .font(Theme.Font.caption)
        .foregroundStyle(Theme.muted)
        .multilineTextAlignment(.center)
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 40)
  }

  private func name(of companionId: String) -> String {
    guard !companionId.isEmpty else { return "" }
    for trip in model.trips {
      if let c = trip.companions.first(where: { $0.id == companionId }) {
        return c.name
      }
    }
    return ""
  }
}

/// 按日期分好的一天流水
private struct BillDay: Identifiable {
  let date: String
  var bills: [BillView]
  var id: String { date }
}

/// 支出结构里的一段（元）
private struct CatSlice: Identifiable {
  let name: String
  let amount: Double
  var id: String { name }
}

/* ---------- 单条流水 ---------- */
struct BillRow: View {
  let bill: BillView
  let amount: Double
  let categoryColor: Color
  let payerName: String

  private var isForeign: Bool {
    !bill.currency.isEmpty && bill.currency != "CNY"
  }

  var body: some View {
    HStack(spacing: 11) {
      Circle()
        .fill(categoryColor.opacity(0.16))
        .frame(width: 34, height: 34)
        .overlay(
          Circle()
            .fill(categoryColor)
            .frame(width: 8, height: 8)
        )

      VStack(alignment: .leading, spacing: 2) {
        Text(bill.title)
          .font(Theme.Font.body)
          .foregroundStyle(Theme.ink)
          .lineLimit(1)
        Text(subtitle)
          .font(Theme.Font.tiny)
          .foregroundStyle(Theme.muted)
          .lineLimit(1)
      }

      Spacer(minLength: 6)

      VStack(alignment: .trailing, spacing: 2) {
        Text(Money.yuan(cents: Int((amount * 100).rounded())))
          .font(Theme.Font.mono)
          .foregroundStyle(Theme.ink)
        if isForeign {
          let meta = Currency.info(bill.currency)
          Text(meta.symbol + String(format: "%.\(meta.decimals)f", bill.amount))
            .font(Theme.Font.tiny)
            .foregroundStyle(Theme.faint)
        }
      }
    }
  }

  private var subtitle: String {
    var parts = [bill.category]
    if !payerName.isEmpty { parts.append("\(payerName) 垫付") }
    if bill.participants.count > 1 { parts.append("\(bill.participants.count) 人分摊") }
    return parts.joined(separator: " · ")
  }
}
