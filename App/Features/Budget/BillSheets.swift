import SwiftUI
import TravelKit

/* ============================================================
 * AddBillSheet —— 记一笔
 *
 * 用系统 Form，不自己搭表单：金额键盘、日期滚轮、Picker 这些
 * 原生控件的肌肉记忆是自绘不出来的。
 *
 * 一个容易被忽略的正确性问题：参与人的**顺序**。
 * 结算把余数分给名单前面的人（¥100 三人 → 34/33/33），
 * 所以这里必须按同行人名单的顺序输出 id，不能用 Set 的遍历顺序，
 * 否则同一笔账在手机和网页上会差一分钱。
 * ============================================================ */

struct AddBillSheet: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss

  @State private var date = AppDate.today
  @State private var category: String
  @State private var amountText = ""
  @State private var currency: String
  @State private var note = ""
  @State private var tripId: String
  @State private var selected: Set<String> = []
  @State private var payer = ""
  @State private var error: String? = nil
  @State private var saving = false

  init(presetTripId: String) {
    _tripId = State(initialValue: presetTripId)
    _category = State(initialValue: "餐饮")
    _currency = State(initialValue: "CNY")
  }

  private var categories: [BillCategory] { model.billCategories }

  private var crew: [Companion] {
    (model.trip(withId: tripId)?.companions ?? [])
      .filter { $0.share && !$0.retired }
  }

  /// 参与人按名单顺序输出，保证余数分配跟网页版一致
  private var participantIds: [String] {
    crew.filter { selected.contains($0.id) }.map(\.id)
  }

  private var amountValue: Double {
    Double(amountText.replacingOccurrences(of: ",", with: ".")) ?? 0
  }

  private var converted: Double {
    Currency.round2(Currency.cny(amountValue, code: currency, model.rates, base: model.baseCurrency))
  }

  var body: some View {
    NavigationStack {
      Form {
        Section {
          HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(Currency.info(currency).symbol)
              .font(Theme.Font.title)
              .foregroundStyle(Theme.muted)
            TextField("0", text: $amountText)
              .font(.system(size: 32, weight: .semibold, design: .rounded))
              .keyboardType(.decimalPad)
              .onChange(of: amountText) { _, newValue in
                /* 只留数字和一个小数点，粘贴进来的「1,200 元」也能救回来 */
                let cleaned = newValue.filter { $0.isNumber || $0 == "." || $0 == "," }
                if cleaned != newValue { amountText = cleaned }
              }
          }
          .padding(.vertical, 4)

          if currency != model.baseCurrency && amountValue > 0 {
            Text("≈ \(Money.yuan(cents: Int((converted * 100).rounded()))) · 1 \(currency) = \(String(format: "%.4g", Currency.rate(currency, model.rates))) 元")
              .font(Theme.Font.tiny)
              .foregroundStyle(Theme.muted)
          }
        } header: {
          Text("金额")
        }

        Section("分类") {
          LazyVGrid(columns: [GridItem(.adaptive(minimum: 88), spacing: 8)], spacing: 8) {
            ForEach(categories) { item in
              categoryChip(item)
            }
          }
          .padding(.vertical, 4)
        }

        Section {
          DatePicker("日期", selection: $date, displayedComponents: .date)
            .environment(\.locale, Locale(identifier: "zh_CN"))

          Picker("币种", selection: $currency) {
            ForEach(Currency.all) { info in
              Text("\(info.code) · \(info.name)").tag(info.code)
            }
          }

          Picker("行程", selection: $tripId) {
            Text("不记入行程").tag("")
            ForEach(model.trips) { trip in
              Text(trip.name).tag(trip.id)
            }
          }
        }

        if !crew.isEmpty {
          Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 8)], spacing: 8) {
              ForEach(crew) { person in
                crewChip(person)
              }
            }
            .padding(.vertical, 4)

            Picker("付款人", selection: $payer) {
              ForEach(crew.filter { selected.contains($0.id) }) { person in
                Text(person.name).tag(person.id)
              }
            }
          } header: {
            Text("谁花的")
          } footer: {
            Text("金额按勾选的 \(max(1, participantIds.count)) 人平摊；只有自己花的就只勾自己。")
          }
        }

        Section {
          TextField("说明，例如：晚餐", text: $note)
            .submitLabel(.done)
        }

        if let error {
          Section {
            Text(error)
              .font(Theme.Font.caption)
              .foregroundStyle(Theme.red)
          }
        }
      }
      .navigationTitle("记一笔")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("取消") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("保存") { Task { await save() } }
            .disabled(amountValue <= 0 || saving)
        }
      }
      .onAppear(perform: prepare)
      .onChange(of: tripId) { _, _ in syncCrew() }
    }
  }

  /* ---------- 组件 ---------- */

  private func categoryChip(_ item: BillCategory) -> some View {
    let on = category == item.name
    let color = Color(hexString: item.colorHex)
    return Button {
      category = item.name
    } label: {
      HStack(spacing: 5) {
        Circle().fill(color).frame(width: 7, height: 7)
        Text(item.name)
          .font(Theme.Font.caption.weight(on ? .semibold : .regular))
          .lineLimit(1)
      }
      .foregroundStyle(on ? Color.white : Theme.ink)
      .frame(maxWidth: .infinity)
      .padding(.vertical, 8)
      .background(on ? color : Theme.hover, in: RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous))
    }
    .buttonStyle(.plain)
  }

  private func crewChip(_ person: Companion) -> some View {
    let on = selected.contains(person.id)
    return Button {
      if on {
        selected.remove(person.id)
        if payer == person.id { payer = participantIds.first ?? "" }
      } else {
        selected.insert(person.id)
        if payer.isEmpty { payer = person.id }
      }
    } label: {
      Text(person.name)
        .font(Theme.Font.caption.weight(on ? .semibold : .regular))
        .lineLimit(1)
        .foregroundStyle(on ? Color.white : Theme.ink)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(on ? Theme.accentFill : Theme.hover,
                    in: RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous))
    }
    .buttonStyle(.plain)
  }

  /* ---------- 状态同步 ---------- */

  private func prepare() {
    currency = model.baseCurrency
    if category.isEmpty || !categories.contains(where: { $0.name == category }) {
      category = categories.first?.name ?? "餐饮"
    }
    if tripId.isEmpty && !model.trips.isEmpty {
      tripId = model.trips[0].id
    }
    syncCrew()
  }

  /// 换行程时，参与人默认全选、付款人默认第一个人
  private func syncCrew() {
    let ids = crew.map(\.id)
    selected = Set(ids)
    payer = ids.first ?? ""
  }

  private func save() async {
    guard amountValue > 0 else {
      error = "请输入有效金额"
      return
    }
    if !crew.isEmpty && participantIds.isEmpty {
      error = "请至少选一位参与人"
      return
    }
    saving = true
    error = nil
    let draft = BillDraft(
      date: AppDate.text(date),
      category: category,
      amount: amountValue,
      currency: currency,
      note: note,
      settings: model.doc.settings,
      tripId: tripId,
      participants: participantIds,
      payer: payer
    )
    await model.saveBill(draft)
    saving = false
    dismiss()
  }
}

