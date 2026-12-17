import SwiftUI
import TravelKit

/* ============================================================
 * AddBillSheet —— 记一笔
 *
 * 自定义版面（大金额 + 分类网格 + 底部渐变保存），不再用 Form：
 * 金额键盘、DatePicker、菜单 Picker 仍是系统控件。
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
  @ScaledMetric(relativeTo: .largeTitle) private var amountSize: CGFloat = 40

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
      ScrollView {
        VStack(spacing: 14) {
          amountCard
          categoryCard
          detailCard
          if !crew.isEmpty { crewCard }
          noteCard
          if let error {
            HStack(spacing: 6) {
              Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .semibold))
              Text(error)
                .font(Theme.Font.caption)
            }
            .foregroundStyle(Theme.red)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
          }
          PrimaryButton(
            title: "保存",
            systemImage: "checkmark",
            isLoading: saving,
            isEnabled: amountValue > 0
          ) {
            Task { await save() }
          }
          .padding(.top, 4)
        }
        .padding(.horizontal, Theme.Space.page)
        .padding(.top, 8)
        .padding(.bottom, 32)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
      }
      .background(PaperBackdrop())
      .scrollDismissesKeyboard(.interactively)
      .navigationTitle("记一笔")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("取消") { dismiss() }
        }
      }
      .onAppear(perform: prepare)
      .onChange(of: tripId) { _, _ in syncCrew() }
    }
  }

  /* ---------- 金额 ---------- */

  private var amountCard: some View {
    SurfaceCard {
      VStack(spacing: 4) {
        Text("金额")
          .font(Theme.Font.eyebrow)
          .tracking(0.8)
          .foregroundStyle(Theme.muted)
        HStack(alignment: .firstTextBaseline, spacing: 6) {
          Text(Currency.info(currency).symbol)
            .font(Theme.Font.number(size: 24, weight: .semibold))
            .foregroundStyle(Theme.muted)
          TextField("0", text: $amountText)
            .font(Theme.Font.number(size: amountSize, weight: .bold))
            .keyboardType(.decimalPad)
            .multilineTextAlignment(.center)
            .frame(maxWidth: 220)
            .onChange(of: amountText) { _, newValue in
              /* 只留数字和一个小数点，粘贴进来的「1,200 元」也能救回来 */
              let cleaned = newValue.filter { $0.isNumber || $0 == "." || $0 == "," }
              if cleaned != newValue { amountText = cleaned }
            }
            .accessibilityLabel("金额")
        }
        if currency != model.baseCurrency && amountValue > 0 {
          Text("≈ \(Money.yuan(cents: Int((converted * 100).rounded()))) · 1 \(currency) = \(String(format: "%.4g", Currency.rate(currency, model.rates))) 元")
            .font(Theme.Font.tiny)
            .foregroundStyle(Theme.muted)
        }
      }
      .frame(maxWidth: .infinity)
    }
  }

  /* ---------- 分类 ---------- */

  private var categoryCard: some View {
    SurfaceCard {
      VStack(alignment: .leading, spacing: 10) {
        Text("分类")
          .font(Theme.Font.eyebrow)
          .tracking(0.8)
          .foregroundStyle(Theme.muted)
        LazyVGrid(
          columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4),
          spacing: 8
        ) {
          ForEach(categories) { item in
            categoryCell(item)
          }
        }
      }
    }
  }

  private func categoryCell(_ item: BillCategory) -> some View {
    let on = category == item.name
    let color = Color(hexString: item.colorHex)
    return Button {
      category = item.name
    } label: {
      VStack(spacing: 5) {
        CategorySquircle(symbol: BillCategory.symbol(for: item.name), color: color, size: 40)
          .overlay(
            RoundedRectangle(cornerRadius: 40 * 0.32, style: .continuous)
              .strokeBorder(color, lineWidth: on ? 2 : 0)
          )
        Text(item.name)
          .font(Theme.Font.tiny)
          .foregroundStyle(on ? Theme.ink : Theme.muted)
          .lineLimit(1)
          .minimumScaleFactor(0.8)
      }
      .frame(maxWidth: .infinity)
      .padding(.vertical, 8)
      .background(
        on ? color.opacity(0.10) : Color.clear,
        in: RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
      )
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(item.name)
    .accessibilityAddTraits(on ? AccessibilityTraits.isSelected : AccessibilityTraits())
  }

  /* ---------- 日期 / 币种 / 行程 ---------- */

  private var detailCard: some View {
    SurfaceCard {
      VStack(spacing: 0) {
        formRow("日期") {
          DatePicker("日期", selection: $date, displayedComponents: .date)
            .labelsHidden()
            .environment(\.locale, Locale(identifier: "zh_CN"))
        }
        hairline
        formRow("币种") {
          Picker("币种", selection: $currency) {
            ForEach(Currency.all) { info in
              Text("\(info.code) · \(info.name)").tag(info.code)
            }
          }
          .labelsHidden()
          .pickerStyle(.menu)
          .tint(Theme.brand)
        }
        hairline
        formRow("行程") {
          Picker("行程", selection: $tripId) {
            Text("不记入行程").tag("")
            ForEach(model.trips) { trip in
              Text(trip.name).tag(trip.id)
            }
          }
          .labelsHidden()
          .pickerStyle(.menu)
          .tint(Theme.brand)
        }
      }
    }
  }

  /* ---------- 谁花的 ---------- */

  private var crewCard: some View {
    SurfaceCard {
      VStack(alignment: .leading, spacing: 12) {
        HStack(alignment: .firstTextBaseline) {
          Text("谁花的")
            .font(Theme.Font.eyebrow)
            .tracking(0.8)
            .foregroundStyle(Theme.muted)
          Spacer(minLength: 8)
          Text("\(max(1, participantIds.count)) 人平摊")
            .font(Theme.Font.tiny)
            .foregroundStyle(Theme.faint)
        }
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 88), spacing: 8)], spacing: 8) {
          ForEach(crew) { person in
            Chip(title: person.name, selected: selected.contains(person.id)) {
              toggle(person)
            }
          }
        }
        hairline
        formRow("付款人") {
          Picker("付款人", selection: $payer) {
            ForEach(crew.filter { selected.contains($0.id) }) { person in
              Text(person.name).tag(person.id)
            }
          }
          .labelsHidden()
          .pickerStyle(.menu)
          .tint(Theme.brand)
        }
        Text("金额按勾选的 \(max(1, participantIds.count)) 人平摊；只有自己花的就只勾自己。")
          .font(Theme.Font.tiny)
          .foregroundStyle(Theme.faint)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
  }

  /* ---------- 说明 ---------- */

  private var noteCard: some View {
    SurfaceCard {
      VStack(alignment: .leading, spacing: 8) {
        Text("说明")
          .font(Theme.Font.eyebrow)
          .tracking(0.8)
          .foregroundStyle(Theme.muted)
        TextField("说明，例如：晚餐", text: $note)
          .font(Theme.Font.body)
          .submitLabel(.done)
      }
    }
  }

  /* ---------- 小组件 ---------- */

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

  /* ---------- 状态同步 ---------- */

  private func toggle(_ person: Companion) {
    if selected.contains(person.id) {
      selected.remove(person.id)
      if payer == person.id { payer = participantIds.first ?? "" }
    } else {
      selected.insert(person.id)
      if payer.isEmpty { payer = person.id }
    }
  }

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
      ScrollView {
        VStack(spacing: 14) {
          summaryCard
          if result.transfers.isEmpty {
            settledCard
          } else {
            transfersCard
          }
          peopleCard
        }
        .padding(.horizontal, Theme.Space.page)
        .padding(.top, 8)
        .padding(.bottom, 32)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
      }
      .background(PaperBackdrop())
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

  private var summaryCard: some View {
    SurfaceCard {
      VStack(alignment: .leading, spacing: 8) {
        Text("结算方案")
          .font(Theme.Font.eyebrow)
          .tracking(0.8)
          .foregroundStyle(Theme.muted)
        AmountText(
          text: Money.yuan(cents: result.totalCents),
          font: Theme.Font.number(.largeTitle, weight: .bold)
        )
        Text(summaryLine)
          .font(Theme.Font.caption)
          .foregroundStyle(Theme.muted)
      }
    }
  }

  private var summaryLine: String {
    var parts: [String] = ["\(result.billCount) 笔账单"]
    if result.shareCount > 0 {
      parts.append("人均 \(Money.yuan(cents: result.perCapitaCents))")
    }
    if !result.transfers.isEmpty {
      parts.append("\(result.transfers.count) 笔转账")
    }
    return parts.joined(separator: " · ")
  }

  private var settledCard: some View {
    SurfaceCard {
      if result.billCount == 0 {
        HStack(spacing: 10) {
          CategorySquircle(symbol: "yensign", color: Theme.brand, size: 38)
          Text("还没有账单，记几笔就能算出谁该给谁钱")
            .font(Theme.Font.caption)
            .foregroundStyle(Theme.muted)
            .fixedSize(horizontal: false, vertical: true)
          Spacer(minLength: 0)
        }
      } else {
        HStack(spacing: 8) {
          Image(systemName: "checkmark.circle.fill")
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(Theme.green)
          Text("收支正好平衡，不用转账")
            .font(Theme.Font.body.weight(.medium))
            .foregroundStyle(Theme.green)
          Spacer(minLength: 0)
        }
      }
    }
  }

  private var transfersCard: some View {
    SurfaceCard {
      VStack(alignment: .leading, spacing: 12) {
        SectionHeader(title: "转账方案", trailing: "\(result.transfers.count) 笔")
        VStack(spacing: 12) {
          ForEach(Array(result.transfers.enumerated()), id: \.offset) { entry in
            transferRow(entry.element)
          }
        }
        if result.hasGroups {
          Text("同组的人内部不转账，只算组与组之间的账。")
            .font(Theme.Font.tiny)
            .foregroundStyle(Theme.muted)
        }
      }
    }
  }

  private func transferRow(_ transfer: Transfer) -> some View {
    HStack(spacing: 8) {
      AvatarStack(names: [transfer.fromName], size: 26)
      Text(transfer.fromName)
        .font(Theme.Font.body.weight(.medium))
        .foregroundStyle(Theme.ink)
        .lineLimit(1)
      Image(systemName: "arrow.right")
        .font(.system(size: 10, weight: .semibold))
        .foregroundStyle(Theme.faint)
        .accessibilityHidden(true)
      AvatarStack(names: [transfer.toName], size: 26)
      Text(transfer.toName)
        .font(Theme.Font.body.weight(.medium))
        .foregroundStyle(Theme.ink)
        .lineLimit(1)
      Spacer(minLength: 4)
      AmountText(
        text: Money.yuan(cents: transfer.cents),
        font: Theme.Font.number(.subheadline, weight: .bold),
        color: Theme.brand
      )
    }
    .accessibilityElement(children: .combine)
    .accessibilityLabel("\(transfer.fromName) 转给 \(transfer.toName) \(Money.yuan(cents: transfer.cents))")
  }

  private var peopleCard: some View {
    SurfaceCard {
      VStack(alignment: .leading, spacing: 12) {
        SectionHeader(title: "每个人", trailing: "\(result.people.count) 人")
        VStack(spacing: 12) {
          ForEach(result.people) { person in
            personRow(person)
          }
        }
      }
    }
  }

  private func personRow(_ person: PersonBalance) -> some View {
    HStack(spacing: 10) {
      AvatarStack(names: [person.name], size: 30)
      VStack(alignment: .leading, spacing: 2) {
        Text(person.name + (person.retired ? "（已退出）" : ""))
          .font(Theme.Font.body.weight(.medium))
          .foregroundStyle(Theme.ink)
          .lineLimit(1)
        Text("垫 \(Money.yuan(cents: person.paidCents)) · 摊 \(Money.yuan(cents: person.owedCents))")
          .font(Theme.Font.tiny)
          .foregroundStyle(Theme.muted)
          .lineLimit(1)
      }
      Spacer(minLength: 6)
      Text(netText(person.netCents))
        .font(Theme.Font.number(.footnote, weight: .semibold))
        .foregroundStyle(person.netCents > 0 ? Theme.green
                         : person.netCents < 0 ? Theme.red : Theme.muted)
    }
    .accessibilityElement(children: .combine)
  }

  private func netText(_ cents: Int) -> String {
    if cents > 0 { return "收 " + Money.yuan(cents: cents) }
    if cents < 0 { return "付 " + Money.yuan(cents: -cents) }
    return "—"
  }
}
