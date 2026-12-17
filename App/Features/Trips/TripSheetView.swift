import SwiftUI
import TravelKit
import UIKit

/* ============================================================
 * 行程单导出（ImageRenderer → PNG → 分享）
 *
 * 网页版是一张 794px 宽的长图/PDF（`site/js/trip-sheet.js`），
 * 这里做同一件事的 iOS 版：SwiftUI 排好一页，ImageRenderer 离屏画成图，
 * 交给系统分享面板（存相册 / 发微信 / 存文件都走它，不自己实现）。
 *
 * 两个刻意的取舍：
 *   1. 份额分「对外版 / 内部版」。对外版没有预算、已花、超支 ——
 *      这张单子经常直接发给同行者，自家账目不该跟着出去。
 *   2. 排版**不用 Theme 的颜色和字体**：导出图不该因为手机开着深色模式
 *      就变成一张黑底长图。这里全部写死浅色，跟网页版的米色纸面一致。
 * ============================================================ */

/* ---------- 导出内容 ---------- */

struct TripSheetPayload {
  var title: String
  var meta: String
  var status: String
  var note: String
  var companions: String
  var gaps: [String]
  var days: [SheetDay]
  var packed: String
  var money: [SheetMoneyLine]
  var generatedAt: String
}

struct SheetDay: Identifiable {
  var day: Int
  var title: String
  var spots: [String]
  var id: Int { day }
}

struct SheetMoneyLine: Identifiable {
  var label: String
  var value: String
  var id: String { label }
}

/* ---------- 入口 sheet ---------- */