/* ============================================================
 * SettlementSheet —— 结算方案
 *
 * 纯展示，算法全在 TravelKit.Settlement（有单测盯着）。
 * 界面只负责把「谁给谁多少」说清楚，不做二次计算。
 * ============================================================ */

struct SettlementSheet: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss

  let trip: TripView

  init(trip: TripView) {
    self.trip = trip
  }

  private var result: SettlementResult { model.settlement(for: trip) }

  var body: some View {
    NavigationStack {
      List {
        Section {
          HStack(alignment: .firstTextBaseline) {
            Text(Money.yuan(cents: result.totalCents))
              .font(.system(size: 26, weight: .bold, design: .rounded))
              .foregroundStyle(Theme.ink)
            Text("\(result.billCount) 笔")
              .font(Theme.Font.caption)
              .foregroundStyle(Theme.muted)
            Spacer()
            if result.shareCount > 0 {
              Text("人均 \(Money.yuan(cents: result.perCapitaCents))")
                .font(Theme.Font.caption)
                .foregroundStyle(Theme.muted)
            }
          }
          .padding(.vertical, 2)
        }

        if result.transfers.isEmpty {
          Section {
            if result.billCount == 0 {
              Text("还没有账单，记几笔就能算出谁该给谁钱")
                .font(Theme.Font.caption)
                .foregroundStyle(Theme.muted)
            } else {
              Label("收支正好平衡，不用转账", systemImage: "checkmark.circle")
                .font(Theme.Font.body)
                .foregroundStyle(Theme.green)
            }
          }
        } else {
          Section("转账方案") {
            ForEach(Array(result.transfers.enumerated()), id: \.offset) { _, t in
              HStack(spacing: 10) {
                Text(t.fromName)
                  .font(Theme.Font.body)
                  .foregroundStyle(Theme.ink)
                Image(systemName: "arrow.right")
                  .font(.system(size: 11, weight: .semibold))
                  .foregroundStyle(Theme.faint)
                  .accessibilityHidden(true)
                Text(t.toName)
                  .font(Theme.Font.body)
                  .foregroundStyle(Theme.ink)
                Spacer()
                Text(Money.yuan(cents: t.cents))
                  .font(Theme.Font.mono)
                  .foregroundStyle(Theme.accentFill)
              }
            }
          }
          if result.hasGroups {
            Section {
              Text("同组的人内部不转账，只算组与组之间的账。")
                .font(Theme.Font.tiny)
                .foregroundStyle(Theme.muted)
            }
          }
        }

        Section("每个人") {
          ForEach(result.people) { person in
            HStack(spacing: 8) {
              VStack(alignment: .leading, spacing: 2) {
                Text(person.name + (person.retired ? "（已退出）" : ""))
                  .font(Theme.Font.body)
                  .foregroundStyle(Theme.ink)
                Text("垫 \(Money.yuan(cents: person.paidCents)) · 摊 \(Money.yuan(cents: person.owedCents))")
                  .font(Theme.Font.tiny)
                  .foregroundStyle(Theme.muted)
              }
              Spacer()
              Text(netText(person.netCents))
                .font(Theme.Font.mono)
                .foregroundStyle(person.netCents > 0 ? Theme.green
                                 : person.netCents < 0 ? Theme.red : Theme.muted)
            }
          }
        }
      }
      .scrollContentBackground(.hidden)
      .background(Theme.canvas)
      .navigationTitle("结算 · \(trip.name)")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("完成") { dismiss() }
        }
      }
    }
    .presentationDetents([.medium, .large])
  }

  private func netText(_ cents: Int) -> String {
    if cents > 0 { return "收 " + Money.yuan(cents: cents) }
    if cents < 0 { return "付 " + Money.yuan(cents: -cents) }
    return "—"
  }
}
