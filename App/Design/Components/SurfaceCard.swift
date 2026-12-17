import SwiftUI

/* ============================================================
 * 容器类组件：SurfaceCard / SectionHeader / EmptyState
 * ============================================================ */

/// 纯色卡 + 双层阴影 + 发丝边，内边距默认 18、圆角 22
struct SurfaceCard<Content: View>: View {
  let padding: CGFloat
  let radius: CGFloat
  let fill: Bool
  let content: Content

  init(
    padding: CGFloat = 18,
    radius: CGFloat = Theme.Radius.card,
    fill: Bool = true,
    @ViewBuilder content: () -> Content
  ) {
    self.padding = padding
    self.radius = radius
    self.fill = fill
    self.content = content()
  }

  var body: some View {
    content
      .padding(padding)
      .frame(maxWidth: fill ? .infinity : nil, alignment: .leading)
      .cardSurface(cornerRadius: radius)
  }
}

/// eyebrow 小标签 + 宋体/分区标题 + 右侧动作或计数
struct SectionHeader: View {
  let title: String
  var eyebrow: String? = nil
  var trailing: String? = nil
  var actionTitle: String? = nil
  var action: (() -> Void)? = nil

  var body: some View {
    HStack(alignment: .lastTextBaseline, spacing: 8) {
      VStack(alignment: .leading, spacing: 3) {
        if let eyebrow, !eyebrow.isEmpty {
          Text(eyebrow)
            .font(Theme.Font.eyebrow)
            .tracking(0.8)
            .foregroundStyle(Theme.muted)
        }
        Text(title)
          .font(Theme.Font.displayS)
          .foregroundStyle(Theme.ink)
      }
      Spacer(minLength: 8)
      if let trailing, !trailing.isEmpty {
        Text(trailing)
          .font(Theme.Font.number(.caption, weight: .semibold))
          .foregroundStyle(Theme.muted)
      }
      if let actionTitle, let action {
        Button(action: action) {
          Text(actionTitle)
            .font(Theme.Font.caption.weight(.semibold))
            .foregroundStyle(Theme.brand)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
      }
    }
    .accessibilityElement(children: .combine)
  }
}

/// 空态：等高线山形插画 + 标题 + 说明 + 主按钮
struct EmptyState: View {
  let title: String
  let message: String
  var actionTitle: String? = nil
  var systemImage: String = "mountain.2.fill"
  var action: (() -> Void)? = nil

  var body: some View {
    VStack(spacing: 14) {
      ZStack {
        RoundedRectangle(cornerRadius: 28, style: .continuous)
          .fill(Theme.brandSoft)
        ContourBackdrop(seed: 11, color: Theme.brand, opacity: 0.20, rings: 5)
        Image(systemName: systemImage)
          .font(.system(size: 32, weight: .semibold))
          .foregroundStyle(Theme.gradBrand)
      }
      .frame(width: 116, height: 116)
      .accessibilityHidden(true)

      Text(title)
        .font(Theme.Font.displayS)
        .foregroundStyle(Theme.ink)
        .multilineTextAlignment(.center)
      Text(message)
        .font(Theme.Font.caption)
        .foregroundStyle(Theme.muted)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
      if let actionTitle, let action {
        PrimaryButton(title: actionTitle, systemImage: "plus", action: action)
          .frame(maxWidth: 220)
          .padding(.top, 6)
      }
    }
    .padding(.horizontal, 32)
    .padding(.vertical, 28)
    .frame(maxWidth: .infinity)
  }
}
