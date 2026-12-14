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
        Image(systemName: "airplane.departure")
          .font(.system(size: 38, weight: .semibold))
          .foregroundStyle(Theme.accentFill)
        Text("旅行工作台")
          .font(Theme.Font.title)
          .foregroundStyle(Theme.ink)
      }
    }
  }
}

/* ---------- 主框架：4 个 tab ----------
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

      LedgerView()
        .tabItem { Label("记账", systemImage: "yensign.circle") }
        .tag(1)

      PackView()
        .tabItem { Label("准备", systemImage: "checklist") }
        .tag(2)

      MeView()
        .tabItem { Label("我的", systemImage: "person.crop.circle") }
        .tag(3)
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

struct LedgerView: View {
  var body: some View {
    NavigationStack {
      ComingSoonView(
        title: "按行程看账",
        detail: "P3 落地：记一笔、按行程的支出结构、同行人分摊与转账方案。",
        systemImage: "yensign.circle"
      )
      .navigationTitle("记账")
    }
  }
}

struct PackView: View {
  var body: some View {
    NavigationStack {
      ComingSoonView(
        title: "打包清单",
        detail: "P3 落地：按证件 / 电子 / 生活 / 衣物分组的勾选清单，进度跟随行程概览。",
        systemImage: "checklist"
      )
      .navigationTitle("准备")
    }
  }
}

/* ---------- 我的 ---------- */
struct MeView: View {
  @Environment(AppModel.self) private var model
  @State private var showGallery = false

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
            Text(model.isSynced ? "已同步" : "待同步")
              .foregroundStyle(model.isSynced ? Theme.green : Theme.orange)
          }
          LabeledContent("版本") { Text("rev \(model.rev)") }
          if model.conflictCount > 0 {
            LabeledContent("合并冲突") {
              Text("\(model.conflictCount) 处")
                .foregroundStyle(Theme.orange)
            }
          }
          Button("立即同步") {
            Task { try? await model.refresh() }
          }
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
