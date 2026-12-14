import SwiftUI
import TravelKit

/* ============================================================
 * TripEditorView —— 新建 / 编辑行程
 *
 * 与网页版 trips.js 的表单同口径：
 *   · 日期可以两头都空（行程待定），只填一头时按天数补齐另一头；
 *   · 预算按「元」输入，落盘时取整（网页版就是 Math.round）；
 *   · 同行人名单决定人数，已退出的不计入；
 *   · 分组写两遍（companion.group + trip.groups），否则手机设的组网页读不到。
 * ============================================================ */

struct TripEditorView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss

  /// nil = 新建
  let editing: TripView?

  /* 显式写 init：本类型有 private 的 @State，靠编译器合成的 memberwise init
     在跨文件调用时容易踩访问级别，自己写一行最省事 */
  init(editing: TripView?) {
    self.editing = editing
  }

  @State private var name = ""
  @State private var hasDates = true
  @State private var start = AppDate.today
  @State private var end = AppDate.today
  @State private var manualDays = 3
  @State private var budgetText = ""
  @State private var note = ""
  @State private var companions: [Companion] = []
  @State private var groups: [ParticipantGroup] = []
  @State private var editingCompanion: Companion?
  @State private var newName = ""
  @State private var error: String? = nil

  private var isEditing: Bool { editing != nil }

  /// 有日期时天数由区间算，没日期时用 Stepper
  private var days: Int {
    hasDates ? max(1, AppDate.days(start, end)) : max(1, manualDays)
  }

  var body: some View {
    NavigationStack {
      Form {
        Section {
          TextField("行程名称，例如：京都赏枫", text: $name)
        }

        Section {
          Toggle("日期已定", isOn: $hasDates.animation())
          if hasDates {
            DatePicker("出发", selection: $start, displayedComponents: .date)
              .environment(\.locale, Locale(identifier: "zh_CN"))
            DatePicker("返回", selection: $end, in: start..., displayedComponents: .date)
              .environment(\.locale, Locale(identifier: "zh_CN"))
            Text("共 \(days) 天")
              .font(Theme.Font.caption)
              .foregroundStyle(Theme.muted)
          } else {
            Stepper("共 \(manualDays) 天", value: $manualDays, in: 1...90)
          }
        } header: {
          Text("时间")
        } footer: {
          Text(hasDates ? "只改一头，另一头会按天数自动补齐。" : "日期定下来后随时回来补，先建行程也能记账。")
        }

        Section {
          HStack {
            Text("¥")
              .foregroundStyle(Theme.muted)
            TextField("预算，可留空", text: $budgetText)
              .keyboardType(.decimalPad)
          }
        } header: {
          Text("预算")
        }

        Section {
          ForEach(companions) { person in
            Button {
              editingCompanion = person
            } label: {
              HStack(spacing: 10) {
                Circle()
                  .fill(person.share ? Theme.accentSoft : Theme.hover)
                  .frame(width: 30, height: 30)
                  .overlay(
                    Text(String(person.name.prefix(1)))
                      .font(Theme.Font.tiny)
                      .foregroundStyle(person.share ? Theme.accentFill : Theme.faint)
                  )
                VStack(alignment: .leading, spacing: 2) {
                  Text(person.name)
                    .font(Theme.Font.body)
                    .foregroundStyle(person.retired ? Theme.faint : Theme.ink)
                  Text(detail(person))
                    .font(Theme.Font.tiny)
                    .foregroundStyle(Theme.muted)
                }
                Spacer()
                Image(systemName: "chevron.right")
                  .accessibilityHidden(true)
                  .font(.system(size: 11, weight: .semibold))
                  .foregroundStyle(Theme.faint)
              }
              .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
          }
          .onDelete { index in
            companions.remove(atOffsets: index)
          }

          HStack(spacing: 8) {
            TextField("加同行人", text: $newName)
              .submitLabel(.done)
              .onSubmit { addCompanion() }
            Button("添加") { addCompanion() }
              .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
          }
        } header: {
          Text("同行人")
        } footer: {
          Text("勾上「参与分摊」的人才会进结算。中途退出的人不会从历史账单里消失。")
        }

        Section {
          TextField("备注", text: $note, axis: .vertical)
            .lineLimit(2...5)
        }

        if let error {
          Section {
            Text(error)
              .font(Theme.Font.caption)
              .foregroundStyle(Theme.red)
          }
        }
      }
      .navigationTitle(isEditing ? "编辑行程" : "新建行程")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("取消") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button(isEditing ? "保存" : "创建") { Task { await save() } }
            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
        }
      }
      .sheet(item: $editingCompanion) { person in
        CompanionEditorSheet(person: person) { updated in
          if let idx = companions.firstIndex(where: { $0.id == updated.id }) {
            companions[idx] = updated
          }
          rebuildGroups()
        }
      }
      .onAppear(perform: load)
    }
  }

  private func detail(_ person: Companion) -> String {
    var parts: [String] = []
    if !person.share { parts.append("不参与分摊") }
    if !person.group.isEmpty { parts.append(person.group) }
    if !person.until.isEmpty { parts.append("到 \(AppDate.display(person.until))") }
    if person.retired { parts.append("已退出") }
    return parts.isEmpty ? "参与分摊" : parts.joined(separator: " · ")
  }

  private func load() {
    guard let trip = editing else {
      start = AppDate.today
      end = AppDate.today
      return
    }
    name = trip.name
    budgetText = trip.budget > 0 ? String(format: "%.0f", trip.budget) : ""
    note = trip.raw["note"]?.textValue ?? ""
    companions = trip.companions
    groups = trip.groups
    hasDates = !trip.start.isEmpty
    if let d = AppDate.date(trip.start) { start = d }
    if let d = AppDate.date(trip.end) { end = d }
    /* 脏数据里 end 早于 start 会让 DatePicker 的 `start...` 区间非法，先把顺序摆正 */
    if end < start { end = start }
    manualDays = trip.totalDays
    /* 老数据只有 days 没有日期时，按天数给个默认区间，别让用户面对两个今天的日期 */
    if !hasDates { manualDays = max(1, trip.raw["days"]?.intValue ?? 3) }
  }

  private func addCompanion() {
    let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }
    newName = ""
    companions.append(Companion(id: UID.next("cp"), name: String(trimmed.prefix(12))))
  }

  /// 每次改完同行人重算分组：只保留还存在的成员
  private func rebuildGroups() {
    let alive = Set(companions.map(\.id))
    groups = groups.map { g in
      ParticipantGroup(id: g.id, name: g.name, members: g.members.filter { alive.contains($0) })
    }.filter { !$0.members.isEmpty }

    /* 同伴身上填的组名也要能反过来变成分组，否则手机设的组永远只在 companion.group 里 */
    for person in companions {
      let group = person.group.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !group.isEmpty else { continue }
      if let idx = groups.firstIndex(where: { $0.name == group }) {
        if !groups[idx].members.contains(person.id) {
          groups[idx].members.append(person.id)
        }
      } else {
        groups.append(ParticipantGroup(id: UID.next("grp"), name: group, members: [person.id]))
      }
    }
    /* 只有一个人的组照旧留着：结算会跳过它，但删掉就丢了用户填的组名 */
  }

  private func save() async {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else {
      error = "请填写行程名称"
      return
    }
    if hasDates && end < start {
      error = "返回日期不能早于出发日期"
      return
    }
    rebuildGroups()

    let budget = Double(budgetText.replacingOccurrences(of: ",", with: ".")) ?? 0
    let draft = TripDraft(
      id: editing?.id ?? "",
      name: trimmed,
      start: hasDates ? AppDate.text(start) : "",
      end: hasDates ? AppDate.text(end) : "",
      days: days,
      budget: budget,
      cover: editing?.cover ?? "",
      note: note,
      companions: companions,
      groups: groups
    )
    await model.saveTrip(draft)
    dismiss()
  }
}

