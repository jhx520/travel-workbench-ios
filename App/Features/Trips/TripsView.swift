import SwiftUI
import TravelKit

struct TripsView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.horizontalSizeClass) private var sizeClass
  @State private var creating = false
  /// 只在分栏模式用得上：哪一趟被点开了。手机上走的是导航栈，不需要它。
  @State private var selection: String?

  /// iPad（regular 宽）才分两栏：左边行程卡，右边详情。
  /// 手机上仍然是原来的单栏栈 —— 分屏/Slide Over 被压成 compact 时也自动退回单栏。
  private var wide: Bool { sizeClass == .regular }

  var body: some View {
    if wide { split } else { stack }
  }

  /* ---------- 两栏（iPad） ---------- */

  /// 选中哪一趟由「状态」说了算，不押注 value 型链接在分栏里的路由行为：
  /// 分栏的选中本来就只是一次状态变化，写成状态就不会出现「点了没反应」。
  private var split: some View {
    NavigationSplitView {
      list
        .navigationSplitViewColumnWidth(min: 300, ideal: 360, max: 440)
    } detail: {
      NavigationStack {
        if let selection, let trip = model.trip(withId: selection) {
          TripDetailView(trip: trip)
        } else {
          detailPlaceholder
        }
      }
    }
    .navigationSplitViewStyle(.balanced)
  }

  /* ---------- 单栏（iPhone） ---------- */

  private var stack: some View {
    NavigationStack {
      list
        .navigationDestination(for: String.self) { tripId in
          tripPage(tripId)
        }
    }
  }

  /* ---------- 列表（两边共用一份） ---------- */

  private var list: some View {
    ScrollView {
      LazyVStack(spacing: 14) {
        if model.trips.isEmpty {
          emptyState
        } else {
          ForEach(model.trips) { trip in
            row(trip)
          }
        }
      }
      .padding(.horizontal, Theme.Space.page)
      .padding(.top, 6)
      .padding(.bottom, 24)
    }
    .background(Theme.canvas)
    .navigationTitle("我的行程")
    .toolbar {
      ToolbarItem(placement: .topBarLeading) {
        syncBadge
      }
      ToolbarItem(placement: .topBarTrailing) {
        Button {
          creating = true
        } label: {
          Image(systemName: "plus")
        }
        .accessibilityLabel("新建行程")
      }
    }
    .refreshable {
      do { try await model.refresh() } catch { }
    }
    .sheet(isPresented: $creating) {
      TripEditorView(editing: nil)
    }
  }

  /// 卡片只有一份：手机上推一页，iPad 上只换右栏
  @ViewBuilder
  private func row(_ trip: TripView) -> some View {
    let card = TripCard(trip: trip, spentCents: model.settlement(for: trip).totalCents)

    if wide {
      Button {
        selection = trip.id
      } label: {
        card.overlay(
          RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
            .strokeBorder(Theme.accentFill, lineWidth: 1.6)
            .opacity(selection == trip.id ? 1 : 0)
        )
      }
      .buttonStyle(.plain)
      .accessibilityAddTraits(selection == trip.id ? [.isSelected] : [])
    } else {
      NavigationLink(value: trip.id) {
        card
      }
      .buttonStyle(.plain)
    }
  }

  @ViewBuilder
  private func tripPage(_ tripId: String) -> some View {
    if let trip = model.trip(withId: tripId) {
      TripDetailView(trip: trip)
    } else {
      ContentUnavailableView(
        "这趟行程不见了",
        systemImage: "suitcase",
        description: Text("它可能已经在这台设备上、或者网页版里被删掉了。")
      )
    }
  }

  private var detailPlaceholder: some View {
    ContentUnavailableView {
      Label("选一趟行程", systemImage: "suitcase.rolling")
    } description: {
      Text("左边点开任意一趟，概览、结算和行程单都在右边。")
    }
    .background(Theme.canvas)
  }

  private var syncBadge: some View {
    HStack(spacing: 5) {
      Circle()
        .fill(model.isSynced ? Theme.green : Theme.orange)
        .frame(width: 6, height: 6)
      Text(model.isSynced ? "已同步" : "待同步")
        .font(Theme.Font.tiny)
        .foregroundStyle(Theme.muted)
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 5)
    .glassSurface(in: Capsule())
  }

  private var emptyState: some View {
    VStack(spacing: 10) {
      Image(systemName: "suitcase.rolling")
        .font(.system(size: 30))
        .foregroundStyle(Theme.faint)
      Text(model.offline ? "离线模式还没有行程" : "还没有行程")
        .font(Theme.Font.headline)
        .foregroundStyle(Theme.ink)
      Text("点右上角 + 新建一趟。\n或者去网页版建，两份数据是同一份，建完这里就会看到。")
        .font(Theme.Font.caption)
        .foregroundStyle(Theme.muted)
        .multilineTextAlignment(.center)
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 60)
  }
}

