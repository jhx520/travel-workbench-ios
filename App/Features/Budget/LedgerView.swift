import SwiftUI
import TravelKit

/* ============================================================
 * LedgerView —— 记账
 *
 * 结构上跟网页版预算页对齐：顶部圈定范围（全部 / 某趟），
 * 中间一条合计（大数字 + 分类堆叠条 / 预算进度），
 * 下面按日期倒序的支出流水。
 * 交互全部系统原生：List 的 swipeActions 删除、sheet 记账。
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
            .listRowInsets(EdgeInsets(top: 2, leading: 0, bottom: 4, trailing: 0))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)

          summaryCard
            .listRowInsets(EdgeInsets(top: 0, leading: Theme.Space.page, bottom: 8, trailing: Theme.Space.page))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }

        if bills.isEmpty {
          Section {
            SurfaceCard(padding: 4) {
              EmptyState(
                title: "这一趟还没有账单",
                message: "点右上角 + 记一笔，金额按勾选的参与人平摊。",
                actionTitle: "记第一笔",
                action: { adding = true }
              )
            }
            .listRowInsets(EdgeInsets(top: 4, leading: Theme.Space.page, bottom: 8, trailing: Theme.Space.page))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
          }
        } else {
          ForEach(days) { day in
            Section {
              ForEach(day.bills) { bill in
                billRow(bill)
              }
            } header: {
              dayHeader(day)
            }
          }
        }
      }
      .listStyle(.insetGrouped)
      .scrollContentBackground(.hidden)
      .background(PaperBackdrop())
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .principal) {
          Text("记账")
            .font(Theme.Font.displayS)
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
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
    ChipRail {
      Chip(title: "全部", selected: scope.isEmpty, action: { scope = "" })
      ForEach(model.trips) { trip in
        Chip(
          title: trip.name.isEmpty ? "未命名" : trip.name,
          selected: scope == trip.id,
          action: { scope = trip.id }
        )
      }
    }
  }

  /* ---------- 合计卡 ---------- */

  private var summaryCard: some View {
    SurfaceCard {
      VStack(alignment: .leading, spacing: 12) {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          Text("合计支出")
            .font(Theme.Font.eyebrow)
            .tracking(0.8)
            .foregroundStyle(Theme.muted)
          Spacer(minLength: 8)
          Text("\(bills.count) 笔")
            .font(Theme.Font.number(.caption, weight: .semibold))
            .foregroundStyle(Theme.muted)
        }

        AmountText(
          text: Money.yuan(cents: Int((total * 100).rounded())),
          font: Theme.Font.number(.largeTitle, weight: .bold)
        )

        if let trip = scopedTrip {
          budgetLine(trip)
        } else {
          moneyStructure
        }
      }
    }
  }

  /// 指定行程时显示预算进度
  @ViewBuilder
  private func budgetLine(_ trip: TripView) -> some View {
    if trip.budget > 0 {
      let over = total > trip.budget
      let pct = min(1, total / max(1, trip.budget))
      VStack(alignment: .leading, spacing: 8) {
        ProgressBar(
          value: pct,
          height: 7,
          colors: over ? [Color(hex: 0xF2994A), Color(hex: 0xE8608F)] : [Theme.brandFill, Theme.teal]
        )
        HStack(spacing: 8) {
          Text("预算 \(Money.yuanShort(cents: Int((trip.budget * 100).rounded())))")
            .font(Theme.Font.caption)
            .foregroundStyle(Theme.muted)
          Spacer(minLength: 8)
          Text(over
               ? "已超支 \(Money.yuanShort(cents: Int(((total - trip.budget) * 100).rounded())))"
               : "还剩 \(Money.yuanShort(cents: Int(((trip.budget - total) * 100).rounded())))")
            .font(Theme.Font.caption.weight(.semibold))
            .foregroundStyle(over ? Theme.red : Theme.green)
        }
      }
    } else {
      Text("这趟还没设预算")
        .font(Theme.Font.caption)
        .foregroundStyle(Theme.muted)
    }
  }

  /// 全部范围时用一条比例条看支出结构
  private var moneyStructure: some View {
    let rows: [CatSlice] = Dictionary(grouping: bills, by: \.category)
      .map { CatSlice(name: $0.key, amount: $0.value.reduce(0.0) { $0 + model.amountInBase($1) }) }
      .filter { $0.amount > 0 }
      .sorted { $0.amount > $1.amount }
    let top = Array(rows.prefix(4))

    return VStack(alignment: .leading, spacing: 10) {
      if top.isEmpty {
        EmptyView()
      } else {
        GeometryReader { geo in
          HStack(spacing: 2) {
            ForEach(top) { row in
              let share = total > 0 ? row.amount / total : 0
              Rectangle()
                .fill(Color(hexString: BillCategory.colorHex(of: row.name, in: categories)))
                .frame(width: max(CGFloat(3), geo.size.width * share))
            }
          }
          .clipShape(Capsule())
        }
        .frame(height: 8)
        .accessibilityHidden(true)

        HStack(spacing: 12) {
          ForEach(top) { row in
            let share = total > 0 ? row.amount / total : 0
            HStack(spacing: 5) {
              Circle()
                .fill(Color(hexString: BillCategory.colorHex(of: row.name, in: categories)))
                .frame(width: 7, height: 7)
                .accessibilityHidden(true)
              Text(row.name)
                .font(Theme.Font.tiny)
                .foregroundStyle(Theme.muted)
              Text("\(Int((share * 100).rounded()))%")
                .font(Theme.Font.number(.caption2, weight: .semibold))
                .foregroundStyle(Theme.faint)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
          }
          Spacer(minLength: 0)
        }
      }
    }
  }

  /* ---------- 流水行 ---------- */

  private func billRow(_ bill: BillView) -> some View {
    BillRow(
      bill: bill,
      amount: model.amountInBase(bill),
      categoryColor: Color(hexString: BillCategory.colorHex(of: bill.category, in: categories)),
      payerName: name(of: bill.payer)
    )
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

  private func dayHeader(_ day: BillDay) -> some View {
    let sum = day.bills.reduce(0.0) { $0 + model.amountInBase($1) }
    return HStack(alignment: .firstTextBaseline, spacing: 6) {
      Text(AppDate.display(day.date))
        .font(Theme.Font.headline)
        .foregroundStyle(Theme.ink)
      if let weekday = weekday(day.date) {
        Text(weekday)
          .font(Theme.Font.caption)
          .foregroundStyle(Theme.muted)
      }
      Spacer(minLength: 8)
      Text(Money.yuan(cents: Int((sum * 100).rounded())))
        .font(Theme.Font.number(.footnote, weight: .semibold))
        .foregroundStyle(Theme.ink2)
    }
    .textCase(nil)
    .padding(.top, 6)
    .accessibilityElement(children: .combine)
  }

  private func weekday(_ text: String) -> String? {
    guard let date = AppDate.date(text) else { return nil }
    return date.formatted(.dateTime.weekday(.abbreviated))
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
    HStack(spacing: 12) {
      CategorySquircle(
        symbol: BillCategory.symbol(for: bill.category),
        color: categoryColor,
        size: 38
      )

      VStack(alignment: .leading, spacing: 3) {
        Text(bill.title)
          .font(Theme.Font.body.weight(.medium))
          .foregroundStyle(Theme.ink)
          .lineLimit(1)
        Text(subtitle)
          .font(Theme.Font.caption)
          .foregroundStyle(Theme.muted)
          .lineLimit(1)
      }

      Spacer(minLength: 6)

      VStack(alignment: .trailing, spacing: 2) {
        AmountText(
          text: Money.yuan(cents: Int((amount * 100).rounded())),
          font: Theme.Font.number(.subheadline, weight: .bold)
        )
        if isForeign {
          let meta = Currency.info(bill.currency)
          Text(meta.symbol + String(format: "%.\(meta.decimals)f", bill.amount))
            .font(Theme.Font.tiny)
            .foregroundStyle(Theme.faint)
        }
      }
    }
    .accessibilityElement(children: .combine)
  }

  private var subtitle: String {
    var parts = [bill.category]
    if !payerName.isEmpty { parts.append("\(payerName) 垫付") }
    if bill.participants.count > 1 { parts.append("\(bill.participants.count) 人分摊") }
    return parts.joined(separator: " · ")
  }
}
