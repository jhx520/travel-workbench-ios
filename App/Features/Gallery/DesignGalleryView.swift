import SwiftUI
import TravelKit

/* ============================================================
 * 设计画廊 —— 一次构建，检查全部组件状态
 *
 * 没有 Mac 就没有 SwiftUI Preview，云构建一次十几分钟。
 * 所以这个页面把组件在浅色 / 深色 / 大字号下全铺出来，
 * 截图一次就能看完，比「改个间距等十分钟」省太多。
 * ============================================================ */
struct DesignGalleryView: View {
  @State private var scheme: ColorScheme = .light
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 22) {
          colors
          glass
          controls
          typography
          cards
        }
        .padding(Theme.Space.page)
      }
      .background(Theme.canvas)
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
          .frame(width: 120)
        }
      }
      .environment(\.colorScheme, scheme)
    }
    .preferredColorScheme(scheme)
  }

  private var colors: some View {
    section("色板") {
      LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
        swatch("主色", Theme.accentFill)
        swatch("深主色", Theme.accent)
        swatch("底色", Theme.canvas)
        swatch("卡片", Theme.card)
        swatch("绿 · 成功", Theme.green)
        swatch("橙 · 超支", Theme.orange)
        swatch("红 · 危险", Theme.red)
        swatch("紫 · 分组", Theme.purple)
      }
    }
  }

  private var glass: some View {
    section("玻璃层") {
      VStack(spacing: 12) {
        HStack(spacing: 10) {
          Text("玻璃胶囊")
            .font(Theme.Font.caption)
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .glassSurface(in: Capsule())
          Text("带动效")
            .font(Theme.Font.caption)
            .foregroundStyle(Theme.accentFill)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .glassSurface(in: Capsule(), tint: Theme.accentFill, interactive: true)
        }
        RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
          .fill(.clear)
          .frame(height: 64)
          .overlay(
            Text("玻璃卡片底")
              .font(Theme.Font.caption)
              .foregroundStyle(Theme.muted)
          )
          .glassSurface(in: RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous))
      }
    }
  }

  private var controls: some View {
    section("控件") {
      VStack(spacing: 10) {
        HStack(spacing: 10) {
          StatusPill(status: .ongoing)
          StatusPill(status: .planned)
          StatusPill(status: .completed)
        }
        GlassPill(title: "记一笔", systemImage: "plus", action: {})
      }
    }
  }

  private var typography: some View {
    section("字阶") {
      VStack(alignment: .leading, spacing: 8) {
        Text("大标题 · 30").font(Theme.Font.bigTitle).foregroundStyle(Theme.ink)
        Text("标题 · 22").font(Theme.Font.title).foregroundStyle(Theme.ink)
        Text("小标题 · 17").font(Theme.Font.headline).foregroundStyle(Theme.ink)
        Text("正文 · 15 用来放说明和形如「12.01 – 12.05 · 5 天」这种细节")
          .font(Theme.Font.body).foregroundStyle(Theme.ink)
        Text("注释 · 13").font(Theme.Font.caption).foregroundStyle(Theme.muted)
        Text("极小 · 11").font(Theme.Font.tiny).foregroundStyle(Theme.faint)
        Text("¥1,862.02").font(Theme.Font.mono).foregroundStyle(Theme.ink)
      }
    }
  }

  private var cards: some View {
    section("卡片") {
      VStack(alignment: .leading, spacing: 6) {
        Text("内容卡片")
          .font(Theme.Font.headline)
          .foregroundStyle(Theme.ink)
        Text("纯色 + 0.8pt 描边，不用玻璃：玻璃只服务浮层，铺在内容上会拉低对比度。")
          .font(Theme.Font.caption)
          .foregroundStyle(Theme.muted)
      }
      .padding(Theme.Space.card)
      .cardSurface()
    }
  }

  private func section<Content: View>(
    _ title: String,
    @ViewBuilder content: () -> Content
  ) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(title)
        .font(Theme.Font.tiny)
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
            .strokeBorder(Theme.line, lineWidth: 0.5)
        )
      Text(label)
        .font(.system(size: 10))
        .foregroundStyle(Theme.faint)
    }
  }
}
