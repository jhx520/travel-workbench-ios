import SwiftUI
import TravelKit

/* ============================================================
 * SpotsView —— 行程规划（时间轴 / 按天排布）
 *
 * 交互全部走系统原生：
 *   · 点一行 → 编辑（改名字、改在第几天、填坐标）
 *   · 左滑 → 删除
 *   · 右上「编辑」→ List 的 onMove，当天内拖动改顺序
 *   · DayRail 切天：一次只看一天，待规划用虚线边单独一格
 * 跨天拖动故意没做：改「第几天」放在编辑页的选择器里。
 * ============================================================ */

struct SpotsView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.horizontalSizeClass) private var sizeClass
  @State private var scope = ""
  @State private var editing: SpotDraft?
  @State private var showingMap = false
  /// nil = 跟着第一组走（数据变了也不会指向不存在的天）
  @State private var selectedDay: Int?

  /// iPad 上「排队」和「看路线」本来就该同时看见：左边排，右边立刻变
  private var wide: Bool { sizeClass == .regular }

  /// 没选行程时默认第一趟（进行中 / 最近待出发的排在最前）
  private var tripId: String {
    scope.isEmpty ? (model.trips.first?.id ?? "") : scope
  }

  private var trip: TripView? { model.trip(withId: tripId) }

  private var spots: [SpotView] { model.spots(in: tripId) }

  private var days: Int { max(1, trip?.totalDays ?? 1) }

  private var groups: [SpotGroup] { SpotPlan.groups(spots) }

  var body: some View {
    if wide {
      HStack(spacing: 0) {
        listScreen
          .frame(width: 400)
        Divider().overlay(Theme.line)
        TripRouteMap(groups: groups)
      }
      .background(PaperBackdrop())
    } else {
      listScreen
    }
  }

  private var listScreen: some View {
    NavigationStack {
      List {
        Section {
          if model.trips.count > 1 {
            scopeBar
              .listRowInsets(EdgeInsets(top: 2, leading: 0, bottom: 2, trailing: 0))
              .listRowBackground(Color.clear)
              .listRowSeparator(.hidden)
          }
          if !groups.isEmpty {
            DayRail(items: dayItems, selection: dayBinding)
              .listRowInsets(EdgeInsets(top: 2, leading: 0, bottom: 6, trailing: 0))
              .listRowBackground(Color.clear)
              .listRowSeparator(.hidden)
          }
        }

        if tripId.isEmpty {
          Section {
            prompt(
              "先建一趟行程",
              "「行程」页右上角 + 新建一趟，规划才有地方挂",
              "airplane"
            )
          }
        } else if spots.isEmpty {
          Section {
            prompt(
              "还没排任何地点",
              "点右上角 + 加一个；地点会先落在「待规划」，再挪到具体哪天",
              "mappin.and.ellipse"
            )
          }
        }

        ForEach(visibleGroups) { group in
          Section {
            ForEach(numbered(group.spots)) { entry in
              row(entry, group: group)
            }
            .onMove { from, to in
              Task { await model.moveSpot(day: group.day, from: from, to: to, tripId: tripId) }
            }
            addSpotRow(day: group.day)
          } header: {
            dayHeader(group)
          }
        }
      }
      .listStyle(.insetGrouped)
      .scrollContentBackground(.hidden)
      .background(PaperBackdrop())
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .principal) {
          Text("规划")
            .font(Theme.Font.displayS)
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        /* 宽屏时地图就常驻在右栏，这个按钮会变成「再打开一遍同样的地图」 */
        if !wide {
          ToolbarItem(placement: .topBarLeading) {
            Button {
              showingMap = true
            } label: {
              Image(systemName: "map")
            }
            .disabled(spots.allSatisfy { !$0.located })
            .accessibilityLabel("看路线地图")
          }
        }
        if !spots.isEmpty {
          ToolbarItem(placement: .topBarTrailing) { EditButton() }
        }
        ToolbarItem(placement: .topBarTrailing) {
          Button {
            editing = SpotDraft(day: firstPlannedDay)
          } label: {
            Image(systemName: "plus")
          }
          .disabled(tripId.isEmpty)
          .accessibilityLabel("加一个地点")
        }
      }
      .refreshable {
        do { try await model.refresh() } catch { }
      }
      .sheet(isPresented: $showingMap) {
        TripRouteSheet(tripName: trip?.name ?? "", groups: groups)
      }
      .sheet(item: $editing) { draft in
        SpotEditorSheet(
          draft: draft,
          tripId: tripId,
          days: days,
          isNew: !spots.contains { $0.id == draft.id }
        )
      }
    }
  }

  /* ---------- 天切换 ---------- */

  private var dayItems: [DayRailItem] {
    groups.map { group in
      DayRailItem(
        id: group.day,
        title: group.day == SpotPlan.unplanned ? "待规划" : "D\(group.day)",
        subtitle: group.day == SpotPlan.unplanned ? "\(group.spots.count) 个" : dayShort(group.day),
        count: group.spots.count
      )
    }
  }

  private var activeDay: Int {
    if let selectedDay, groups.contains(where: { $0.day == selectedDay }) {
      return selectedDay
    }
    return groups.first?.day ?? SpotPlan.unplanned
  }

  private var visibleGroups: [SpotGroup] {
    groups.filter { $0.day == activeDay }
  }

  private var dayBinding: Binding<Int> {
    Binding(
      get: { activeDay },
      set: { selectedDay = $0 }
    )
  }

  private var firstPlannedDay: Int {
    groups.first { $0.day > 0 }?.day ?? SpotPlan.unplanned
  }

  /* ---------- 天标题 ---------- */

  private func dayHeader(_ group: SpotGroup) -> some View {
    let pending = group.spots.filter { !$0.located }.count
    return HStack(alignment: .firstTextBaseline, spacing: 8) {
      Text(dayTitle(group.day))
        .font(Theme.Font.displayS)
        .foregroundStyle(Theme.ink)
      if !dayWeekday(group.day).isEmpty {
        Text(dayWeekday(group.day))
          .font(Theme.Font.caption)
          .foregroundStyle(Theme.muted)
      }
      Spacer(minLength: 8)
      if pending > 0 {
        Text("\(pending) 个待定位")
          .font(Theme.Font.tiny)
          .foregroundStyle(Theme.orange)
      }
      Text("\(group.spots.count) 个")
        .font(Theme.Font.number(.caption, weight: .semibold))
        .foregroundStyle(Theme.muted)
    }
    .textCase(nil)
    .padding(.top, 6)
    .padding(.bottom, 2)
    .accessibilityElement(children: .combine)
  }

  /* ---------- 时间轴行 ---------- */

  private func row(_ entry: NumberedSpot, group: SpotGroup) -> some View {
    let spot = entry.spot
    let color = Theme.dayColor(group.day)
    let isLast = entry.index == group.spots.count
    let pending = group.day == SpotPlan.unplanned

    return Button {
      editing = SpotDraft(editing: spot)
    } label: {
      HStack(alignment: .top, spacing: 12) {
        rail(
          index: entry.index,
          color: color,
          isLast: isLast,
          pending: pending
        )

        VStack(alignment: .leading, spacing: 4) {
          Text(spot.name)
            .font(Theme.Font.headline)
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
          if !spot.subtitle.isEmpty {
            Text(spot.subtitle)
              .font(Theme.Font.caption)
              .foregroundStyle(Theme.muted)
              .lineLimit(1)
          }
          HStack(spacing: 8) {
            if let price = spot.price, price > 0 {
              Text("¥" + String(Int(price.rounded())))
                .font(Theme.Font.number(.caption, weight: .semibold))
                .foregroundStyle(Theme.ink2)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Theme.cardAlt, in: Capsule())
            }
            if !spot.located {
              HStack(spacing: 3) {
                Image(systemName: "mappin.slash")
                  .font(.system(size: 10, weight: .semibold))
                Text("待定位")
                  .font(Theme.Font.tiny)
              }
              .foregroundStyle(Theme.orange)
            }
          }
        }

        Spacer(minLength: 6)

        Image(systemName: "chevron.right")
          .font(.system(size: 11, weight: .semibold))
          .foregroundStyle(Theme.faint)
          .padding(.top, 6)
          .accessibilityHidden(true)
      }
      .padding(.vertical, 8)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    /* 序号 + 名字 + 城市 + 有没有坐标，是这一行的全部信息 */
    .accessibilityLabel(
      "第 \(entry.index) 站 \(spot.name)"
      + (spot.subtitle.isEmpty ? "" : "，\(spot.subtitle)")
      + (spot.located ? "" : "，待定位")
    )
    .accessibilityHint("轻点编辑这个地点")
    .listRowBackground(Theme.card)
    .listRowSeparator(.hidden)
    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
      Button(role: .destructive) {
        Task { await model.deleteSpot(id: spot.id, tripId: tripId) }
      } label: {
        Label("删除", systemImage: "trash")
      }
    }
  }

  /// 左轨：序号圆点 + 当天色连线；待规划是虚线描边圆点
  private func rail(index: Int, color: Color, isLast: Bool, pending: Bool) -> some View {
    ZStack(alignment: .top) {
      if !isLast {
        Rectangle()
          .fill(color.opacity(0.28))
          .frame(width: 2)
          .frame(maxHeight: .infinity)
          .padding(.top, 26)
      }
      if pending {
        Circle()
          .fill(color.opacity(0.10))
          .frame(width: 26, height: 26)
          .overlay(
            Circle()
              .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
              .foregroundStyle(color)
          )
          .overlay(
            Text("\(index)")
              .font(.system(size: 12, weight: .bold, design: .rounded))
              .foregroundStyle(color)
          )
      } else {
        Circle()
          .fill(color)
          .frame(width: 26, height: 26)
          .overlay(Circle().strokeBorder(Color.white.opacity(0.85), lineWidth: 2))
          .overlay(
            Text("\(index)")
              .font(.system(size: 12, weight: .bold, design: .rounded))
              .foregroundStyle(.white)
          )
      }
    }
    .frame(width: 26)
    .accessibilityHidden(true)
  }

  /// 虚线「加一个地点」行
  private func addSpotRow(day: Int) -> some View {
    Button {
      editing = SpotDraft(day: day)
    } label: {
      HStack(spacing: 8) {
        Image(systemName: "plus")
          .font(.system(size: 13, weight: .semibold))
        Text("加一个地点")
          .font(Theme.Font.body.weight(.medium))
        Spacer(minLength: 0)
      }
      .foregroundStyle(Theme.brand)
      .padding(.horizontal, 14)
      .frame(height: 46)
      .background(
        RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
          .fill(Theme.card.opacity(0.55))
      )
      .overlay(
        RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
          .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
          .foregroundStyle(Theme.brand.opacity(0.40))
      )
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel("在\(dayTitle(day))加一个地点")
    .listRowBackground(Color.clear)
    .listRowSeparator(.hidden)
    .listRowInsets(EdgeInsets(top: 8, leading: Theme.Space.page, bottom: 8, trailing: Theme.Space.page))
  }

  /* ---------- 范围 ---------- */

  private var scopeBar: some View {
    ChipRail {
      ForEach(model.trips) { item in
        Chip(
          title: item.name.isEmpty ? "未命名" : item.name,
          selected: tripId == item.id,
          action: {
            scope = item.id
            selectedDay = nil
          }
        )
      }
    }
  }

  /* ---------- 空态 ---------- */

  private func prompt(_ title: String, _ detail: String, _ icon: String) -> some View {
    EmptyState(
      title: title,
      message: detail,
      actionTitle: nil,
      systemImage: icon
    )
    .listRowBackground(Color.clear)
    .listRowSeparator(.hidden)
  }

  /* ---------- 日期标签 ---------- */

  private func dayTitle(_ day: Int) -> String {
    day == SpotPlan.unplanned ? "待规划" : "第 \(day) 天"
  }

  private func dayDateText(_ day: Int) -> String? {
    guard day > 0, let start = trip?.start, !start.isEmpty else { return nil }
    return TripClock.addingDays(day - 1, to: start)
  }

  private func dayShort(_ day: Int) -> String {
    guard let text = dayDateText(day) else { return "" }
    let parts = text.split(separator: "-")
    guard parts.count == 3 else { return text }
    return "\(parts[1]).\(parts[2])"
  }

  private func dayWeekday(_ day: Int) -> String {
    guard let text = dayDateText(day), let date = TripClock.parse(text) else { return "" }
    return date.formatted(.dateTime.weekday(.abbreviated))
  }

  private func numbered(_ list: [SpotView]) -> [NumberedSpot] {
    list.enumerated().map { NumberedSpot(index: $0.offset + 1, spot: $0.element) }
  }
}

