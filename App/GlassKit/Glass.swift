import SwiftUI
import TravelKit

/* ============================================================
 * Glass —— 玻璃层
 *
 * 设计原则（写死在代码里，防止以后越用越糊）：
 *   1. 玻璃只用于「浮在内容之上」的控制层：tab bar、浮动按钮、sheet 顶栏；
 *      内容卡片用纯色，整屏玻璃会把对比度拉垮，也吃性能。
 *   2. 每屏玻璃层不超过 3 层。
 *   3. iOS 26 走系统 .glassEffect；iOS 18 走这里的降级实现。
 *      降级态才是主设计 —— 别按真玻璃的效果定稿。
 *
 * 编译开关 LIQUID_GLASS 由 project.yml 的 OTHER_SWIFT_FLAGS 注入。
 * 默认关闭：Xcode 16（iOS 18 SDK）不认识 glassEffect 符号，硬写会编译失败；
 * 用 Xcode 26 构建时再打开，代码本身不用改。
 * ============================================================ */

extension View {
  /// 玻璃表面：给了 shape 就按 shape 裁，没给就用圆角矩形
  @ViewBuilder
  func glassSurface<S: InsettableShape>(
    in shape: S,
    tint: Color? = nil,
    interactive: Bool = false
  ) -> some View {
    #if LIQUID_GLASS
    if #available(iOS 26.0, *) {
      self.glassEffect(
        interactive ? Glass.regular.tint(tint ?? .clear).interactive()
                    : Glass.regular.tint(tint ?? .clear),
        in: shape
      )
    } else {
      self.modifier(FallbackGlass(shape: shape, tint: tint))
    }
    #else
    self.modifier(FallbackGlass(shape: shape, tint: tint))
    #endif
  }

  /// 内容卡片：不是玻璃，是纯色 + 一层极轻的描边
  func cardSurface(cornerRadius: CGFloat = Theme.Radius.card) -> some View {
    self
      .background(Theme.card)
      .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
          .strokeBorder(Theme.line, lineWidth: 0.8)
      )
  }
}

/* ---------- iOS 18 降级玻璃 ----------
   三层叠加才有「玻璃感」，缺一层就会变成半透明灰块：
     ultraThinMaterial 打底 → 左上到右下的高光渐变 → 1px 亮边 + 内阴影 */
struct FallbackGlass<S: InsettableShape>: ViewModifier {
  let shape: S
  let tint: Color?

  func body(content: Content) -> some View {
    content
      .background {
        ZStack {
          shape.fill(.ultraThinMaterial)
          if let tint {
            shape.fill(tint.opacity(0.35))
          }
          // 镜面高光：只在左上角出现，模拟光从上方来
          shape.fill(
            LinearGradient(
              colors: [.white.opacity(0.45), .white.opacity(0.06), .clear],
              startPoint: .topLeading,
              endPoint: .bottomTrailing
            )
          )
        }
      }
      .clipShape(shape)
      .overlay {
        shape.strokeBorder(
          LinearGradient(
            colors: [.white.opacity(0.55), .white.opacity(0.12)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
          ),
          lineWidth: 0.8
        )
      }
      .shadow(color: .black.opacity(0.10), radius: 18, x: 0, y: 8)
  }
}

/* ---------- 常用玻璃件 ---------- */

/// 悬浮胶囊按钮（主操作）
struct GlassPill: View {
  let title: String
  var systemImage: String? = nil
  var tint: Color = Theme.accentFill
  var action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 6) {
        if let systemImage {
          Image(systemName: systemImage).font(.system(size: 15, weight: .semibold))
        }
        Text(title).font(Theme.Font.headline)
      }
      .foregroundStyle(tint)
      .padding(.horizontal, 18)
      .padding(.vertical, 12)
      .glassSurface(in: Capsule(), tint: tint, interactive: true)
    }
    .buttonStyle(.plain)
  }
}

/// 状态胶囊（进行中 / 待出发 / 已完成）
struct StatusPill: View {
  let status: TripStatus

  private var colors: (fg: Color, bg: Color) {
    switch status {
    case .ongoing: return (Theme.green, Theme.greenSoft)
    case .planned: return (Theme.accentFill, Theme.accentSoft)
    case .completed: return (Theme.muted, Theme.hover)
    }
  }

  var body: some View {
    Text(status.label)
      .font(Theme.Font.tiny)
      .foregroundStyle(colors.fg)
      .padding(.horizontal, 9)
      .padding(.vertical, 4)
      .background(colors.bg, in: Capsule())
  }
}