struct TripSheetExportSheet: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss

  let tripId: String

  @State private var includeMoney = false
  @State private var image: UIImage?
  @State private var fileURL: URL?
  @State private var failed = false

  private var trip: TripView? { model.trip(withId: tripId) }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(spacing: 14) {
          SurfaceCard {
            Toggle(isOn: $includeMoney) {
              VStack(alignment: .leading, spacing: 3) {
                Text("包含金额与费用")
                  .font(Theme.Font.body.weight(.medium))
                  .foregroundStyle(Theme.ink)
                Text("关掉就是对外版：只有行程和提醒，可以直接发给同行者")
                  .font(Theme.Font.tiny)
                  .foregroundStyle(Theme.muted)
                  .fixedSize(horizontal: false, vertical: true)
              }
            }
            .tint(Theme.brand)
          }

          preview
        }
        .padding(.horizontal, Theme.Space.page)
        .padding(.top, 12)
        .padding(.bottom, 24)
        /* iPad 上 Sheet 有一千多点宽，预览图撑满会大到看不到整页 */
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
      }
      .scrollContentBackground(.hidden)
      .background(PaperBackdrop())
      .navigationTitle("行程单")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("关闭") { dismiss() }
        }
      }
      .safeAreaInset(edge: .bottom) { shareBar }
      /* includeMoney 变了就重画：对外版/内部版是两张不同的图 */
      .task(id: includeMoney) { await render() }
    }
  }

  /// 预览区：720pt 纸面等比缩到容器宽，外圈 hero 阴影，像一张真的纸
  @ViewBuilder
  private var preview: some View {
    if let image {
      Image(uiImage: image)
        .resizable()
        .scaledToFit()
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
          RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(Theme.ink.opacity(0.06), lineWidth: 0.5)
        )
        .elevation(.hero)
        .accessibilityLabel("行程单预览")
    } else if failed {
      SurfaceCard {
        HStack(spacing: 10) {
          CategorySquircle(symbol: "exclamationmark.triangle.fill", color: Theme.orange, size: 36)
          Text("这张单子没画出来 —— 联系信息太少或数据异常，试试先补全行程")
            .font(Theme.Font.caption)
            .foregroundStyle(Theme.orange)
            .fixedSize(horizontal: false, vertical: true)
          Spacer(minLength: 0)
        }
      }
    } else {
      ProgressView()
        .padding(.vertical, 60)
    }
  }

  private var shareBar: some View {
    VStack(spacing: 0) {
      if let fileURL {
        ShareLink(item: fileURL) {
          Label("分享 / 存到相册", systemImage: "square.and.arrow.up")
            .font(Theme.Font.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(Theme.gradBrand, in: Capsule())
            .shadow(color: Theme.brandFill.opacity(0.26), radius: 14, x: 0, y: 8)
        }
        .padding(.horizontal, Theme.Space.page)
        .padding(.vertical, 10)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
      }
    }
    .background(.ultraThinMaterial)
    .overlay(alignment: .top) {
      Rectangle().fill(Theme.line).frame(height: 0.6)
    }
  }

  /* ---------- 画图 ---------- */

  @MainActor
  private func render() {
    guard let trip else { failed = true; return }
    let payload = makePayload(trip)
    let page = TripSheetPage(payload: payload)
      .frame(width: TripSheetPage.width)

    let renderer = ImageRenderer(content: page)
    /* 2.5 倍：720pt 宽出 1800px，发微信 / 打印都够，又不至于几十兆 */
    renderer.scale = 2.5
    renderer.isOpaque = true
    renderer.proposedSize = ProposedViewSize(width: TripSheetPage.width, height: nil)

    guard let ui = renderer.uiImage else {
      failed = true
      return
    }
    image = ui
    fileURL = Self.write(ui, title: payload.title)
    failed = false
  }

  private static func write(_ image: UIImage, title: String) -> URL? {
    guard let data = image.pngData() else { return nil }
    let safe = title.isEmpty ? "行程" : title.replacingOccurrences(of: "/", with: "-")
    let url = FileManager.default.temporaryDirectory
      .appendingPathComponent("山外山-\(safe)-行程单.png")
    do {
      try data.write(to: url, options: .atomic)
      return url
    } catch {
      return nil
    }
  }

  /* ---------- 组装 ---------- */

  private func makePayload(_ trip: TripView) -> TripSheetPayload {
    let spots = model.spots(in: tripId)
    let groups = SpotPlan.groups(spots)
    let bills = model.doc.bills(forTrip: tripId)
    let packing = model.doc.packing(forTrip: tripId)
    let bookings = model.doc.items(PayloadDocument.Collections.bookings)
      .filter { ($0["tripId"]?.textValue ?? "") == tripId }

    let spent = Currency.round2(bills.reduce(0.0) { $0 + model.amountInBase($1) })
    let stats = TripChecks.Stats.make(
      trip: trip, bookings: bookings, bills: bills,
      packing: packing, spentInBase: spent
    )

    let days = groups.map { group in
      SheetDay(
        day: group.day,
        title: dayTitle(group.day, trip: trip),
        spots: group.spots.enumerated().map { entry in
          let spot = entry.element
          let city = spot.city.isEmpty ? "" : "  ·  " + spot.city
          return "\(entry.offset + 1). \(spot.name)\(city)"
        }
      )
    }

    let people = max(1, trip.raw["people"]?.intValue ?? (trip.companions.count + 1))
    let names = trip.companions.map(\.name)

    var money: [SheetMoneyLine] = []
    if includeMoney {
      money = [
        SheetMoneyLine(label: "预算",
                       value: trip.budget > 0 ? TripChecks.money(trip.budget) : "未设"),
        SheetMoneyLine(label: "已花",
                       value: "\(TripChecks.money(spent))（\(bills.count) 笔）"),
        SheetMoneyLine(label: trip.budget > 0 && spent > trip.budget ? "超支" : "剩余",
                       value: TripChecks.money(abs(trip.budget - spent))),
        SheetMoneyLine(label: "人均",
                       value: TripChecks.money(spent / Double(people)))
      ]
    }

    return TripSheetPayload(
      title: trip.name.isEmpty ? "行程" : trip.name,
      meta: [rangeText(trip.start, trip.end),
             "\(trip.totalDays) 天 \(max(0, trip.totalDays - 1)) 晚",
             "\(people) 人"].filter { !$0.isEmpty }.joined(separator: "  ·  "),
      status: trip.status.label,
      note: trip.raw["note"]?.textValue ?? "",
      companions: names.isEmpty ? "" : names.joined(separator: "、"),
      gaps: TripChecks.gaps(stats, includeMoney: includeMoney, spots: spots),
      days: days,
      packed: "\(stats.packed)/\(stats.packTotal) 件已打包",
      money: money,
      generatedAt: TripClock.todayString()
    )
  }

  private func dayTitle(_ day: Int, trip: TripView) -> String {
    guard day != SpotPlan.unplanned else { return "待规划" }
    if !trip.start.isEmpty,
       let text = TripClock.addingDays(day - 1, to: trip.start),
       let date = TripClock.parse(text) {
      return "第 \(day) 天  ·  " + date.formatted(.dateTime.month().day())
    }
    return "第 \(day) 天"
  }

  private func rangeText(_ start: String, _ end: String) -> String {
    let a = TripClock.parse(start), b = TripClock.parse(end)
    switch (a, b) {
    case let (a?, b?):
      return a.formatted(.dateTime.month().day())
        + " – " + b.formatted(.dateTime.month().day())
    case let (a?, nil):
      return a.formatted(.dateTime.month().day())
    default:
      return ""
    }
  }
}

/* ============================================================
 * 导出的那一页（离屏渲染用）
 *
 * 尺寸写死 720pt：长图不跟屏幕宽度走，否则同一份行程在两台手机上
 * 字体换行位置都不一样。颜色也写死浅色 —— 见文件头。
 * ============================================================ */

struct TripSheetPage: View {
  static let width: CGFloat = 720

  let payload: TripSheetPayload

