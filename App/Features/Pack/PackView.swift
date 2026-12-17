import SwiftUI
import TravelKit

/* ============================================================
 * PackView —— 打包清单
 *
 * 网页版的清单是「分类分组的勾选表 + 顶部进度条」。
 * 原生版保留结构，交互全部走系统原生：
 *   · 点一行就勾选（渐变实心 + 白勾 + 划线）
 *   · 左滑删除
 *   · 底部玻璃快加条，边想边加
 * ============================================================ */

struct PackView: View {
  @Environment(AppModel.self) private var model
  @State private var scope = ""
  @State private var draft = ""
  @State private var addingCategory = "life"
  @State private var feedbackTick = 0
  @FocusState private var inputFocused: Bool

  private var items: [PackingItem] { model.packing(for: scope) }

  private var doneCount: Int { items.filter(\.done).count }

  /// 四类固定顺序，空分类不显示
  private var groups: [PackGroup] {
    PackCategory.all.compactMap { cat in
      let list = items.filter { $0.cat == cat.id }
      return list.isEmpty ? nil : PackGroup(cat: cat, items: list)
    }
  }

  /// 分类不在内置四类里的条目（网页版允许自建分类，别把它们弄丢）
  private var others: [PackingItem] {
    let known = Set(PackCategory.all.map(\.id))
    return items.filter { !known.contains($0.cat) }
  }

  /// 还没打包的东西里哪个分类最多
  private var heaviestCategory: String? {
    let pending = items.filter { !$0.done }
    guard !pending.isEmpty else { return nil }
    let counts = Dictionary(grouping: pending, by: \.cat).mapValues(\.count)
    guard let top = counts.max(by: { $0.value < $1.value }) else { return nil }
    return PackCategory.name(of: top.key)
  }

