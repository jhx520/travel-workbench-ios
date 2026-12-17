import SwiftUI
import TravelKit

/* ============================================================
 * 行程列表（首页）
 *
 * 结构：自定义页头（eyebrow + 宋体标题 + 同步小圆点）
 *      → 下一趟 Hero（进行中 / 待出发的第一张）
 *      → 状态筛选 ChipRail
 *      → 其余行程 TripRowCard
 * 已结束的行程不做 Hero。iPad 左栏去 Hero，全部用 TripRowCard。
 * ============================================================ */
struct TripsView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.horizontalSizeClass) private var sizeClass
  @State private var creating = false
  /// 只在分栏模式用得上：哪一趟被点开了。手机上走导航栈。
  @State private var selection: String?
  /// 手机端导航栈路径：Hero 卡是自定义按钮，用状态驱动 push
  @State private var path: [String] = []
  @State private var scope: TripScope = .all

  private var wide: Bool { sizeClass == .regular }

  var body: some View {
    if wide { split } else { stack }
  }

  /* ---------- 两栏（iPad） ---------- */

  private var split: some View {
    NavigationSplitView {
      list
        .navigationSplitViewColumnWidth(min: 320, ideal: 360, max: 400)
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
    NavigationStack(path: $path) {
      list
        .navigationDestination(for: String.self) { tripId in
          tripPage(tripId)
        }
    }
  }

  /* ---------- 列表（两边共用一份） ---------- */

  private var list: some View {
    ScrollView {
      LazyVStack(spacing: 12) {
        header
          .padding(.horizontal, Theme.Space.page)
          .padding(.top, 10)

        if !model.trips.isEmpty {
          ChipRail {
            ForEach(TripScope.allCases, id: \.self) { item in
              Chip(
                title: item.title,
                count: count(item),
                selected: scope == item,
                action: { scope = item }
              )
            }
          }
        }

        if model.trips.isEmpty {
          emptyState
        } else if filtered.isEmpty {
          filterEmpty
        } else {
          if !wide, let heroTrip {
            heroCard(heroTrip)
              .padding(.horizontal, Theme.Space.page)
              .padding(.top, 4)
          }
          ForEach(wide ? filtered : restTrips) { trip in
            row(trip)
              .padding(.horizontal, Theme.Space.page)
          }
        }
      }
      .padding(.bottom, 96)
    }
    .background(PaperBackdrop())
    .toolbar(.hidden, for: .navigationBar)
    .refreshable {
      do { try await model.refresh() } catch { }
    }
    .sheet(isPresented: $creating) {
      TripEditorView(editing: nil)
    }
  }

  /* ---------- 页头 ---------- */

  private var header: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("山外山 · 旅行工作台")
        .font(Theme.Font.eyebrow)
        .tracking(1.0)
        .foregroundStyle(Theme.muted)
      HStack(alignment: .center, spacing: 10) {
        Text("我的行程")
          .font(Theme.Font.display)
          .foregroundStyle(Theme.ink)
        Spacer(minLength: 8)
        GlassIconButton(systemImage: "plus", label: "新建行程") {
          creating = true
        }
      }
      syncLine
    }
  }

  private var syncLine: some View {
    HStack(spacing: 6) {
      Circle()
        .fill(syncColor)
        .frame(width: 6, height: 6)
      Text(syncText)
        .font(Theme.Font.caption)
        .foregroundStyle(Theme.muted)
      if model.dirty && !model.offline {
        Text("· 有改动待推送")
          .font(Theme.Font.caption)
          .foregroundStyle(Theme.muted)
      }
    }
    .accessibilityElement(children: .combine)
    .accessibilityLabel(syncText)
  }

  private var syncColor: Color {
    if model.offline { return Theme.faint }
    return model.isSynced ? Theme.green : Theme.amber
  }

  private var syncText: String {
    if model.offline { return "离线模式 · 仅本机" }
    return model.isSynced ? "已同步" : "待同步"
  }

  /* ---------- 筛选 ---------- */

  private var filtered: [TripView] {
    switch scope {
    case .all: return model.trips
    case .ongoing: return model.trips.filter { $0.status == .ongoing }
    case .planned: return model.trips.filter { $0.status == .planned }
    case .completed: return model.trips.filter { $0.status == .completed }
    }
  }

  private func count(_ item: TripScope) -> Int {
    switch item {
    case .all: return model.trips.count
    case .ongoing: return model.trips.filter { $0.status == .ongoing }.count
    case .planned: return model.trips.filter { $0.status == .planned }.count
    case .completed: return model.trips.filter { $0.status == .completed }.count
    }
  }

  /// 第一张「进行中或待出发」的做 Hero；已结束的不做
  private var heroTrip: TripView? {
    filtered.first { $0.status == .ongoing || $0.status == .planned }
  }

  private var restTrips: [TripView] {
    guard let heroTrip else { return filtered }
    return filtered.filter { $0.id != heroTrip.id }
  }

  /* ---------- 卡片 ---------- */

  private func heroCard(_ trip: TripView) -> some View {
    let spent = model.settlement(for: trip).totalCents
    let budget = Int((trip.budget * 100).rounded())
    let moneyText: String = budget > 0
      ? "已花 \(Money.yuanShort(cents: spent)) / \(Money.yuanShort(cents: budget))"
      : "已花 \(Money.yuanShort(cents: spent))"
    return HeroTripCard(
      title: trip.name.isEmpty ? "未命名行程" : trip.name,
      id: trip.id,
      cover: trip.cover.isEmpty ? nil : trip.cover,
      subtitle: dateLine(trip),
      status: trip.status,
      badge: countdown(for: trip),
      progress: progress(trip, spent: spent),
      progressText: progressText(trip, spent: spent),
      moneyText: moneyText,
      companions: trip.companions.map(\.name),
      action: { push(trip) }
    )
  }

  /// 卡片只有一份：手机上推一页，iPad 上只换右栏
  @ViewBuilder
  private func row(_ trip: TripView) -> some View {
    let spent = model.settlement(for: trip).totalCents
    let card = TripRowCard(
      title: trip.name.isEmpty ? "未命名行程" : trip.name,
      id: trip.id,
      cover: trip.cover.isEmpty ? nil : trip.cover,
      city: trip.city,
      dateLine: dateLine(trip),
      status: trip.status,
      progress: progress(trip, spent: spent),
      progressText: progressText(trip, spent: spent),
      meta: metaLine(trip, spent: spent),
      selected: wide && selection == trip.id
    )

    if wide {
      Button {
        selection = trip.id
      } label: {
        card
      }
      .buttonStyle(PressableStyle())
      .accessibilityAddTraits(selection == trip.id ? AccessibilityTraits.isSelected : AccessibilityTraits())
    } else {
      NavigationLink(value: trip.id) {
        card
      }
      .buttonStyle(PressableStyle())
    }
  }

  private func push(_ trip: TripView) {
    if wide {
      selection = trip.id
    } else {
      path.append(trip.id)
    }
  }

  /* ---------- 派生 ---------- */

  private func progress(_ trip: TripView, spent: Int) -> Double {
    let budget = Int((trip.budget * 100).rounded())
    guard budget > 0 else { return 0 }
    return min(1, Double(spent) / Double(budget))
  }

  private func progressText(_ trip: TripView, spent: Int) -> String {
    let budget = Int((trip.budget * 100).rounded())
    guard budget > 0 else { return "未设预算" }
    if spent > budget { return "超支" }
    let pct = Int((Double(spent) / Double(budget) * 100).rounded())
    return "\(pct)%"
  }

  private func metaLine(_ trip: TripView, spent: Int) -> String {
    "\(trip.plannedSpotCount)/\(trip.allSpotCount) 地点 · 已花 \(Money.yuanShort(cents: spent))"
  }

  private func dateLine(_ trip: TripView) -> String {
    "\(dateRange(trip)) · \(trip.totalDays) 天"
  }

  private func dateRange(_ trip: TripView) -> String {
    if trip.start.isEmpty { return "日期待定" }
    if trip.end.isEmpty { return shortDate(trip.start) }
    return "\(shortDate(trip.start)) – \(shortDate(trip.end))"
  }

  private func shortDate(_ text: String) -> String {
    let parts = text.split(separator: "-")
    guard parts.count == 3 else { return text }
    return "\(parts[1]).\(parts[2])"
  }

  private func countdown(for trip: TripView) -> String? {
    guard trip.status == .planned else { return nil }
    guard let start = TripClock.parse(trip.start) else { return nil }
    let calendar = Calendar.current
    let from = calendar.startOfDay(for: Date())
    let to = calendar.startOfDay(for: start)
    let days = calendar.dateComponents([.day], from: from, to: to).day ?? 0
    return days > 0 ? "还有 \(days) 天" : nil
  }

  /* ---------- 目标页 ---------- */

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
    ZStack {
      PaperBackdrop()
      ContentUnavailableView {
        Label("选一趟行程", systemImage: "suitcase.rolling")
      } description: {
        Text("左边点开任意一趟，概览、结算和行程单都在右边。")
      }
    }
  }

  /* ---------- 空态 ---------- */

  private var emptyState: some View {
    SurfaceCard(padding: 4) {
      EmptyState(
        title: model.offline ? "离线模式还没有行程" : "第一趟，从哪儿开始？",
        message: "点右上角 + 新建一趟。\n或者去网页版建，两份数据是同一份，建完这里就会看到。",
        actionTitle: "新建行程",
        action: { creating = true }
      )
    }
    .padding(.horizontal, Theme.Space.page)
    .padding(.top, 8)
  }

  private var filterEmpty: some View {
    SurfaceCard(padding: 4) {
      EmptyState(
        title: "这个筛选下没有行程",
        message: "换一个状态看看，或者新建一趟。",
        actionTitle: nil,
        systemImage: "line.3.horizontal.decrease.circle"
      )
    }
    .padding(.horizontal, Theme.Space.page)
    .padding(.top, 8)
  }
}

/* ---------- 筛选范围 ---------- */

private enum TripScope: String, CaseIterable, Hashable {
  case all, ongoing, planned, completed

  var title: String {
    switch self {
    case .all: return "全部"
    case .ongoing: return "进行中"
    case .planned: return "计划中"
    case .completed: return "已结束"
    }
  }
}