/// 带序号的卡片：ForEach 的 id 只认 spot.id，序号纯粹是显示用的
private struct NumberedSpot: Identifiable {
  let index: Int
  let spot: SpotView
  var id: String { spot.id }
}

/* ============================================================
 * SpotEditorSheet —— 加 / 改一个地点
 *
 * 坐标不是必填：搜不到、路上临时想起来的地方也得能记下，
 * 只是地图上不会出现（网页版同样允许「待定位」）。
 * ============================================================ */
private struct SpotEditorSheet: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss

  let tripId: String
  let days: Int
  let isNew: Bool

  @State private var draft: SpotDraft
  @State private var latText: String
  @State private var lngText: String
  @State private var priceText: String
  @State private var error: String?

  init(draft: SpotDraft, tripId: String, days: Int, isNew: Bool) {
    _draft = State(initialValue: draft)
    self.tripId = tripId
    self.days = max(1, days)
    self.isNew = isNew
    _latText = State(initialValue: draft.lat.map { Self.text($0) } ?? "")
    _lngText = State(initialValue: draft.lng.map { Self.text($0) } ?? "")
    _priceText = State(initialValue: draft.price.map { Self.text($0) } ?? "")
  }

  var body: some View {
    NavigationStack {
      Form {
        Section {
          TextField("地点名（必填）", text: $draft.name)
          TextField("城市", text: $draft.city)
          Picker("安排到", selection: $draft.day) {
            Text("待规划").tag(0)
            ForEach(1...days, id: \.self) { day in
              Text("第 \(day) 天").tag(day)
            }
          }
        }

        Section("备注") {
          TextField("想在这儿做什么", text: $draft.note, axis: .vertical)
            .lineLimit(2...5)
        }

        Section {
          TextField("门票 / 预算（元）", text: $priceText)
            .keyboardType(.decimalPad)
          TextField("纬度", text: $latText)
            .keyboardType(.numbersAndPunctuation)
          TextField("经度", text: $lngText)
            .keyboardType(.numbersAndPunctuation)
        } header: {
          Text("细节")
        } footer: {
          Text("坐标可以空着 —— 空着的地点会标成「待定位」，不影响排序和统计。")
        }

        if let error {
          Section {
            Text(error)
              .font(Theme.Font.caption)
              .foregroundStyle(Theme.orange)
          }
        }
      }
      .navigationTitle(isNew ? "加个地点" : "编辑地点")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("取消") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("保存") { Task { await save() } }
            .disabled(!draft.isValid)
        }
      }
    }
  }

  private func save() async {
    error = nil
    guard draft.isValid else { return }

    draft.lat = Double(latText.trimmingCharacters(in: .whitespaces))
    draft.lng = Double(lngText.trimmingCharacters(in: .whitespaces))
    draft.price = Double(priceText.trimmingCharacters(in: .whitespaces))

    /* 同一条行程里地点名不重复（网页版也是这个口径） */
    if SpotPlan.contains(name: draft.trimmedName, in: model.spots(in: tripId),
                         except: isNew ? "" : draft.id) {
      error = "「\(draft.trimmedName)」已经在这趟行程里了"
      return
    }

    if isNew {
      await model.addSpot(draft, tripId: tripId)
    } else {
      await model.updateSpot(draft, tripId: tripId)
    }
    dismiss()
  }

  /// 坐标用最短表示：34.9948 而不是 34.994800000000002
  private static func text(_ value: Double) -> String {
    value == value.rounded() ? String(Int(value)) : String(format: "%.6f", value)
  }
}