/* ---------- 同行人明细 ---------- */
struct CompanionEditorSheet: View {
  @Environment(\.dismiss) private var dismiss

  let person: Companion
  let onSave: (Companion) -> Void

  @State private var name: String
  @State private var share: Bool
  @State private var group: String
  @State private var retired: Bool
  @State private var hasUntil: Bool
  @State private var until: Date

  init(person: Companion, onSave: @escaping (Companion) -> Void) {
    self.person = person
    self.onSave = onSave
    _name = State(initialValue: person.name)
    _share = State(initialValue: person.share)
    _group = State(initialValue: person.group)
    _retired = State(initialValue: person.retired)
    _hasUntil = State(initialValue: !person.until.isEmpty)
    _until = State(initialValue: AppDate.date(person.until) ?? AppDate.today)
  }

  var body: some View {
    NavigationStack {
      Form {
        Section {
          TextField("名字", text: $name)
          TextField("分组，例如：老张家", text: $group)
        }

        Section {
          Toggle("参与分摊", isOn: $share)
          Toggle("已退出", isOn: $retired)
        } footer: {
          Text("退出后不再承担新账单，但ta历史上垫付的钱照样计入结算。")
        }

        Section {
          Toggle("设中途退出日期", isOn: $hasUntil.animation())
          if hasUntil {
            DatePicker("到此为止", selection: $until, displayedComponents: .date)
              .environment(\.locale, Locale(identifier: "zh_CN"))
          }
        } footer: {
          Text("这一天之后的新账单不再算 ta。")
        }
      }
      .navigationTitle("同行人")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("取消") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("完成") {
            var copy = person
            copy.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
            copy.share = share
            copy.group = group.trimmingCharacters(in: .whitespacesAndNewlines)
            copy.retired = retired
            copy.until = hasUntil ? AppDate.text(until) : ""
            onSave(copy)
            dismiss()
          }
          .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
        }
      }
    }
    .presentationDetents([.medium, .large])
  }
}
