import SwiftUI
import TravelKit

struct RootView: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    Group {
      switch model.phase {
      case .launching:
        SplashView()
      case .login:
        LoginView()
      case .ready:
        MainTabs()
      }
    }
    .animation(.easeInOut(duration: 0.22), value: model.phase)
  }
}

/* ---------- 启动页 ---------- */
struct SplashView: View {
  var body: some View {
    ZStack {
      PaperBackdrop()
      ContourBackdrop(seed: 5, color: Theme.brand, opacity: 0.10, rings: 7)
        .ignoresSafeArea()
      VStack(spacing: 12) {
        Image("AppMark")
          .resizable()
          .interpolation(.high)
          .frame(width: 64, height: 64)
          .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
          .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
              .strokeBorder(.white.opacity(0.5), lineWidth: 1)
          )
          .shadow(color: Theme.brandFill.opacity(0.24), radius: 18, x: 0, y: 10)
        Text("山外山")
          .font(Theme.Font.display)
          .foregroundStyle(Theme.ink)
        Text("旅行工作台")
          .font(Theme.Font.caption)
          .foregroundStyle(Theme.muted)
      }
    }
    .accessibilityElement(children: .combine)
    .accessibilityLabel("山外山 旅行工作台")
  }
}

/* ---------- 主框架：5 个 tab ----------
   tab bar 不自己画。iOS 26 的原生 TabView 本身就是液态玻璃，
   iOS 18 是系统半透明材质 —— 系统给的永远比自己模拟的准。 */
struct MainTabs: View {
  @Environment(AppModel.self) private var model
  @State private var selection = 0

  var body: some View {
    TabView(selection: $selection) {
      TripsView()
        .tabItem { Label("行程", systemImage: "airplane") }
        .tag(0)

      SpotsView()
        .tabItem { Label("规划", systemImage: "mappin.and.ellipse") }
        .tag(1)

      LedgerView()
        .tabItem { Label("记账", systemImage: "yensign.circle") }
        .tag(2)

      PackView()
        .tabItem { Label("准备", systemImage: "checklist") }
        .tag(3)

      MeView()
        .tabItem { Label("我的", systemImage: "person.crop.circle") }
        .tag(4)
    }
    .tint(Theme.brand)
  }
}

/* ---------- 二级页占位：说清「下一步做什么」，不写 TODO ---------- */
struct ComingSoonView: View {
  let title: String
  let detail: String
  let systemImage: String

  var body: some View {
    ZStack {
      PaperBackdrop()
      EmptyState(title: title, message: detail, actionTitle: nil, systemImage: systemImage)
    }
  }
}

/* ---------- 我的 ---------- */
struct MeView: View {
  @Environment(AppModel.self) private var model
  @State private var showGallery = false

  /// 状态条要能解释「为什么待同步」，不能只甩一个黄字
  private var syncLabel: String {
    if model.offline { return "离线模式" }
    if model.isSynced { return "已同步" }
    if model.dirty { return "待同步 · 改动已存本机" }
    return "待同步"
  }

  private var syncColor: Color {
    if model.offline { return Theme.faint }
    return model.isSynced ? Theme.green : Theme.amber
  }

