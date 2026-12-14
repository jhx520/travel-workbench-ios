import SwiftUI

/* 登录页：三个输入框，一个测试连接，一个离线使用。
   地址带记忆、密码不记忆 —— 和网页版行为一致。 */
struct LoginView: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    @Bindable var model = model

    ZStack {
      Theme.canvas.ignoresSafeArea()

      ScrollView {
        VStack(spacing: 26) {
          header

          VStack(spacing: 14) {
            field(title: "服务器地址", hint: "travel.example.com 或 http://192.168.1.10:3063") {
              TextField("", text: $model.serverText)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
            }

            field(title: "账户") {
              TextField("", text: $model.username)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            }

            field(title: "密码") {
              SecureField("", text: $model.password)
            }
          }

          if let notice = model.notice {
            Text(notice)
              .font(Theme.Font.caption)
              .foregroundStyle(Theme.muted)
              .multilineTextAlignment(.center)
              .padding(.horizontal, 8)
          }

          VStack(spacing: 12) {
            Button {
              Task { await model.signIn() }
            } label: {
              Group {
                if model.busy {
                  ProgressView().tint(.white)
                } else {
                  Text("登录").font(Theme.Font.headline)
                }
              }
              .frame(maxWidth: .infinity)
              .frame(height: 50)
              .foregroundStyle(.white)
              .background(Theme.accentFill, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(model.busy)

            HStack(spacing: 12) {
              Button {
                Task { await model.testConnection() }
              } label: {
                Text("测试连接")
                  .font(Theme.Font.caption)
                  .foregroundStyle(Theme.accentFill)
                  .frame(maxWidth: .infinity)
                  .frame(height: 42)
                  .glassSurface(in: RoundedRectangle(cornerRadius: 13, style: .continuous))
              }
              .buttonStyle(.plain)

              Button {
                model.useOffline()
              } label: {
                Text("离线使用")
                  .font(Theme.Font.caption)
                  .foregroundStyle(Theme.muted)
                  .frame(maxWidth: .infinity)
                  .frame(height: 42)
                  .glassSurface(in: RoundedRectangle(cornerRadius: 13, style: .continuous))
              }
              .buttonStyle(.plain)
            }
          }

          Text("登录后读写的是同一份数据：搭一趟行程，网页和手机会同时看到。")
            .font(Theme.Font.tiny)
            .foregroundStyle(Theme.faint)
            .multilineTextAlignment(.center)
        }
        .padding(.horizontal, Theme.Space.page)
        .padding(.top, 56)
        .padding(.bottom, 40)
      }
    }
  }

  private var header: some View {
    VStack(spacing: 12) {
      RoundedRectangle(cornerRadius: 20, style: .continuous)
        .fill(
          LinearGradient(
            colors: [Theme.accentFill, Color(hex: 0x74ABFF)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
          )
        )
        .frame(width: 64, height: 64)
        .overlay(
          Image(systemName: "airplane.departure")
            .font(.system(size: 26, weight: .semibold))
            .foregroundStyle(.white)
        )

      Text("旅行工作台")
        .font(Theme.Font.bigTitle)
        .foregroundStyle(Theme.ink)
      Text("行程 · 记账 · 清单，一处改处处同步")
        .font(Theme.Font.caption)
        .foregroundStyle(Theme.muted)
    }
  }

  @ViewBuilder
  private func field<Content: View>(
    title: String,
    hint: String? = nil,
    @ViewBuilder content: () -> Content
  ) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(title)
        .font(Theme.Font.tiny)
        .foregroundStyle(Theme.muted)
      content()
        .font(Theme.Font.body)
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 14)
        .frame(height: 48)
        .cardSurface(cornerRadius: 14)
      if let hint {
        Text(hint)
          .font(Theme.Font.tiny)
          .foregroundStyle(Theme.faint)
      }
    }
  }
}
