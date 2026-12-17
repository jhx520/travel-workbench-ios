import SwiftUI

/* ============================================================
 * 登录页
 *
 * 背景不是纯色：暖纸 + 等高线 + 顶部品牌径向光 + 左上暖光晕。
 * 表单装进一张玻璃卡：输入框 cardAlt 底、聚焦时外圈 brand 1.5pt；
 * 测试连接结果用「圆点 + 文案」，不用整条横幅。
 * iPad：左 55% 品牌面板（晨雾渐变 + 等高线），右 45% 表单。
 * 地址带记忆、密码不记忆 —— 和网页版行为一致。
 * ============================================================ */
struct LoginView: View {
  @Environment(\.horizontalSizeClass) private var sizeClass

  var body: some View {
    if sizeClass == .regular {
      HStack(spacing: 0) {
        BrandPanel()
          .frame(maxWidth: .infinity, maxHeight: .infinity)
        LoginForm()
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .background(PaperBackdrop())
      }
    } else {
      ZStack {
        LoginBackdrop()
        LoginForm()
      }
    }
  }
}

/* ---------- 背景 ---------- */

private struct LoginBackdrop: View {
  var body: some View {
    ZStack {
      PaperBackdrop()
      ContourBackdrop(seed: 42, color: Theme.brand, opacity: 0.12, rings: 8)
        .ignoresSafeArea()
      RadialGradient(
        colors: [Theme.brandFill.opacity(0.20), .clear],
        center: .top,
        startRadius: 0,
        endRadius: 340
      )
      .ignoresSafeArea()
      RadialGradient(
        colors: [Color(hex: 0xFFE7C2).opacity(0.50), .clear],
        center: .topLeading,
        startRadius: 0,
        endRadius: 220
      )
      .ignoresSafeArea()
    }
    .accessibilityHidden(true)
  }
}

/* ---------- iPad 左栏品牌面板 ---------- */

private struct BrandPanel: View {
  var body: some View {
    ZStack(alignment: .bottomLeading) {
      Theme.gradBrand
      ContourBackdrop(seed: 21, color: .white, opacity: 0.16, rings: 9)
      RadialGradient(
        colors: [.white.opacity(0.32), .clear],
        center: .topLeading,
        startRadius: 0,
        endRadius: 280
      )
      VStack(alignment: .leading, spacing: 14) {
        Image("AppMark")
          .resizable()
          .interpolation(.high)
          .frame(width: 72, height: 72)
          .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
          .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
              .strokeBorder(.white.opacity(0.45), lineWidth: 1)
          )
          .shadow(color: .black.opacity(0.18), radius: 16, x: 0, y: 8)

        Text("山外山")
          .font(Theme.Font.displayXL)
          .foregroundStyle(.white)
        Text("把一趟旅行，收进一个工作台")
          .font(Theme.Font.body)
          .foregroundStyle(.white.opacity(0.92))
        Text("行程 · 记账 · 清单，一处改处处同步")
          .font(Theme.Font.caption)
          .foregroundStyle(.white.opacity(0.78))
      }
      .padding(44)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
    .clipped()
    .accessibilityElement(children: .combine)
    .accessibilityLabel("山外山，把一趟旅行，收进一个工作台")
  }
}

/* ---------- 表单 ---------- */

private struct LoginForm: View {
  @Environment(AppModel.self) private var model
  @FocusState private var focus: Field?

  private enum Field: Hashable {
    case server, user, pass
  }