  private var initial: String {
    let name = model.username.trimmingCharacters(in: .whitespaces)
    return name.isEmpty ? "山" : String(name.prefix(1)).uppercased()
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(spacing: 14) {
          profileCard
          syncCard
          devCard
          logoutCard
        }
        .padding(.horizontal, Theme.Space.page)
        .padding(.top, 8)
        .padding(.bottom, 96)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
      }
      .background(PaperBackdrop())
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .principal) {
          Text("我的")
            .font(Theme.Font.displayS)
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
      }
      .sheet(isPresented: $showGallery) {
        DesignGalleryView()
      }
    }
  }

  /* ---------- 资料卡 ---------- */

  private var profileCard: some View {
    SurfaceCard {
      HStack(spacing: 14) {
        ZStack {
          Circle()
            .strokeBorder(Theme.gradBrand, lineWidth: 3)
            .frame(width: 56, height: 56)
          Circle()
            .fill(Theme.brandSoft)
            .frame(width: 46, height: 46)
          Text(initial)
            .font(Theme.Font.title)
            .foregroundStyle(Theme.brand)
        }
        .accessibilityHidden(true)

        VStack(alignment: .leading, spacing: 5) {
          Text(model.username.isEmpty ? "未登录" : model.username)
            .font(Theme.Font.headline)
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
          HStack(spacing: 6) {
            Text(model.offline ? "离线模式" : (model.shared ? "家庭共享空间" : "个人空间"))
              .font(Theme.Font.tiny)
              .foregroundStyle(Theme.brand)
              .padding(.horizontal, 8)
              .padding(.vertical, 3)
              .background(Theme.brandSoft, in: Capsule())
            HStack(spacing: 4) {
              Circle()
                .fill(syncColor)
                .frame(width: 6, height: 6)
              Text(model.isSynced ? "已同步" : (model.offline ? "仅本机" : "待同步"))
                .font(Theme.Font.tiny)
                .foregroundStyle(Theme.muted)
            }
          }
        }
        Spacer(minLength: 0)
      }
    }
    .accessibilityElement(children: .combine)
  }

  /* ---------- 同步 ---------- */

  private var syncCard: some View {
    SurfaceCard {
      VStack(alignment: .leading, spacing: 10) {
        SectionHeader(title: "同步", eyebrow: "数据")

        VStack(spacing: 8) {
          infoRow("状态", syncLabel, tint: syncColor)
          infoRow("版本", "rev \(model.rev)")
          if model.dirty {
            infoRow("本地改动", "已保存到本机", tint: Theme.orange)
          }
          if model.conflictCount > 0 {
            infoRow("合并冲突", "\(model.conflictCount) 处", tint: Theme.orange)
          }
          if let last = model.lastSync {
            infoRow("上次同步", last.formatted(date: .abbreviated, time: .shortened), tint: Theme.muted)
          }
        }

        if model.needsSignIn {
          Button {
            Task { await model.signOut() }
          } label: {
            HStack(spacing: 6) {
              Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .semibold))
              Text("登录已过期，点此重新登录")
                .font(Theme.Font.caption.weight(.semibold))
            }
            .foregroundStyle(Theme.orange)
            .frame(minHeight: 36)
          }
          .buttonStyle(.plain)
        }

        GlassPill(title: "立即同步", systemImage: "arrow.clockwise") {
          Task { try? await model.refresh() }
        }
        .disabled(model.busy || model.offline)
        .opacity(model.busy || model.offline ? 0.5 : 1)
      }
    }
  }

  private func infoRow(_ title: String, _ value: String, tint: Color = Theme.ink) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 8) {
      Text(title)
        .font(Theme.Font.body)
        .foregroundStyle(Theme.ink2)
      Spacer(minLength: 8)
      Text(value)
        .font(Theme.Font.body)
        .foregroundStyle(tint)
        .multilineTextAlignment(.trailing)
    }
    .frame(minHeight: 28)
    .accessibilityElement(children: .combine)
  }

  /* ---------- 开发 ---------- */

  private var devCard: some View {
    SurfaceCard(padding: 0) {
      Button {
        showGallery = true
      } label: {
        HStack(spacing: 12) {
          CategorySquircle(symbol: "paintpalette.fill", color: Theme.violet, size: 34)
          VStack(alignment: .leading, spacing: 2) {
            Text("设计画廊")
              .font(Theme.Font.body.weight(.medium))
              .foregroundStyle(Theme.ink)
            Text("组件、色板、字阶，浅色 / 深色 / 大字号一次看完")
              .font(Theme.Font.tiny)
              .foregroundStyle(Theme.muted)
              .lineLimit(1)
          }
          Spacer(minLength: 6)
          Image(systemName: "chevron.right")
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Theme.faint)
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 58)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel("设计画廊")
    }
  }

  /* ---------- 退出 ---------- */

  private var logoutCard: some View {
    SurfaceCard(padding: 0) {
      Button {
        Task { await model.signOut() }
      } label: {
        HStack(spacing: 8) {
          Image(systemName: "rectangle.portrait.and.arrow.right")
            .font(.system(size: 15, weight: .semibold))
          Text("退出登录")
            .font(Theme.Font.body.weight(.medium))
        }
        .foregroundStyle(Theme.red)
        .frame(maxWidth: .infinity)
        .frame(height: 52)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel("退出登录")
    }
  }
}
