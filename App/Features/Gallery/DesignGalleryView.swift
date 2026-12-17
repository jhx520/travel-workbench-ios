import SwiftUI
import TravelKit

/* ============================================================
 * 设计画廊 v2 —— 一次构建，检查全部组件状态
 *
 * 没有 Mac 就没有 SwiftUI Preview，云构建一次十几分钟。
 * 所以这个页面把组件在浅色 / 深色 / 大字号下全铺出来，
 * 截图一次就能看完，比「改个间距等十分钟」省太多。
 * ============================================================ */
struct DesignGalleryView: View {
  @State private var scheme: ColorScheme = .light
  @State private var typeSize: DynamicTypeSize = .large
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: Theme.Space.section) {
          colors
          typography
          covers
          cards
          progress
          chips
          controls
          empty
        }
        .padding(.horizontal, Theme.Space.page)
        .padding(.vertical, 16)
      }
      .background(PaperBackdrop())
      .navigationTitle("设计画廊")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .topBarLeading) {
          Button("关闭") { dismiss() }
        }
        ToolbarItem(placement: .topBarTrailing) {
          Picker("外观", selection: $scheme) {
            Text("浅").tag(ColorScheme.light)
            Text("深").tag(ColorScheme.dark)
          }
          .pickerStyle(.segmented)
          .frame(width: 104)
        }
      }
      .safeAreaInset(edge: .bottom) {
        Picker("字号", selection: $typeSize) {
          Text("小").tag(DynamicTypeSize.small)
          Text("默认").tag(DynamicTypeSize.large)
          Text("大").tag(DynamicTypeSize.xxxLarge)
          Text("最大").tag(DynamicTypeSize.accessibility3)
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
      }
      .environment(\.colorScheme, scheme)
      .dynamicTypeSize(typeSize)
    }
    .preferredColorScheme(scheme)
  }

  /* ---------- 色板 ---------- */
  private var colors: some View {
    section("色板") {
      LazyVGrid(
        columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4),
        spacing: 10
      ) {
        swatch("paper", Theme.paper)
        swatch("card", Theme.card)
        swatch("cardAlt", Theme.cardAlt)
        swatch("line", Theme.line)
        swatch("ink", Theme.ink)
        swatch("ink2", Theme.ink2)
        swatch("muted", Theme.muted)
        swatch("faint", Theme.faint)
        swatch("brand", Theme.brand)
        swatch("brandDeep", Theme.brandDeep)
        swatch("brandSoft", Theme.brandSoft)
        swatch("teal", Theme.teal)
        swatch("green", Theme.green)
        swatch("amber", Theme.amber)
        swatch("orange", Theme.orange)
        swatch("red", Theme.red)
        swatch("violet", Theme.violet)
        swatch("rose", Theme.rose)
        swatch("greenSoft", Theme.greenSoft)
        swatch("orangeSoft", Theme.orangeSoft)
      }
      HStack(spacing: 10) {
        gradientChip("gradBrand", AnyShapeStyle(Theme.gradBrand))
        gradientChip("gradWarm", AnyShapeStyle(Theme.gradWarm))
      }
    }
  }

  /* ---------- 字阶 ---------- */
  private var typography: some View {
    section("字阶") {
      VStack(alignment: .leading, spacing: 10) {
        Text("山外山").font(Theme.Font.displayXL).foregroundStyle(Theme.ink)
        Text("我的行程").font(Theme.Font.display).foregroundStyle(Theme.ink)
        Text("日本 · 东京大阪").font(Theme.Font.displayHero).foregroundStyle(Theme.ink)
        Text("第 1 天 · 5.12 周一").font(Theme.Font.displayS).foregroundStyle(Theme.ink)
        Text("分区标题 · title3").font(Theme.Font.title).foregroundStyle(Theme.ink)
        Text("行标题 · headline").font(Theme.Font.headline).foregroundStyle(Theme.ink)
        Text("正文 · subheadline，用来放说明和形如「12.01 – 12.05 · 5 天」的细节")
          .font(Theme.Font.body)
          .foregroundStyle(Theme.ink2)
        Text("注释 · footnote").font(Theme.Font.caption).foregroundStyle(Theme.muted)
        Text("EYEBROW · 下一趟").font(Theme.Font.eyebrow).tracking(0.8).foregroundStyle(Theme.muted)
        AmountText(text: "¥3,240.50", font: Theme.Font.number(.largeTitle, weight: .bold))
        AmountText(text: "¥1,862.02", font: Theme.Font.number(.title3, weight: .bold), color: Theme.brand)
        AmountText(text: "18 / 26", font: Theme.Font.number(.title2, weight: .bold), color: Theme.green)
      }
    }
  }

  /* ---------- 封面 ---------- */
  private var covers: some View {
    section("封面兜底（8 组）") {
      LazyVGrid(
        columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4),
        spacing: 8
      ) {
        ForEach(Array(Theme.Cover.pairs.enumerated()), id: \.offset) { entry in
          LinearGradient(
            colors: [entry.element.0, entry.element.1],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
          )
          .frame(height: 64)
          .overlay(ContourBackdrop(seed: entry.offset * 13 + 5, opacity: 0.22))
          .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous))
        }
      }
      HStack(spacing: 10) {
        CoverView(name: "日本 · 东京大阪", cornerRadius: Theme.Radius.md)
          .frame(width: 76, height: 76)
        CoverView(name: "瑞士 · 湖光山色", cornerRadius: Theme.Radius.md)
          .frame(width: 76, height: 76)
        CoverView(name: "", id: "trip-123", cornerRadius: Theme.Radius.md)
          .frame(width: 76, height: 76)
        CoverView(name: "西安 · 古城四日", cornerRadius: Theme.Radius.md, scrim: true)
          .frame(width: 76, height: 76)
      }
    }
  }

  /* ---------- 卡片 ---------- */
  private var cards: some View {
    section("卡片") {
      VStack(spacing: 12) {
        HeroTripCard(
          title: "日本 · 东京大阪",
          cover: nil,
          subtitle: "5.12 – 5.18 · 7 天",
          status: .planned,
          badge: "还有 12 天",
          progress: 0.42,
          progressText: "42%",
          moneyText: "已花 ¥3,240 / ¥8,000",
          companions: ["林深", "苏晚", "陈屿", "周野"],
          action: {}
        )
        TripRowCard(
          title: "瑞士 · 湖光山色",
          city: "苏黎世 / 因特拉肯",
          dateLine: "9.28 – 10.6 · 9 天",
          status: .planned,
          progress: 0.36,
          progressText: "36%",
          meta: "6/12 地点 · ¥1,280"
        )
        TripRowCard(
          title: "西安 · 古城四日",
          city: "西安",
          dateLine: "4.03 – 4.06 · 4 天",
          status: .ongoing,
          progress: 1,
          progressText: "超支",
          meta: "8/8 地点 · ¥2,180",
          selected: true
        )
        SurfaceCard {
          VStack(alignment: .leading, spacing: 6) {
            Text("内容卡片")
              .font(Theme.Font.headline)
              .foregroundStyle(Theme.ink)
            Text("纯色 + 双层阴影 + 发丝边，不用玻璃：玻璃只服务浮层，铺在内容上会拉低对比度。")
              .font(Theme.Font.caption)
              .foregroundStyle(Theme.muted)
          }
        }
        SectionHeader(
          title: "同行人",
          eyebrow: "谁在一起",
          trailing: "5 人",
          actionTitle: "管理",
          action: {}
        )
      }
    }
  }

  /* ---------- 进度 ---------- */
  private var progress: some View {
    section("进度与统计") {
      VStack(spacing: 14) {
        HStack(spacing: 18) {
          ProgressRing(value: 0.41, size: 72, lineWidth: 7)
          ProgressRing(value: 0.82, size: 44, lineWidth: 5)
          ProgressRing(
            value: 1,
            size: 44,
            lineWidth: 5,
            colors: [Color(hex: 0xF2994A), Color(hex: 0xE8608F)]
          )
          ProgressRing(value: 0, size: 44, lineWidth: 5)
        }
        ProgressBar(value: 0.42)
        ProgressBar(value: 1, colors: [Color(hex: 0xF2994A), Color(hex: 0xE8608F)])
        HStack(spacing: 10) {
          StatTile(value: "4/9", label: "已排地点")
          StatTile(value: "¥3,240", label: "已花")
          StatTile(value: "12", label: "账单")
        }
      }
    }
  }

  /* ---------- 胶囊与轨道 ---------- */
  private var chips: some View {
    section("筛选与天切换") {
      VStack(alignment: .leading, spacing: 12) {
        ChipRail {
          Chip(title: "全部", count: 5, selected: true, action: {})
          Chip(title: "进行中", count: 1, selected: false, action: {})
          Chip(title: "计划中", count: 2, selected: false, action: {})
          Chip(title: "已结束", count: 2, selected: false, action: {})
        }
        DayRail(
          items: [
            DayRailItem(id: 1, title: "D1", subtitle: "5.12", count: 3),
            DayRailItem(id: 2, title: "D2", subtitle: "5.13", count: 4),
            DayRailItem(id: 3, title: "D3", subtitle: "5.14", count: 2),
            DayRailItem(id: 0, title: "待规划", subtitle: "2 个", count: 2)
          ],
          selection: .constant(1)
        )
      }
    }
  }

  /* ---------- 控件 ---------- */
  private var controls: some View {
    section("控件") {
      VStack(alignment: .leading, spacing: 12) {
        HStack(spacing: 10) {
          StatusPill(status: .ongoing)
          StatusPill(status: .planned)
          StatusPill(status: .completed)
        }
        HStack(spacing: 10) {
          GlassIconButton(systemImage: "plus", label: "新建") {}
          GlassIconButton(systemImage: "arrow.left", label: "返回") {}
          GlassIconButton(systemImage: "ellipsis", label: "更多") {}
          GlassPill(title: "行程单", systemImage: "doc.text", action: {})
        }
        HStack(spacing: 10) {
          CategorySquircle(symbol: "airplane", color: Theme.brand)
          CategorySquircle(symbol: "bed.double.fill", color: Theme.violet)
          CategorySquircle(symbol: "fork.knife", color: Theme.orange)
          CategorySquircle(symbol: "ticket.fill", color: Theme.teal)
          CategorySquircle(symbol: "bag.fill", color: Theme.rose)
        }
        HStack(spacing: 10) {
          AvatarStack(names: ["林深", "苏晚", "陈屿", "周野", "许一"], size: 30)
          Spacer()
          AvatarStack(names: ["林深"], size: 26)
        }
        PrimaryButton(title: "进入山外山", systemImage: "arrow.right", action: {})
        PrimaryButton(title: "保存中", isLoading: true, action: {})
        PrimaryButton(title: "不可用", isEnabled: false, action: {})
        GlassBar {
          HStack(spacing: 8) {
            Image(systemName: "plus")
              .foregroundStyle(Theme.brand)
            Text("添加物品…")
              .font(Theme.Font.body)
              .foregroundStyle(Theme.faint)
            Spacer()
            Image(systemName: "arrow.up")
              .foregroundStyle(.white)
              .frame(width: 36, height: 36)
              .background(Theme.gradBrand, in: Circle())
          }
        }
        .padding(.horizontal, -16)
      }
    }
  }

  /* ---------- 空态 ---------- */
  private var empty: some View {
    section("空态") {
      SurfaceCard {
        EmptyState(
          title: "第一趟，从哪儿开始？",
          message: "建一趟行程，把地点、账单和行李都收进来。",
          actionTitle: "新建行程",
          action: {}
        )
      }
    }
  }

  /* ---------- 工具 ---------- */
  private func section<Content: View>(
    _ title: String,
    @ViewBuilder content: () -> Content
  ) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(title)
        .font(Theme.Font.eyebrow)
        .tracking(0.8)
        .foregroundStyle(Theme.faint)
      content()
    }
  }

  private func swatch(_ label: String, _ color: Color) -> some View {
    VStack(spacing: 5) {
      RoundedRectangle(cornerRadius: 10, style: .continuous)
        .fill(color)
        .frame(height: 44)
        .overlay(
          RoundedRectangle(cornerRadius: 10, style: .continuous)
            .strokeBorder(Theme.ink.opacity(0.08), lineWidth: 0.5)
        )
      Text(label)
        .font(.system(size: 10))
        .foregroundStyle(Theme.faint)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
  }

  private func gradientChip(_ label: String, _ style: AnyShapeStyle) -> some View {
    VStack(spacing: 5) {
      Capsule()
        .fill(style)
        .frame(height: 40)
      Text(label)
        .font(.system(size: 10))
        .foregroundStyle(Theme.faint)
    }
  }
}