  var body: some View {
    @Bindable var model = model

    ScrollView {
      VStack(spacing: 20) {
        header

        SurfaceCard(padding: 18) {
          VStack(spacing: 14) {
            field("服务器地址", hint: "travel.example.com 或 http://192.168.1.10:3063", focused: focus == .server) {
              TextField("", text: $model.serverText)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .submitLabel(.next)
                .focused($focus, equals: .server)
                .onSubmit { focus = .user }
            }

            field("账户", focused: focus == .user) {
              TextField("", text: $model.username)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.next)
                .focused($focus, equals: .user)
                .onSubmit { focus = .pass }
            }

            field("密码", focused: focus == .pass) {
              SecureField("", text: $model.password)
                .submitLabel(.go)
                .focused($focus, equals: .pass)
                .onSubmit { Task { await model.signIn() } }
            }

            if let notice = model.notice {
              noticeLine(notice)
            }

            PrimaryButton(
              title: "进入山外山",
              systemImage: "arrow.right",
              isLoading: model.busy,
              isEnabled: !model.busy
            ) {
              focus = nil
              Task { await model.signIn() }
            }
          }
        }

        HStack(spacing: 10) {
          Button {
            Task { await model.testConnection() }
          } label: {
            Label("测试连接", systemImage: "antenna.radiowaves.left.and.right")
              .font(Theme.Font.caption.weight(.semibold))
              .foregroundStyle(Theme.brand)
              .frame(maxWidth: .infinity)
              .frame(height: 44)
              .glassSurface(in: RoundedRectangle(cornerRadius: 14, style: .continuous))
          }
          .buttonStyle(PressableStyle())
          .disabled(model.busy)

          Button {
            model.useOffline()
          } label: {
            Label("离线示例", systemImage: "tray.and.arrow.down")
              .font(Theme.Font.caption.weight(.semibold))
              .foregroundStyle(Theme.ink2)
              .frame(maxWidth: .infinity)
              .frame(height: 44)
              .glassSurface(in: RoundedRectangle(cornerRadius: 14, style: .continuous))
          }
          .buttonStyle(PressableStyle())
        }

        Text("登录后读写的是同一份数据：搭一趟行程，网页和手机会同时看到。")
          .font(Theme.Font.tiny)
          .foregroundStyle(Theme.faint)
          .multilineTextAlignment(.center)
          .padding(.horizontal, 12)
      }
      .padding(.horizontal, Theme.Space.page)
      .padding(.top, 44)
      .padding(.bottom, 40)
      .frame(maxWidth: 460)
      .frame(maxWidth: .infinity)
    }
    .scrollDismissesKeyboard(.interactively)
    .scrollIndicators(.hidden)
  }

  private var header: some View {
    VStack(spacing: 10) {
      /* 用网页版同一个标记：用户在桌面和 App 里看到的是同一个东西 */
      Image("AppMark")
        .resizable()
        .interpolation(.high)
        .frame(width: 68, height: 68)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
          RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(.white.opacity(0.5), lineWidth: 1)
        )
        .shadow(color: Theme.brandFill.opacity(0.26), radius: 18, x: 0, y: 10)

      Text("山外山")
        .font(Theme.Font.displayXL)
        .foregroundStyle(Theme.ink)
      Text("把一趟旅行，收进一个工作台")
        .font(Theme.Font.caption)
        .foregroundStyle(Theme.muted)
    }
    .accessibilityElement(children: .combine)
    .accessibilityLabel("山外山，把一趟旅行，收进一个工作台")
  }

  @ViewBuilder
  private func field<Content: View>(
    _ title: String,
    hint: String? = nil,
    focused: Bool,
    @ViewBuilder content: () -> Content
  ) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(title)
        .font(Theme.Font.eyebrow)
        .tracking(0.6)
        .foregroundStyle(Theme.muted)
      content()
        .font(Theme.Font.body)
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 14)
        .frame(height: 48)
        .background(
          Theme.cardAlt,
          in: RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
        )
        .overlay(
          RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
            .strokeBorder(focused ? Theme.brand : Color.clear, lineWidth: 1.5)
        )
        .animation(Theme.Motion.fade, value: focused)
      if let hint {
        Text(hint)
          .font(Theme.Font.tiny)
          .foregroundStyle(Theme.faint)
      }
    }
  }

  /// 测试连接 / 登录的结果：圆点 + 文案，不只靠颜色
  private func noticeLine(_ text: String) -> some View {
    let ok = text.contains("连接成功")
    return HStack(alignment: .top, spacing: 6) {
      Circle()
        .fill(ok ? Theme.green : Theme.orange)
        .frame(width: 6, height: 6)
        .padding(.top, 6)
        .accessibilityHidden(true)
      Text(text)
        .font(Theme.Font.caption)
        .foregroundStyle(ok ? Theme.green : Theme.orange)
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 0)
    }
    .accessibilityElement(children: .combine)
  }
}
