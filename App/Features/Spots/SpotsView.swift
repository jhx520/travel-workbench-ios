import SwiftUI
import TravelKit

/* ============================================================
 * SpotsView —— 行程规划（地点 / 按天排布）
 *
 * 网页版这一页上半是地图、下半是按天排布的规划板。原生版先做板：
 * 「哪天去哪几个地方、顺序怎么排」是这一页真正在解决的事，
 * 地图是它的可视化，不是它的前提。
 *
 * 交互全部走系统原生：
 *   · 点一行 → 编辑（改名字、改在第几天、填坐标）
 *   · 左滑 → 删除
 *   · 右上「排序」→ List 的 onMove，当天内拖动改顺序
 *
 * 跨天拖动故意没做：List 的 onMove 只在自己那一段里生效，
 * 硬做跨段的拖拽要么自己写手势（脆弱），要么骗用户。
 * 改「第几天」放在编辑页的选择器里，一步到位还不容易拖错。
 * ============================================================ */

struct SpotsView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.horizontalSizeClass) private var sizeClass
  @State private var scope = ""
  @State private var editing: SpotDraft?
  @State private var showingMap = false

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

  private var locatedCount: Int { spots.filter(\.located).count }

  var body: some View {
    if wide {
      HStack(spacing: 0) {
        listScreen
          .frame(width: 400)
        Divider().overlay(Theme.line)
        TripRouteMap(groups: groups)
      }
      .background(Theme.canvas)
    } else {
      listScreen
    }
  }

  private var listScreen: some View {
    NavigationStack {
      List {
        Section {
          scopeBar
            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 6, trailing: 0))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)

          if !spots.isEmpty {
            summaryCard
              .listRowInsets(EdgeInsets(top: 0, leading: Theme.Space.page, bottom: 6, trailing: Theme.Space.page))
              .listRowBackground(Color.clear)
              .listRowSeparator(.hidden)
          }
        }

        if tripId.isEmpty {
          Section { prompt("先建一趟行程", "「行程」页右上角 + 新建一趟，规划才有地方挂", "airplane") }
        } else if spots.isEmpty {
          Section { prompt("还没排任何地点", "点右上角 + 加一个；地点会先落在「待规划」，再挪到具体哪天", "mappin.and.ellipse") }
        }

        ForEach(groups) { group in
          Section {
            ForEach(numbered(group.spots)) { entry in
              row(entry)
            }
            .onMove { from, to in
              Task { await model.moveSpot(day: group.day, from: from, to: to, tripId: tripId) }
            }
          } header: {
            HStack(spacing: 6) {
              Text(dayLabel(group.day))
              Spacer()
              Text("\(group.spots.count) 个")
                .foregroundStyle(Theme.faint)
            }
            .font(Theme.Font.tiny)
            .textCase(nil)
          }
        }
      }
      .listStyle(.insetGrouped)
      .scrollContentBackground(.hidden)
      .background(Theme.canvas)
      .navigationTitle("规划")
      .toolbar {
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
            editing = SpotDraft(day: groups.first { $0.day > 0 }?.day ?? 0)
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

  /* ---------- 单行 ---------- */

  private func row(_ entry: NumberedSpot) -> some View {
    let spot = entry.spot
    return Button {
      editing = SpotDraft(editing: spot)
    } label: {
      HStack(spacing: 11) {
        /* 当天的第几个点：顺序就是路线，所以这个序号不是装饰 */
        Text("\(entry.index)")
          .font(.system(size: 12, weight: .semibold, design: .rounded))
          .foregroundStyle(Theme.accentFill)
          .frame(width: 24, height: 24)
          .background(Theme.accentSoft, in: Circle())

        VStack(alignment: .leading, spacing: 2) {
          Text(spot.name)
            .font(Theme.Font.body)
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
          if !spot.subtitle.isEmpty {
            Text(spot.subtitle)
              .font(Theme.Font.tiny)
              .foregroundStyle(Theme.muted)
              .lineLimit(1)
          }
        }

        Spacer(minLength: 6)

        if let price = spot.price, price > 0 {
          Text("¥" + String(Int(price.rounded())))
            .font(Theme.Font.tiny)
            .foregroundStyle(Theme.muted)
        }

        Image(systemName: spot.located ? "mappin.circle.fill" : "mappin.slash")
          .font(.system(size: 13))
          .foregroundStyle(spot.located ? Theme.accentFill : Theme.faint)
          .accessibilityHidden(true)
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    /* 序号 + 名字 + 城市 + 有没有坐标，是这张卡的全部信息；
       逐个子元素读一遍会很啰嗦，合成一句 */
    .accessibilityLabel(
      "第 \(entry.index) 站 \(spot.name)"
      + (spot.subtitle.isEmpty ? "" : "，\(spot.subtitle)")
      + (spot.located ? "" : "，待定位")
    )
    .accessibilityHint("轻点编辑这个地点")
    .listRowBackground(Theme.card)
    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
      Button(role: .destructive) {
        Task { await model.deleteSpot(id: spot.id, tripId: tripId) }
      } label: {
        Label("删除", systemImage: "trash")
      }
    }
  }

  /* ---------- 统计 ---------- */

  private var summaryCard: some View {
    HStack(alignment: .firstTextBaseline, spacing: 6) {
      Text("\(spots.count)")
        .font(.system(size: 24, weight: .bold, design: .rounded))
        .foregroundStyle(Theme.ink)
      Text("个地点")
        .font(Theme.Font.caption)
        .foregroundStyle(Theme.muted)
      Spacer()
      if locatedCount < spots.count {
        Text("\(spots.count - locatedCount) 个待定位")
          .font(Theme.Font.tiny)
          .foregroundStyle(Theme.orange)
      } else {
        Label("都有坐标", systemImage: "location.fill")
          .font(Theme.Font.tiny)
          .foregroundStyle(Theme.green)
      }
    }
    .padding(Theme.Space.card)
    .frame(maxWidth: .infinity, alignment: .leading)
    .cardSurface()
  }

  /* ---------- 范围 ---------- */

  private var scopeBar: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 8) {
        ForEach(model.trips) { item in
          scopeChip(item.name, value: item.id)
        }
      }
      .padding(.horizontal, Theme.Space.page)
      .padding(.vertical, 2)
    }
  }

  private func scopeChip(_ title: String, value: String) -> some View {
    let on = tripId == value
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

  /* ---------- 空态 ---------- */

  private func prompt(_ title: String, _ detail: String, _ icon: String) -> some View {
    VStack(spacing: 8) {
      Image(systemName: icon)
        .font(.system(size: 28))
        .foregroundStyle(Theme.faint)
      Text(title)
        .font(Theme.Font.headline)
        .foregroundStyle(Theme.ink)
      Text(detail)
        .font(Theme.Font.caption)
        .foregroundStyle(Theme.muted)
        .multilineTextAlignment(.center)
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 30)
    .listRowBackground(Color.clear)
    .listRowSeparator(.hidden)
  }

  /* ---------- 日期标签 ---------- */

  private func dayLabel(_ day: Int) -> String {
    guard day != SpotPlan.unplanned else { return "待规划" }
    guard let start = trip?.start, !start.isEmpty,
          let text = TripClock.addingDays(day - 1, to: start),
          let date = TripClock.parse(text) else { return "第 \(day) 天" }
    return "第 \(day) 天 · " + date.formatted(.dateTime.month().day())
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

    /* 同一条行程里地点名不重复（网页版也是这个口径），
       在这里挡比让 model 静默返回空串好 —— 至少看得见原因 */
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