  var body: some View {
    NavigationStack {
      List {
        Section {
          if model.trips.count > 1 || !scope.isEmpty {
            scopeBar
              .listRowInsets(EdgeInsets(top: 2, leading: 0, bottom: 4, trailing: 0))
              .listRowBackground(Color.clear)
              .listRowSeparator(.hidden)
          }

          progressCard
            .listRowInsets(EdgeInsets(top: 0, leading: Theme.Space.page, bottom: 6, trailing: Theme.Space.page))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }

        if items.isEmpty {
          Section {
            SurfaceCard(padding: 4) {
              EmptyState(
                title: "清单还是空的",
                message: "在下面输入要带的东西，选中分类后按回车。",
                actionTitle: nil,
                systemImage: "checklist"
              )
            }
            .listRowInsets(EdgeInsets(top: 0, leading: Theme.Space.page, bottom: 6, trailing: Theme.Space.page))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
          }
        }

        ForEach(groups) { group in
          Section {
            ForEach(group.items) { item in
              row(item, title: group.cat.name)
            }
          } header: {
            groupHeader(group)
          }
        }

        if !others.isEmpty {
          Section {
            ForEach(others) { item in
              row(item, title: PackCategory.name(of: item.cat))
            }
          } header: {
            HStack(spacing: 6) {
              Text("其他")
                .font(Theme.Font.caption.weight(.semibold))
                .foregroundStyle(Theme.ink)
              Text("\(others.filter(\.done).count)/\(others.count)")
                .font(Theme.Font.tiny)
                .foregroundStyle(Theme.faint)
              Spacer()
            }
            .textCase(nil)
          }
        }
      }
      .listStyle(.insetGrouped)
      .scrollContentBackground(.hidden)
      .background(PaperBackdrop())
      .safeAreaInset(edge: .bottom) { inputBar }
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .principal) {
          Text("准备")
            .font(Theme.Font.displayS)
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
      }
      .refreshable {
        do { try await model.refresh() } catch { }
      }
      .sensoryFeedback(.success, trigger: feedbackTick)
    }
  }

  /* ---------- 单行 ---------- */

  private func row(_ item: PackingItem, title: String) -> some View {
    Button {
      feedbackTick += 1
      Task { await model.togglePacking(id: item.id) }
    } label: {
      HStack(spacing: 12) {
        ZStack {
          if item.done {
            Circle()
              .fill(Theme.gradBrand)
              .frame(width: 24, height: 24)
            Image(systemName: "checkmark")
              .font(.system(size: 12, weight: .bold))
              .foregroundStyle(.white)
              .symbolEffect(.bounce, value: item.done)
          } else {
            Circle()
              .strokeBorder(Theme.faint.opacity(0.8), lineWidth: 1.6)
              .frame(width: 24, height: 24)
          }
        }
        .frame(width: 24, height: 24)
        .accessibilityHidden(true)

        Text(item.name)
          .font(Theme.Font.body.weight(item.done ? .regular : .medium))
          .foregroundStyle(item.done ? Theme.muted : Theme.ink)
          .strikethrough(item.done, color: Theme.faint)
          .lineLimit(1)

        Spacer(minLength: 6)

        Circle()
          .fill(Color(hexString: PackCategory.colorHex(item.cat)))
          .frame(width: 7, height: 7)
          .accessibilityHidden(true)
      }
      .frame(minHeight: 28)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .animation(Theme.Motion.press, value: item.done)
    /* 勾选状态是这一行的全部信息，VoiceOver 光读名字听不出来 */
    .accessibilityLabel(item.done ? "已打包：\(item.name)" : "还没打包：\(item.name)")
    .accessibilityHint("轻点切换是否已打包")
    .listRowBackground(Theme.card)
    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
      Button(role: .destructive) {
        Task { await model.deletePackingItem(id: item.id) }
      } label: {
        Label("删除", systemImage: "trash")
      }
    }
  }

  /* ---------- 分类头：eyebrow + 计数 + 细进度条 ---------- */

  private func groupHeader(_ group: PackGroup) -> some View {
    let done = group.items.filter(\.done).count
    let total = max(1, group.items.count)
    return HStack(spacing: 8) {
      Text(group.cat.name)
        .font(Theme.Font.caption.weight(.semibold))
        .foregroundStyle(Theme.ink)
      Text("\(done)/\(group.items.count)")
        .font(Theme.Font.number(.caption2, weight: .semibold))
        .foregroundStyle(Theme.faint)
      Spacer(minLength: 8)
      ProgressBar(value: Double(done) / Double(total), height: 4)
        .frame(width: 64)
    }
    .textCase(nil)
    .accessibilityElement(children: .combine)
    .accessibilityLabel("\(group.cat.name)，已打包 \(done) / \(group.items.count)")
  }

  /* ---------- 进度 ---------- */

  private var progressCard: some View {
    let pct = items.isEmpty ? 0 : Double(doneCount) / Double(items.count)
    let remaining = items.count - doneCount
    return SurfaceCard {
      HStack(spacing: 16) {
        ProgressRing(value: pct, size: 72, lineWidth: 7, label: "打包进度")
        VStack(alignment: .leading, spacing: 5) {
          Text("打包进度")
            .font(Theme.Font.eyebrow)
            .tracking(0.8)
            .foregroundStyle(Theme.muted)
          AmountText(
            text: "\(doneCount)/\(items.count)",
            font: Theme.Font.number(.title, weight: .bold)
          )
          Text(statusLine(remaining: remaining))
            .font(Theme.Font.caption)
            .foregroundStyle(remaining == 0 && !items.isEmpty ? Theme.green : Theme.muted)
            .lineLimit(2)
        }
        Spacer(minLength: 0)
      }
    }
  }

  private func statusLine(remaining: Int) -> String {
    if items.isEmpty { return "还没有物品" }
    if remaining == 0 { return "都齐了" }
    if let cat = heaviestCategory { return "还差 \(remaining) 件 · \(cat) 最多" }
    return "还差 \(remaining) 件"
  }

  /* ---------- 范围 ---------- */

  private var scopeBar: some View {
    ChipRail {
      Chip(title: "全局", selected: scope.isEmpty, action: { scope = "" })
      ForEach(model.trips) { trip in
        Chip(
          title: trip.name.isEmpty ? "未命名" : trip.name,
          selected: scope == trip.id,
          action: { scope = trip.id }
        )
      }
    }
  }

  /* ---------- 底部玻璃快加条 ---------- */

  private var inputBar: some View {
    GlassBar {
      VStack(spacing: 8) {
        ScrollView(.horizontal) {
          HStack(spacing: 7) {
            ForEach(PackCategory.all) { cat in
              let on = addingCategory == cat.id
              let color = Color(hexString: PackCategory.colorHex(cat.id))
              Button {
                addingCategory = cat.id
              } label: {
                HStack(spacing: 5) {
                  Circle()
                    .fill(on ? Color.white.opacity(0.9) : color)
                    .frame(width: 7, height: 7)
                  Text(cat.name)
                    .font(Theme.Font.tiny)
                }
                .foregroundStyle(on ? Color.white : Theme.ink2)
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(on ? color : Theme.card.opacity(0.85), in: Capsule())
                .contentShape(Capsule())
              }
              .buttonStyle(.plain)
              .accessibilityAddTraits(on ? AccessibilityTraits.isSelected : AccessibilityTraits())
            }
          }
        }
        .scrollIndicators(.hidden)

        HStack(spacing: 8) {
          TextField("要带什么？", text: $draft)
            .font(Theme.Font.body)
            .focused($inputFocused)
            .submitLabel(.done)
            .onSubmit { Task { await submit() } }
            .padding(.horizontal, 14)
            .frame(height: 40)
            .background(Theme.card.opacity(0.9), in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 0.8))

          Button {
            Task { await submit() }
          } label: {
            Image(systemName: "arrow.up")
              .font(.system(size: 15, weight: .bold))
              .foregroundStyle(.white)
              .frame(width: 40, height: 40)
              .background(
                draft.trimmingCharacters(in: .whitespaces).isEmpty
                  ? AnyShapeStyle(Theme.faint)
                  : AnyShapeStyle(Theme.gradBrand),
                in: Circle()
              )
          }
          .buttonStyle(PressableStyle())
          .accessibilityLabel("加入清单")
          .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
        }
      }
    }
  }

  private func submit() async {
    let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return }
    draft = ""
    await model.addPackingItem(name: text, cat: addingCategory, tripId: scope)
    inputFocused = true
  }
}

/* 分类色属于界面，放在 App 这边。
   色值照抄网页版 PACK_CATS，同一条清单在两端颜色一致。 */
extension PackCategory {
  static func colorHex(_ key: String) -> String {
    switch key {
    case "doc": return "#2f6fed"
    case "clothes": return "#8b5cf6"
    case "elec": return "#22c1a5"
    default: return "#f5a623"
    }
  }
}

/// 一个分类下的一组清单项
private struct PackGroup: Identifiable {
  let cat: PackCategory
  var items: [PackingItem]
  var id: String { cat.id }
}