  private enum Ink {
    static let bg = Color(hex: 0xFAF6EE)
    static let card = Color(hex: 0xFFFDF8)
    static let ink = Color(hex: 0x2F3648)
    static let ink2 = Color(hex: 0x5A6577)
    static let sub = Color(hex: 0x968C7C)
    static let accent = Color(hex: 0x6F96C8)
    static let gold = Color(hex: 0xC3A06A)
    static let line = Color(hex: 0xE9E0CE)
    static let soft = Color(hex: 0xF4EFE3)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      cover

      if !payload.gaps.isEmpty { checks }

      if !payload.days.isEmpty { itinerary }

      HStack(alignment: .top, spacing: 16) {
        if !payload.money.isEmpty {
          panel("费用") {
            VStack(alignment: .leading, spacing: 10) {
              ForEach(payload.money) { line in
                HStack {
                  Text(line.label)
                    .font(.system(size: 13))
                    .foregroundStyle(Ink.sub)
                  Spacer(minLength: 12)
                  Text(line.value)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(Ink.ink)
                }
              }
            }
          }
        }
        panel("准备") {
          VStack(alignment: .leading, spacing: 10) {
            Text(payload.packed)
              .font(.system(size: 15, weight: .semibold, design: .rounded))
              .foregroundStyle(Ink.ink)
            if !payload.companions.isEmpty {
              Text("同行  " + payload.companions)
                .font(.system(size: 13))
                .foregroundStyle(Ink.ink2)
            }
          }
        }
      }

      footer
    }
    .padding(28)
    .frame(width: Self.width, alignment: .leading)
    .background(Ink.bg)
  }

  /* ---------- 封面 ---------- */

  private var cover: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 8) {
        Text("山外山")
          .font(.system(size: 12, weight: .semibold))
          .tracking(4)
          .foregroundStyle(Ink.accent)
        Rectangle()
          .fill(Ink.line)
          .frame(width: 28, height: 1)
        Text(payload.status)
          .font(.system(size: 12))
          .foregroundStyle(Ink.gold)
      }

      Text(payload.title)
        .font(.system(size: 36, weight: .bold, design: .serif))
        .foregroundStyle(Ink.ink)
        .fixedSize(horizontal: false, vertical: true)

      Text(payload.meta)
        .font(.system(size: 14))
        .foregroundStyle(Ink.ink2)

      if !payload.note.isEmpty {
        Text(payload.note)
          .font(.system(size: 13))
          .foregroundStyle(Ink.sub)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(24)
    .background(Ink.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 18, style: .continuous)
        .strokeBorder(Ink.line, lineWidth: 1)
    )
  }

  /* ---------- 出行核验 ---------- */

  private var checks: some View {
    VStack(alignment: .leading, spacing: 10) {
      sectionTitle("出发前")

      VStack(alignment: .leading, spacing: 8) {
        ForEach(Array(payload.gaps.enumerated()), id: \.offset) { entry in
          HStack(alignment: .top, spacing: 8) {
            Circle()
              .fill(Ink.gold)
              .frame(width: 5, height: 5)
              .padding(.top, 6)
            Text(entry.element)
              .font(.system(size: 13))
              .foregroundStyle(Ink.ink2)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
      }
      .padding(16)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Ink.soft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
  }

  /* ---------- 每日行程 ---------- */

  private var itinerary: some View {
    VStack(alignment: .leading, spacing: 14) {
      sectionTitle("行程")

      ForEach(payload.days) { day in
        VStack(alignment: .leading, spacing: 8) {
          HStack(spacing: 8) {
            Text(day.title)
              .font(.system(size: 15, weight: .semibold))
              .foregroundStyle(Ink.ink)
            Rectangle()
              .fill(Ink.line)
              .frame(height: 1)
          }

          if day.spots.isEmpty {
            Text("这天还没排地点")
              .font(.system(size: 13))
              .foregroundStyle(Ink.sub)
          } else {
            ForEach(Array(day.spots.enumerated()), id: \.offset) { entry in
              Text(entry.element)
                .font(.system(size: 13))
                .foregroundStyle(Ink.ink2)
            }
          }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Ink.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
          RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(Ink.line, lineWidth: 1)
        )
      }
    }
  }

  /* ---------- 小块 ---------- */

  private func panel<Content: View>(_ title: String,
                                    @ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      sectionTitle(title)
      content()
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Ink.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 14, style: .continuous)
        .strokeBorder(Ink.line, lineWidth: 1)
    )
  }

  private func sectionTitle(_ text: String) -> some View {
    Text(text)
      .font(.system(size: 11, weight: .semibold))
      .tracking(2)
      .foregroundStyle(Ink.sub)
  }

  private var footer: some View {
    HStack(spacing: 6) {
      Text("山外山")
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(Ink.accent)
      Text("· " + payload.generatedAt + " 生成")
        .font(.system(size: 11))
        .foregroundStyle(Ink.sub)
      Spacer()
      Text("行程单")
        .font(.system(size: 11))
        .foregroundStyle(Ink.sub)
    }
  }
}
