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
 *
 * 版面：卡片式分组（名称 / 时间 / 预算 / 同行人 / 备注）+ 底部渐变主按钮，
 * 不再用系统 Form；DatePicker、Stepper、TextField 仍是原生控件。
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

  private var trimmedName: String {
    name.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(spacing: 14) {
          nameCard
          timeCard
          budgetCard
          companionsCard
          noteCard

          if let error {
            errorLine(error)
          }

          PrimaryButton(
            title: isEditing ? "保存修改" : "创建行程",
            systemImage: "checkmark",
            isEnabled: !trimmedName.isEmpty
          ) {
            Task { await save() }
          }
          .padding(.top, 4)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 28)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
      }
      .background(PaperBackdrop())
      .scrollDismissesKeyboard(.interactively)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .principal) {
          Text(isEditing ? "编辑行程" : "新建行程")
            .font(Theme.Font.displayS)
            .foregroundStyle(Theme.ink)
        }
        ToolbarItem(placement: .cancellationAction) {
          Button("取消") { dismiss() }
            .foregroundStyle(Theme.ink2)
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

  /* ---------- 卡片 ---------- */

  private var nameCard: some View {
    SurfaceCard {
      VStack(alignment: .leading, spacing: 8) {
        eyebrow("行程名称")
        TextField("例如：京都赏枫", text: $name)
          .font(Theme.Font.title.weight(.semibold))
          .foregroundStyle(Theme.ink)
          .submitLabel(.done)
          .padding(.horizontal, 14)
          .frame(minHeight: 50)
          .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
              .fill(Theme.cardAlt)
          )
      }
    }
  }

  private var timeCard: some View {
    SurfaceCard {
      VStack(alignment: .leading, spacing: 0) {
        eyebrow("时间")
        Toggle(isOn: $hasDates.animation()) {
          Text("日期已定")
            .font(Theme.Font.body)
            .foregroundStyle(Theme.ink)
        }
        .tint(Theme.brand)
        .frame(minHeight: 44)

        if hasDates {
          hairline
          formRow("出发") {
            DatePicker("出发", selection: $start, displayedComponents: .date)
              .labelsHidden()
              .environment(\.locale, Locale(identifier: "zh_CN"))
          }
          hairline
          formRow("返回") {
            DatePicker("返回", selection: $end, in: start..., displayedComponents: .date)
              .labelsHidden()
              .environment(\.locale, Locale(identifier: "zh_CN"))
          }
          hairline
          HStack(spacing: 8) {
            Text("共 \(days) 天")
              .font(Theme.Font.number(.subheadline, weight: .semibold))
              .foregroundStyle(Theme.brand)
              .padding(.horizontal, 12)
              .frame(height: 30)
              .background(Capsule().fill(Theme.brandSoft))
              .contentTransition(.numericText())
            Spacer(minLength: 0)
          }
          .frame(minHeight: 44)
        } else {
          hairline
          Stepper(value: $manualDays, in: 1...90) {
            Text("共 \(manualDays) 天")
              .font(Theme.Font.number(.body, weight: .medium))
              .foregroundStyle(Theme.ink)
              .contentTransition(.numericText())
          }
          .frame(minHeight: 44)
        }

        Text(hasDates ? "只改一头，另一头会按天数自动补齐。" : "日期定下来后随时回来补，先建行程也能记账。")
          .font(Theme.Font.caption)
          .foregroundStyle(Theme.muted)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.top, 6)
      }
    }
  }

  private var budgetCard: some View {
    SurfaceCard {
      VStack(alignment: .leading, spacing: 8) {
        eyebrow("预算")
        HStack(spacing: 8) {
          Text("¥")
            .font(Theme.Font.number(.title3, weight: .semibold))
            .foregroundStyle(Theme.muted)
          TextField("预算，可留空", text: $budgetText)
            .font(Theme.Font.number(.title3, weight: .semibold))
            .foregroundStyle(Theme.ink)
            .keyboardType(.decimalPad)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 50)
        .background(
          RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Theme.cardAlt)
        )
      }
    }
  }

  private var companionsCard: some View {
    SurfaceCard {
      VStack(alignment: .leading, spacing: 0) {
        HStack(alignment: .lastTextBaseline, spacing: 8) {
          eyebrow("同行人")
          Spacer(minLength: 8)
          if !companions.isEmpty {
            Text("\(companions.count) 人")
              .font(Theme.Font.number(.caption, weight: .semibold))
              .foregroundStyle(Theme.muted)
          }
        }
        .padding(.bottom, 6)

        ForEach(companions) { person in
          Button {
            editingCompanion = person
          } label: {
            HStack(spacing: 10) {
              Circle()
                .fill(person.share ? Theme.brandSoft : Theme.line)
                .frame(width: 34, height: 34)
                .overlay(
                  Text(String(person.name.prefix(1)))
                    .font(Theme.Font.caption.weight(.semibold))
                    .foregroundStyle(person.share ? Theme.brand : Theme.faint)
                )
                .accessibilityHidden(true)
              VStack(alignment: .leading, spacing: 2) {
                Text(person.name)
                  .font(Theme.Font.body.weight(.medium))
                  .foregroundStyle(person.retired ? Theme.faint : Theme.ink)
                Text(detail(person))
                  .font(Theme.Font.tiny)
                  .foregroundStyle(Theme.muted)
              }
              Spacer(minLength: 8)
              Image(systemName: "chevron.right")
                .accessibilityHidden(true)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.faint)
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
          }
          .buttonStyle(PressableStyle())
          .accessibilityElement(children: .combine)
          .accessibilityHint("编辑这位同行人")
        }
        .onDelete { index in
          companions.remove(atOffsets: index)
        }

        hairline

        HStack(spacing: 8) {
          TextField("加同行人", text: $newName)
            .font(Theme.Font.body)
            .foregroundStyle(Theme.ink)
            .submitLabel(.done)
            .onSubmit { addCompanion() }
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(
              RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Theme.cardAlt)
            )
          Button {
            addCompanion()
          } label: {
            Text("添加")
              .font(Theme.Font.caption.weight(.semibold))
              .foregroundStyle(.white)
              .padding(.horizontal, 16)
              .frame(height: 44)
              .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                  .fill(Theme.gradBrand)
                  .opacity(newName.trimmingCharacters(in: .whitespaces).isEmpty ? 0.4 : 1)
              )
          }
          .buttonStyle(PressableStyle())
          .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding(.top, 10)

        Text("勾上「参与分摊」的人才会进结算。中途退出的人不会从历史账单里消失。")
          .font(Theme.Font.caption)
          .foregroundStyle(Theme.muted)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.top, 8)
      }
    }
  }

  private var noteCard: some View {
    SurfaceCard {
      VStack(alignment: .leading, spacing: 8) {
        eyebrow("备注")
        TextField("备注", text: $note, axis: .vertical)
          .font(Theme.Font.body)
          .foregroundStyle(Theme.ink)
          .lineLimit(2...5)
          .padding(.horizontal, 14)
          .padding(.vertical, 12)
          .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
              .fill(Theme.cardAlt)
          )
      }
    }
  }

  private func errorLine(_ message: String) -> some View {
    HStack(alignment: .top, spacing: 8) {
      Image(systemName: "exclamationmark.triangle.fill")
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(Theme.red)
        .accessibilityHidden(true)
      Text(message)
        .font(Theme.Font.caption)
        .foregroundStyle(Theme.red)
      Spacer(minLength: 0)
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 10)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(
      RoundedRectangle(cornerRadius: 14, style: .continuous)
        .fill(Theme.redSoft)
    )
  }

  /* ---------- 小组件 ---------- */

  private func eyebrow(_ text: String) -> some View {
    Text(text)
      .font(Theme.Font.eyebrow)
      .tracking(0.8)
      .foregroundStyle(Theme.muted)
  }

  private func formRow<T: View>(_ title: String, @ViewBuilder content: () -> T) -> some View {
    HStack(spacing: 8) {
      Text(title)
        .font(Theme.Font.body)
        .foregroundStyle(Theme.ink2)
      Spacer(minLength: 8)
      content()
    }
    .frame(minHeight: 44)
  }

  private var hairline: some View {
    Divider().overlay(Theme.line)
  }

  /* ---------- 数据 ---------- */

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

  private var trimmedName: String {
    name.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(spacing: 14) {
          SurfaceCard {
            VStack(alignment: .leading, spacing: 10) {
              eyebrow("名字")
              field("名字", text: $name)
              eyebrow("分组")
              field("分组，例如：老张家", text: $group)
            }
          }

          SurfaceCard {
            VStack(alignment: .leading, spacing: 0) {
              Toggle(isOn: $share) {
                Text("参与分摊")
                  .font(Theme.Font.body)
                  .foregroundStyle(Theme.ink)
              }
              .tint(Theme.brand)
              .frame(minHeight: 44)

              hairline

              Toggle(isOn: $retired) {
                Text("已退出")
                  .font(Theme.Font.body)
                  .foregroundStyle(Theme.ink)
              }
              .tint(Theme.brand)
              .frame(minHeight: 44)

              Text("退出后不再承担新账单，但ta历史上垫付的钱照样计入结算。")
                .font(Theme.Font.caption)
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            }
          }

          SurfaceCard {
            VStack(alignment: .leading, spacing: 0) {
              Toggle(isOn: $hasUntil.animation()) {
                Text("设中途退出日期")
                  .font(Theme.Font.body)
                  .foregroundStyle(Theme.ink)
              }
              .tint(Theme.brand)
              .frame(minHeight: 44)

              if hasUntil {
                hairline
                HStack(spacing: 8) {
                  Text("到此为止")
                    .font(Theme.Font.body)
                    .foregroundStyle(Theme.ink2)
                  Spacer(minLength: 8)
                  DatePicker("到此为止", selection: $until, displayedComponents: .date)
                    .labelsHidden()
                    .environment(\.locale, Locale(identifier: "zh_CN"))
                }
                .frame(minHeight: 44)
              }

              Text("这一天之后的新账单不再算 ta。")
                .font(Theme.Font.caption)
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            }
          }

          PrimaryButton(
            title: "完成",
            systemImage: "checkmark",
            isEnabled: !trimmedName.isEmpty
          ) {
            var copy = person
            copy.name = trimmedName
            copy.share = share
            copy.group = group.trimmingCharacters(in: .whitespacesAndNewlines)
            copy.retired = retired
            copy.until = hasUntil ? AppDate.text(until) : ""
            onSave(copy)
            dismiss()
          }
          .padding(.top, 4)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 24)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
      }
      .background(PaperBackdrop())
      .scrollDismissesKeyboard(.interactively)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .principal) {
          Text("同行人")
            .font(Theme.Font.displayS)
            .foregroundStyle(Theme.ink)
        }
        ToolbarItem(placement: .cancellationAction) {
          Button("取消") { dismiss() }
            .foregroundStyle(Theme.ink2)
        }
      }
    }
    .presentationDetents([.medium, .large])
  }

  private func eyebrow(_ text: String) -> some View {
    Text(text)
      .font(Theme.Font.eyebrow)
      .tracking(0.8)
      .foregroundStyle(Theme.muted)
  }

  private func field(_ placeholder: String, text: Binding<String>) -> some View {
    TextField(placeholder, text: text)
      .font(Theme.Font.body)
      .foregroundStyle(Theme.ink)
      .padding(.horizontal, 14)
      .frame(minHeight: 46)
      .background(
        RoundedRectangle(cornerRadius: 14, style: .continuous)
          .fill(Theme.cardAlt)
      )
  }

  private var hairline: some View {
    Divider().overlay(Theme.line)
  }
}