/* ---------- 行程卡 ---------- */
struct TripCard: View {
  let trip: TripView
  let spentCents: Int

  private var days: Int { trip.totalDays }
  private var budgetCents: Int { Int((trip.budget * 100).rounded()) }

  private var progress: Double {
    guard budgetCents > 0 else { return 0 }
    return min(1, Double(spentCents) / Double(budgetCents))
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(alignment: .top) {
        VStack(alignment: .leading, spacing: 4) {
          Text(trip.name.isEmpty ? "未命名行程" : trip.name)
            .font(Theme.Font.title)
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
          HStack(spacing: 6) {
            if !trip.city.isEmpty {
              Text(trip.city)
              Text("·")
            }
            Text(dateRange)
          }
          .font(Theme.Font.caption)
          .foregroundStyle(Theme.muted)
        }
        Spacer(minLength: 8)
        StatusPill(status: trip.status)
      }

      HStack(spacing: 18) {
        metric(value: "\(days)", unit: "天", label: "行程")
        metric(value: "\(trip.plannedSpotCount)/\(trip.allSpotCount)", unit: "", label: "已排地点")
        metric(
          value: Money.yuanShort(cents: spentCents),
          unit: "",
          label: budgetCents > 0 ? "已花 / \(Money.yuanShort(cents: budgetCents))" : "已花"
        )
        Spacer(minLength: 0)
        companions
      }

      if budgetCents > 0 {
        GeometryReader { geo in
          ZStack(alignment: .leading) {
            Capsule().fill(Theme.line)
            Capsule()
              .fill(progress >= 1 ? Theme.orange : Theme.accentFill)
              .frame(width: max(6, geo.size.width * progress))
          }
        }
        .frame(height: 5)
      }
    }
    .padding(Theme.Space.card)
    .cardSurface()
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

  private func metric(value: String, unit: String, label: String) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      HStack(alignment: .firstTextBaseline, spacing: 2) {
        Text(value)
          .font(Theme.Font.mono)
          .foregroundStyle(Theme.ink)
        if !unit.isEmpty {
          Text(unit)
            .font(Theme.Font.tiny)
            .foregroundStyle(Theme.muted)
        }
      }
      Text(label)
        .font(Theme.Font.tiny)
        .foregroundStyle(Theme.faint)
    }
  }

  private var companions: some View {
    HStack(spacing: -8) {
      ForEach(trip.companions.prefix(3), id: \.id) { c in
        Circle()
          .fill(Theme.accentSoft)
          .frame(width: 26, height: 26)
          .overlay(
            Text(String(c.name.prefix(1)))
              .font(.system(size: 11, weight: .semibold))
              .foregroundStyle(Theme.accentFill)
          )
          .overlay(Circle().strokeBorder(Theme.card, lineWidth: 1.5))
      }
      if trip.companions.count > 3 {
        Text("+\(trip.companions.count - 3)")
          .font(Theme.Font.tiny)
          .foregroundStyle(Theme.muted)
          .padding(.leading, 12)
      }
    }
  }
}

