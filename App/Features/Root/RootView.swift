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
      Theme.canvas.ignoresSafeArea()
      VStack(spacing: 14) {
        Image("AppMark")
          .resizable()
          .interpolation(.high)
          .frame(width: 56, height: 56)
          .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        Text("山外山")
          .font(Theme.Font.title)
          .foregroundStyle(Theme.ink)
      }
    }
  }
}

/* ---------- 主框架：5 个 tab ----------
   tab bar 不自己画。iOS 26 的原生 TabView 本身就是液态玻璃，
   iOS 18 是系统半透明材质 —— 系统给的永远比自己模拟的准。
   自绘玻璃只用在「浮在内容之上」的东西上：浮动按钮、状态条。 */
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
    .tint(Theme.accentFill)
  }
}

/* ---------- 二级页占位：说清「下一步做什么」，不写 TODO ---------- */
struct ComingSoonView: View {
  let title: String
  let detail: String
  let systemImage: String

  var body: some View {
    VStack(spacing: 12) {
      Image(systemName: systemImage)
        .font(.system(size: 32, weight: .regular))
        .foregroundStyle(Theme.faint)
      Text(title)
        .font(Theme.Font.headline)
        .foregroundStyle(Theme.ink)
      Text(detail)
        .font(Theme.Font.caption)
        .foregroundStyle(Theme.muted)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 36)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Theme.canvas)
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

  var body: some View {
    NavigationStack {
      List {
        Section {
          HStack(spacing: 14) {
            Circle()
              .fill(Theme.accentSoft)
              .frame(width: 46, height: 46)
              .overlay(
                Text(String(model.username.prefix(1)))
                  .font(Theme.Font.headline)
                  .foregroundStyle(Theme.accentFill)
              )
            VStack(alignment: .leading, spacing: 3) {
              Text(model.username.isEmpty ? "未登录" : model.username)
                .font(Theme.Font.headline)
                .foregroundStyle(Theme.ink)
              Text(model.offline ? "离线模式" : (model.shared ? "家庭共享空间" : "个人空间"))
                .font(Theme.Font.caption)
                .foregroundStyle(Theme.muted)
            }
            Spacer()
          }
          .padding(.vertical, 4)
        }

        Section("同步") {
          LabeledContent("状态") {
            Text(syncLabel)
              .foregroundStyle(model.isSynced ? Theme.green : Theme.orange)
          }
          LabeledContent("版本") { Text("rev \(model.rev)") }
          if model.dirty {
            LabeledContent("本地改动") {
              Text("已保存到本机")
                .foregroundStyle(Theme.orange)
            }
          }
          if model.conflictCount > 0 {
            LabeledContent("合并冲突") {
              Text("\(model.conflictCount) 处")
                .foregroundStyle(Theme.orange)
            }
          }
          if let last = model.lastSync {
            LabeledContent("上次同步") {
              Text(last.formatted(date: .abbreviated, time: .shortened))
                .foregroundStyle(Theme.muted)
            }
          }
          if model.needsSignIn {
            Button("登录已过期，点此重新登录") {
              Task { await model.signOut() }
            }
            .foregroundStyle(Theme.orange)
          }
          Button("立即同步") {
            Task { try? await model.refresh() }
          }
          .disabled(model.busy || model.offline)
        }

        Section("开发") {
          Button("设计画廊") { showGallery = true }
            .foregroundStyle(Theme.accentFill)
        }

        Section {
          Button("退出登录", role: .destructive) {
            Task { await model.signOut() }
          }
        }
      }
      .scrollContentBackground(.hidden)
      .background(Theme.canvas)
      .navigationTitle("我的")
      .sheet(isPresented: $showGallery) {
        DesignGalleryView()
      }
    }
  }
}
