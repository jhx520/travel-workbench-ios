import SwiftUI
import TravelKit

/* ============================================================
 * PackView —— 打包清单
 *
 * 网页版的清单是「分类分组的勾选表 + 顶部进度条」。
 * 原生版保留这个结构，但把交互换成 List 自带的能力：
 *   · 点一行就勾选（不用先点复选框再点确认）
 *   · 左滑删除
 *   · 底部一个常驻输入框，边想边加
 * 分类色只用来点一个小圆点，不铺满整行 —— 六种颜色铺满会像表格而不像清单。
 * ============================================================ */

struct PackView: View {
  @Environment(AppModel.self) private var model
  @State private var scope = ""
  @State private var draft = ""
  @State private var addingCategory = "life"
  @FocusState private var inputFocused: Bool

  private var items: [PackingItem] { model.packing(for: scope) }

  private var doneCount: Int { items.filter(\.done).count }

  private var activeTrip: TripView? {
    scope.isEmpty ? nil : model.trip(withId: scope)
  }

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

  var body: some View {
    NavigationStack {
      List {
        Section {
          scopeBar
            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 6, trailing: 0))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)

          progressCard
            .listRowInsets(EdgeInsets(top: 0, leading: Theme.Space.page, bottom: 6, trailing: Theme.Space.page))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }

        if items.isEmpty {
          Section {
            VStack(spacing: 8) {
              Image(systemName: "checklist")
                .font(.system(size: 28))
                .foregroundStyle(Theme.faint)
              Text("清单还是空的")
                .font(Theme.Font.headline)
                .foregroundStyle(Theme.ink)
              Text("在下面输入要带的东西，选中分类后按回车")
                .font(Theme.Font.caption)
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 30)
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
            HStack(spacing: 6) {
              Text(group.cat.name)
              Text("\(group.items.filter(\.done).count)/\(group.items.count)")
                .foregroundStyle(Theme.faint)
            }
            .font(Theme.Font.tiny)
            .textCase(nil)
          }
        }

        if !others.isEmpty {
          Section("其他") {
            ForEach(others) { item in
              row(item, title: PackCategory.name(of: item.cat))
            }
          }
        }
      }
      .listStyle(.insetGrouped)
      .scrollContentBackground(.hidden)
      .background(Theme.canvas)
      .safeAreaInset(edge: .bottom) { inputBar }
      .navigationTitle("准备")
      .refreshable {
        do { try await model.refresh() } catch { }
      }
    }
  }

  /* ---------- 单行 ---------- */
  private func row(_ item: PackingItem, title: String) -> some View {
    Button {
      Task { await model.togglePacking(id: item.id) }
    } label: {
      HStack(spacing: 11) {
        Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
          .font(.system(size: 19))
          .foregroundStyle(item.done ? Theme.accentFill : Theme.faint)
          .accessibilityHidden(true)

        Text(item.name)
          .font(Theme.Font.body)
          .foregroundStyle(item.done ? Theme.faint : Theme.ink)
          .strikethrough(item.done, color: Theme.faint)
          .lineLimit(1)

        Spacer(minLength: 6)

        Circle()
          .fill(Color(hexString: PackCategory.colorHex(item.cat)))
          .frame(width: 7, height: 7)
          .accessibilityHidden(true)
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    /* 勾选状态是这一行的全部信息，VoiceOver 光读名字听不出来；
       说成「已打包 / 还没打包」比读一遍图标名有用 */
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

  /* ---------- 进度 ---------- */
  private var progressCard: some View {
    let pct = items.isEmpty ? 0 : Double(doneCount) / Double(items.count)
    return VStack(alignment: .leading, spacing: 10) {
      HStack(alignment: .firstTextBaseline) {
        Text("\(doneCount)")
          .font(.system(size: 26, weight: .bold, design: .rounded))
          .foregroundStyle(Theme.ink)
        Text("/ \(items.count) 件已备好")
          .font(Theme.Font.caption)
          .foregroundStyle(Theme.muted)
        Spacer()
        if pct >= 1 && !items.isEmpty {
          Label("齐了", systemImage: "checkmark.seal.fill")
            .font(Theme.Font.tiny)
            .foregroundStyle(Theme.green)
        }
      }

      GeometryReader { geo in
        ZStack(alignment: .leading) {
          Capsule().fill(Theme.hover)
          Capsule()
            .fill(Theme.accentFill)
            .frame(width: geo.size.width * pct)
        }
      }
      .frame(height: 7)
    }
    .padding(Theme.Space.card)
    .frame(maxWidth: .infinity, alignment: .leading)
    .cardSurface()
  }

  /* ---------- 范围 ---------- */
  private var scopeBar: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 8) {
        scopeChip("全局", value: "")
        ForEach(model.trips) { trip in
          scopeChip(trip.name, value: trip.id)
        }
      }
      .padding(.horizontal, Theme.Space.page)
      .padding(.vertical, 2)
    }
  }

  private func scopeChip(_ title: String, value: String) -> some View {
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

  /* ---------- 底部输入条 ----------
     悬浮在内容之上，是整屏唯一的玻璃层（加上 tab bar 一共两层） */
  private var inputBar: some View {
    VStack(spacing: 8) {
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 7) {
          ForEach(PackCategory.all) { cat in
            let on = addingCategory == cat.id
            Button {
              addingCategory = cat.id
            } label: {
              HStack(spacing: 5) {
                Circle()
                  .fill(Color(hexString: PackCategory.colorHex(cat.id)))
                  .frame(width: 7, height: 7)
                Text(cat.name)
                  .font(Theme.Font.tiny)
              }
              .foregroundStyle(on ? Color.white : Theme.muted)
              .padding(.horizontal, 10)
              .padding(.vertical, 6)
              .background(on ? Color(hexString: PackCategory.colorHex(cat.id)).opacity(0.9) : Theme.card,
                          in: Capsule())
            }
            .buttonStyle(.plain)
          }
        }
        .padding(.horizontal, 2)
      }

      HStack(spacing: 8) {
        TextField("要带什么？", text: $draft)
          .font(Theme.Font.body)
          .focused($inputFocused)
          .submitLabel(.done)
          .onSubmit { Task { await submit() } }
          .padding(.horizontal, 14)
          .padding(.vertical, 11)
          .background(Theme.card, in: Capsule())
          .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 0.8))

        Button {
          Task { await submit() }
        } label: {
          Image(systemName: "arrow.up")
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 40, height: 40)
            .background(draft.trimmingCharacters(in: .whitespaces).isEmpty
                        ? Theme.faint : Theme.accentFill, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("加入清单")
        .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
      }
    }
    .padding(.horizontal, Theme.Space.page)
    .padding(.top, 10)
    .padding(.bottom, 6)
    .background(.ultraThinMaterial)
    .overlay(alignment: .top) {
      Rectangle().fill(Theme.line).frame(height: 0.6)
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