/* ---------- 行程详情（P2 会长成完整的概览 + 路线）---------- */
struct TripDetailView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss

  private let initial: TripView
  private let tripId: String

  @State private var editing = false
  @State private var confirmingDelete = false
  @State private var exporting = false

  init(trip: TripView) {
    self.initial = trip
    self.tripId = trip.id
  }

  /* 始终从 doc 里取最新一份：编辑完返回这一页要立刻看到新名字新日期，
     拿着进页时的快照会像没保存一样 */
  private var trip: TripView {
    model.trip(withId: tripId) ?? initial
  }

  private var settlement: SettlementResult {
    model.settlement(for: trip)
  }

  var body: some View {
    ScrollView {
      VStack(spacing: 14) {
        summaryCard
        settlementCard
        if !trip.companions.isEmpty { companionsCard }
      }
      .padding(.horizontal, Theme.Space.page)
      .padding(.vertical, 12)
      /* iPad 右栏有一千点宽时，卡片横着铺满会很难读 */
      .frame(maxWidth: 760)
    }
    .background(Theme.canvas)
    .navigationTitle(trip.name.isEmpty ? "行程" : trip.name)
    .navigationBarTitleDisplayMode(.inline)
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

  private var summaryCard: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        StatusPill(status: trip.status)
        Spacer()
        Text("\(trip.totalDays) 天 · \(max(0, trip.totalDays - 1)) 晚")
          .font(Theme.Font.caption)
          .foregroundStyle(Theme.muted)
      }

      HStack(spacing: 0) {
        ring(title: "已排地点", value: "\(trip.plannedSpotCount)", total: "\(trip.allSpotCount)")
        Divider().frame(height: 34)
        ring(title: "已花", value: Money.yuanShort(cents: settlement.totalCents),
             total: trip.budget > 0 ? Money.yuanShort(cents: Int((trip.budget * 100).rounded())) : "—")
        Divider().frame(height: 34)
        ring(title: "账单", value: "\(settlement.billCount)", total: "笔")
      }
    }
    .padding(Theme.Space.card)
    .cardSurface()
  }

  private func ring(title: String, value: String, total: String) -> some View {
    VStack(spacing: 3) {
      Text(value)
        .font(Theme.Font.mono)
        .foregroundStyle(Theme.ink)
      Text("\(title) · \(total)")
        .font(Theme.Font.tiny)
        .foregroundStyle(Theme.faint)
    }
    .frame(maxWidth: .infinity)
  }

  private var settlementCard: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Text("结算")
          .font(Theme.Font.headline)
          .foregroundStyle(Theme.ink)
        Spacer()
        Text(Money.yuan(cents: settlement.totalCents))
          .font(Theme.Font.mono)
          .foregroundStyle(Theme.accentFill)
      }

      if settlement.transfers.isEmpty {
        Text(settlement.ready ? "账已经平了，不用转账。" : "还没有账单。")
          .font(Theme.Font.caption)
          .foregroundStyle(Theme.muted)
      } else {
        ForEach(Array(settlement.transfers.enumerated()), id: \.offset) { _, t in
          HStack(spacing: 6) {
            Text(t.fromName).foregroundStyle(Theme.ink)
            Image(systemName: "arrow.right")
              .font(.system(size: 10, weight: .semibold))
              .foregroundStyle(Theme.faint)
            Text(t.toName).foregroundStyle(Theme.ink)
            Spacer()
            Text(Money.yuan(cents: t.cents))
              .font(Theme.Font.mono)
              .foregroundStyle(Theme.green)
          }
          .font(Theme.Font.caption)
        }
        Text("人均 \(Money.yuan(cents: settlement.perCapitaCents)) · \(settlement.shareCount) 人分摊")
          .font(Theme.Font.tiny)
          .foregroundStyle(Theme.faint)
      }
    }
    .padding(Theme.Space.card)
    .cardSurface()
  }

  private var companionsCard: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("同行人")
        .font(Theme.Font.headline)
        .foregroundStyle(Theme.ink)
      ForEach(settlement.people) { p in
        HStack(spacing: 8) {
          Text(p.name)
            .font(Theme.Font.caption)
            .foregroundStyle(Theme.ink)
          if p.retired {
            Text("已退出")
              .font(Theme.Font.tiny)
              .foregroundStyle(Theme.faint)
          } else if !p.share {
            Text("仅同行")
              .font(Theme.Font.tiny)
              .foregroundStyle(Theme.faint)
          }
          if !p.groupName.isEmpty {
            Text(p.groupName)
              .font(Theme.Font.tiny)
              .foregroundStyle(Theme.purple)
          }
          Spacer()
          Text("垫 \(Money.yuanShort(cents: p.paidCents))")
            .font(Theme.Font.tiny)
            .foregroundStyle(Theme.muted)
          Text(Money.yuan(cents: p.netCents))
            .font(Theme.Font.tiny)
            .foregroundStyle(p.netCents > 0 ? Theme.green : (p.netCents < 0 ? Theme.orange : Theme.faint))
        }
        .font(Theme.Font.caption)
      }
    }
    .padding(Theme.Space.card)
    .cardSurface()
  }
}
