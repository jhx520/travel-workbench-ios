import SwiftUI
import TravelKit

/* ============================================================
 * 行程详情
 *
 * 封面 Hero（240，压 scrim）→ 三格 StatTile → 预算环
 * → 结算卡 → 三个玻璃胶囊（行程单 / 路线 / 编辑）→ 同行人
 * 超支时进度环换暖色渐变、金额变红；没设预算时给引导而不是空环。
 * ============================================================ */
struct TripDetailView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss

  private let initial: TripView
  private let tripId: String

  @State private var editing = false
  @State private var confirmingDelete = false
  @State private var exporting = false
  @State private var routing = false

  init(trip: TripView) {
    self.initial = trip
    self.tripId = trip.id
  }

  /* 始终从 doc 里取最新一份：编辑完返回这一页要立刻看到新名字新日期 */
  private var trip: TripView {
    model.trip(withId: tripId) ?? initial
  }

  private var settlement: SettlementResult {
    model.settlement(for: trip)
  }

  private var spots: [SpotView] { model.spots(in: tripId) }

  private var groups: [SpotGroup] { SpotPlan.groups(spots) }

  private var budgetCents: Int { Int((trip.budget * 100).rounded()) }
  private var spentCents: Int { settlement.totalCents }
  private var overBudget: Bool { budgetCents > 0 && spentCents > budgetCents }

  private var budgetProgress: Double {
    guard budgetCents > 0 else { return 0 }
    return min(1, Double(spentCents) / Double(budgetCents))
  }

  var body: some View {
    ScrollView {
      VStack(spacing: 14) {
        hero
        stats
        if budgetCents > 0 {
          budgetCard
        } else {
          noBudgetCard
        }
        settlementCard
        actionRow
        if !trip.companions.isEmpty { companionsCard }
      }
      .padding(.horizontal, Theme.Space.page)
      .padding(.top, 8)
      .padding(.bottom, 44)
      .frame(maxWidth: 720)
      .frame(maxWidth: .infinity)
    }
    .background(PaperBackdrop())
    .navigationTitle(trip.name.isEmpty ? "行程" : trip.name)
    .navigationBarTitleDisplayMode(.inline)
    .toolbar(.visible, for: .navigationBar)
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        Menu {
          Button {
            exporting = true
          } label: {
            Label("行程单", systemImage: "doc.richtext")
          }
          Button {
            editing = true
          } label: {
            Label("编辑行程", systemImage: "pencil")
          }
          Button(role: .destructive) {
            confirmingDelete = true
          } label: {
            Label("删除行程", systemImage: "trash")
          }
        } label: {
          Image(systemName: "ellipsis.circle")
        }
        .accessibilityLabel("更多操作")
      }
    }
    .sheet(isPresented: $exporting) {
      TripSheetExportSheet(tripId: tripId)
    }
    .sheet(isPresented: $editing) {
      TripEditorView(editing: trip)
    }
    .sheet(isPresented: $routing) {
      TripRouteSheet(tripName: trip.name, groups: groups)
    }
    .confirmationDialog("删除「\(trip.name)」？", isPresented: $confirmingDelete, titleVisibility: .visible) {
      Button("删除行程和它下面的账单", role: .destructive) {
        Task {
          await model.deleteTrip(id: tripId)
          dismiss()
        }
      }
      Button("取消", role: .cancel) { }
    } message: {
      Text("这趟行程的账单和打包清单会一起删掉，网页版上也会同步消失。")
    }
  }

  /* ---------- 封面 Hero ---------- */

  private var hero: some View {
    ZStack(alignment: .bottomLeading) {
      CoverView(
        name: trip.name,
        id: trip.id,
        cover: trip.cover.isEmpty ? nil : trip.cover,
        cornerRadius: Theme.Radius.hero,
        scrim: true
      )
      VStack(alignment: .leading, spacing: 8) {
        HStack(alignment: .center, spacing: 8) {
          StatusPill(status: trip.status)
          Spacer(minLength: 4)
          if let badge = countdownText {
            Text(badge)
              .font(Theme.Font.tiny)
              .foregroundStyle(.white)
              .padding(.horizontal, 10)
              .padding(.vertical, 5)
              .glassSurface(in: Capsule())
          }
        }
        Spacer(minLength: 0)
        Text(trip.name.isEmpty ? "未命名行程" : trip.name)
          .font(Theme.Font.displayHero)
          .foregroundStyle(.white)
          .lineLimit(2)
          .minimumScaleFactor(0.8)
          .multilineTextAlignment(.leading)
        Text(heroSubtitle)
          .font(Theme.Font.caption)
          .foregroundStyle(.white.opacity(0.88))
          .lineLimit(2)
      }
      .padding(18)
    }
    .frame(height: 240)
    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.hero, style: .continuous))
    .elevation(.hero)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(trip.status.label)，\(trip.name)，\(heroSubtitle)")
  }

  private var heroSubtitle: String {
    var parts: [String] = [dateRange]
    parts.append("\(trip.totalDays) 天")
    if trip.status == .ongoing, let index = currentDayIndex {
      parts.append("第 \(index) 天")
    }
    return parts.joined(separator: " · ")
  }

  private var dateRange: String {
    if trip.start.isEmpty { return "日期待定" }
    if trip.end.isEmpty { return shortDate(trip.start) }
    return "\(shortDate(trip.start)) – \(shortDate(trip.end))"
  }

  private func shortDate(_ text: String) -> String {
    let parts = text.split(separator: "-")
    guard parts.count == 3 else { return text }
    return "\(parts[1]).\(parts[2])"
  }

  private var currentDayIndex: Int? {
    TripClock.dayIndex(start: trip.start, end: trip.end, date: TripClock.todayString())
  }

  private var countdownText: String? {
    guard trip.status == .planned, let start = TripClock.parse(trip.start) else { return nil }
    let calendar = Calendar.current
    let from = calendar.startOfDay(for: Date())
    let to = calendar.startOfDay(for: start)
    let days = calendar.dateComponents([.day], from: from, to: to).day ?? 0
    return days > 0 ? "还有 \(days) 天" : nil
  }

  /* ---------- 三格统计 ---------- */

  private var stats: some View {
    HStack(spacing: 10) {
      StatTile(
        value: "\(trip.plannedSpotCount)/\(trip.allSpotCount)",
        label: "已排地点"
      )
      StatTile(
        value: Money.yuanShort(cents: spentCents),
        label: "已花",
        tint: overBudget ? Theme.red : Theme.ink
      )
      StatTile(
        value: "\(settlement.billCount)",
        label: "账单"
      )
    }
  }

  /* ---------- 预算 ---------- */

  private var budgetCard: some View {
    let warm = [Color(hex: 0xF2994A), Color(hex: 0xE8608F)]
    let brand = [Color(hex: 0x2F6FED), Color(hex: 0x17B8A6)]
    return SurfaceCard {
      HStack(alignment: .center, spacing: 16) {
        ProgressRing(
          value: budgetProgress,
          size: 72,
          lineWidth: 7,
          colors: overBudget ? warm : brand,
          label: "预算进度"
        )
        VStack(alignment: .leading, spacing: 5) {
          Text("预算")
            .font(Theme.Font.eyebrow)
            .tracking(0.8)
            .foregroundStyle(Theme.muted)
          AmountText(
            text: Money.yuanShort(cents: spentCents),
            font: Theme.Font.number(.title, weight: .bold),
            color: overBudget ? Theme.red : Theme.ink
          )
          Text(budgetDetailLine)
            .font(Theme.Font.caption)
            .foregroundStyle(overBudget ? Theme.red : Theme.muted)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
          Text("预算 \(Money.yuanShort(cents: budgetCents))")
            .font(Theme.Font.tiny)
            .foregroundStyle(Theme.faint)
        }
        Spacer(minLength: 0)
      }
    }
  }

  private var budgetDetailLine: String {
    if overBudget {
      return "已超支 \(Money.yuanShort(cents: spentCents - budgetCents))"
    }
    let remaining = max(0, budgetCents - spentCents)
    if trip.status == .completed {
      return "剩余 \(Money.yuanShort(cents: remaining))"
    }
    return "剩余 \(Money.yuanShort(cents: remaining)) · 日均 \(Money.yuanShort(cents: dailyCents))"
  }

  /// 剩余预算平摊到还没过完的天数；待出发就按全程天数
  private var dailyCents: Int {
    let remaining = max(0, budgetCents - spentCents)
    let total = max(1, trip.totalDays)
    let done = currentDayIndex ?? 0
    let left = max(1, total - done)
    return remaining / left
  }

  private var noBudgetCard: some View {
    SurfaceCard {
      HStack(spacing: 14) {
        CategorySquircle(symbol: "target", color: Theme.brand, size: 40)
        VStack(alignment: .leading, spacing: 3) {
          Text("还没设预算")
            .font(Theme.Font.headline)
            .foregroundStyle(Theme.ink)
          Text("在「编辑行程」里填上预算，就能看到进度、剩余和日均。")
            .font(Theme.Font.caption)
            .foregroundStyle(Theme.muted)
            .fixedSize(horizontal: false, vertical: true)
        }
        Spacer(minLength: 0)
      }
    }
  }

  /* ---------- 结算 ---------- */

  private var settlementCard: some View {
    SurfaceCard {
      VStack(alignment: .leading, spacing: 12) {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          Text("结算")
            .font(Theme.Font.displayS)
            .foregroundStyle(Theme.ink)
          Spacer(minLength: 8)
          AmountText(
            text: Money.yuan(cents: settlement.totalCents),
            font: Theme.Font.number(.headline, weight: .bold),
            color: Theme.brand
          )
        }

        if settlement.transfers.isEmpty {
          Text(settlement.ready ? "账已经平了，不用转账。" : "还没有账单。")
            .font(Theme.Font.caption)
            .foregroundStyle(Theme.muted)
        } else {
          VStack(spacing: 10) {
            ForEach(Array(settlement.transfers.enumerated()), id: \.offset) { entry in
              transferRow(entry.element)
            }
          }
          Divider().overlay(Theme.line)
          Text("人均 \(Money.yuan(cents: settlement.perCapitaCents)) · \(settlement.shareCount) 人分摊")
            .font(Theme.Font.caption)
            .foregroundStyle(Theme.muted)
        }
      }
    }
  }

  private func transferRow(_ transfer: Transfer) -> some View {
    HStack(spacing: 6) {
      Text(transfer.fromName)
        .font(Theme.Font.body.weight(.medium))
        .foregroundStyle(Theme.ink)
        .lineLimit(1)
      Image(systemName: "arrow.right")
        .font(.system(size: 10, weight: .semibold))
        .foregroundStyle(Theme.faint)
        .accessibilityHidden(true)
      Text(transfer.toName)
        .font(Theme.Font.body.weight(.medium))
        .foregroundStyle(Theme.ink)
        .lineLimit(1)
      Spacer(minLength: 8)
      Text(Money.yuan(cents: transfer.cents))
        .font(Theme.Font.number(.subheadline, weight: .semibold))
        .foregroundStyle(Theme.green)
    }
    .accessibilityElement(children: .combine)
    .accessibilityLabel("\(transfer.fromName) 转给 \(transfer.toName) \(Money.yuan(cents: transfer.cents))")
  }

  /* ---------- 三个玻璃胶囊 ---------- */

  private var actionRow: some View {
    HStack(spacing: 10) {
      GlassPill(title: "行程单", systemImage: "doc.text") { exporting = true }
      GlassPill(title: "路线", systemImage: "map") { routing = true }
        .disabled(spots.isEmpty)
        .opacity(spots.isEmpty ? 0.5 : 1)
      GlassPill(title: "编辑", systemImage: "pencil") { editing = true }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  /* ---------- 同行人 ---------- */

  private var companionsCard: some View {
    SurfaceCard {
      VStack(alignment: .leading, spacing: 12) {
        SectionHeader(title: "同行人", trailing: "\(settlement.people.count) 人")
        VStack(spacing: 10) {
          ForEach(settlement.people) { person in
            personRow(person)
          }
        }
      }
    }
  }

  private func personRow(_ person: PersonBalance) -> some View {
    HStack(spacing: 10) {
      AvatarStack(names: [person.name], size: 30)
      VStack(alignment: .leading, spacing: 3) {
        Text(person.name)
          .font(Theme.Font.body.weight(.medium))
          .foregroundStyle(Theme.ink)
          .lineLimit(1)
        HStack(spacing: 6) {
          if person.retired {
            tag("已退出")
          } else if !person.share {
            tag("仅同行")
          }
          if !person.groupName.isEmpty {
            tag(person.groupName, color: Theme.violet)
          }
        }
      }
      Spacer(minLength: 6)
      VStack(alignment: .trailing, spacing: 2) {
        Text(Money.yuan(cents: person.netCents))
          .font(Theme.Font.number(.footnote, weight: .semibold))
          .foregroundStyle(netColor(person.netCents))
        Text("垫 \(Money.yuanShort(cents: person.paidCents))")
          .font(Theme.Font.tiny)
          .foregroundStyle(Theme.muted)
      }
    }
    .accessibilityElement(children: .combine)
  }

  private func netColor(_ cents: Int) -> Color {
    if cents > 0 { return Theme.green }
    if cents < 0 { return Theme.orange }
    return Theme.faint
  }

  private func tag(_ text: String, color: Color = Theme.muted) -> some View {
    Text(text)
      .font(Theme.Font.tiny)
      .foregroundStyle(color)
      .padding(.horizontal, 7)
      .padding(.vertical, 2)
      .background(color.opacity(0.10), in: Capsule())
  }
}
