import SwiftUI

/* ============================================================
 * 控件：PrimaryButton / PressableStyle / GlassIconButton / GlassBar
 * ============================================================ */

/// 按下反馈：scale 0.98 + 透明度 0.92；减少动态效果时只留透明度
struct PressableStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    PressableBody(configuration: configuration)
  }

  private struct PressableBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
      configuration.label
        .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
        .opacity(configuration.isPressed ? 0.92 : 1)
        .animation(
          reduceMotion ? Theme.Motion.fade : Theme.Motion.press,
          value: configuration.isPressed
        )
    }
  }
}

/// 主操作按钮：晨雾渐变胶囊，高 50
struct PrimaryButton: View {
  let title: String
  var systemImage: String? = nil
  var isLoading: Bool = false
  var isEnabled: Bool = true
  var action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 8) {
        if isLoading {
          ProgressView()
            .controlSize(.small)
            .tint(.white)
        } else if let systemImage {
          Image(systemName: systemImage)
            .font(.system(size: 15, weight: .semibold))
        }
        Text(title)
          .font(Theme.Font.headline)
          .lineLimit(1)
      }
      .foregroundStyle(.white)
      .frame(maxWidth: .infinity)
      .frame(height: 50)
      .background(
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .fill(Theme.gradBrand)
          .opacity(isEnabled ? 1 : 0.45)
      )
      .shadow(color: Theme.brandFill.opacity(isEnabled ? 0.26 : 0), radius: 14, x: 0, y: 8)
    }
    .buttonStyle(PressableStyle())
    .disabled(!isEnabled || isLoading)
    .accessibilityLabel(title)
  }
}

/// 玻璃圆形图标按钮：44×44 命中区
struct GlassIconButton: View {
  let systemImage: String
  var size: CGFloat = 44
  var tint: Color = Theme.ink
  var label: String = ""
  var action: () -> Void

  var body: some View {
    Button(action: action) {
      Image(systemName: systemImage)
        .font(.system(size: 17, weight: .semibold))
        .foregroundStyle(tint)
        .frame(width: size, height: size)
        .glassSurface(in: Circle(), interactive: true)
    }
    .buttonStyle(.plain)
    .accessibilityLabel(label.isEmpty ? systemImage : label)
  }
}

/// 底部玻璃快加条（准备页用）：贴 safeAreaInset，键盘弹出自动上移
struct GlassBar<Content: View>: View {
  let content: Content

  init(@ViewBuilder content: () -> Content) {
    self.content = content()
  }

  var body: some View {
    content
      .padding(.horizontal, 12)
      .padding(.vertical, 9)
      .glassSurface(in: RoundedRectangle(cornerRadius: 26, style: .continuous))
      .padding(.horizontal, 16)
      .padding(.bottom, 8)
  }
}
