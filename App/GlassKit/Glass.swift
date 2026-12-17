import SwiftUI
import TravelKit

/* ============================================================
 * Glass —— 玻璃层 + 卡片层
 *
 * 设计原则（写死在代码里，防止以后越用越糊）：
 *   1. 玻璃只用于「浮在内容之上」的控制层：tab bar、浮动按钮、快加条、
 *      地图图例、sheet 顶栏；内容卡片用纯色 + 阴影，整屏玻璃会把对比度
 *      拉垮，也吃性能。
 *   2. 每屏玻璃层不超过 3 层。
 *   3. iOS 26 走系统 .glassEffect；iOS 18 走这里的降级实现。
 *      降级态才是主设计 —— 别按真玻璃的效果定稿。
 *
 * 编译开关 LIQUID_GLASS 由 project.yml 的 OTHER_SWIFT_FLAGS 注入。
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

  /// 内容卡片：纯色 + 双层阴影 + 发丝边（绝不用玻璃）
  func cardSurface(cornerRadius: CGFloat = Theme.Radius.card) -> some View {
    self
      .background(Theme.card)
      .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
          .strokeBorder(Theme.ink.opacity(0.05), lineWidth: 0.5)
      )
      .modifier(CardElevation())
  }

  /// 按档位加阴影（深色自动收敛）
  func elevation(_ level: Theme.Elevation) -> some View {
    modifier(ElevationModifier(level: level))
  }
}

/* ---------- 阴影档位 ----------
   浅色：card = 近影 .04 + 远影 .12；hero = 单层大远影 .26；floating = .20
   深色：去掉近影，只留一层更淡的远影（纯黑在墨夜底上只会糊成一块） */
struct CardElevation: ViewModifier {
  @Environment(\.colorScheme) private var scheme

  func body(content: Content) -> some View {
    if scheme == .dark {
      content.shadow(color: .black.opacity(0.30), radius: 14, x: 0, y: 8)
    } else {
      content
        .shadow(color: .black.opacity(0.04), radius: 2, x: 0, y: 1)
        .shadow(color: .black.opacity(0.12), radius: 26, x: 0, y: 10)
    }
  }
}

struct ElevationModifier: ViewModifier {
  let level: Theme.Elevation
  @Environment(\.colorScheme) private var scheme

  func body(content: Content) -> some View {
    switch level {
    case .none:
      content
    case .card:
      content.modifier(CardElevation())
    case .hero:
      content.shadow(
        color: .black.opacity(scheme == .dark ? 0.42 : 0.26),
        radius: 32,
        x: 0,
        y: 18
      )
    case .floating:
      content.shadow(
        color: .black.opacity(scheme == .dark ? 0.38 : 0.20),
        radius: 26,
        x: 0,
        y: 10
      )
    }
  }
}

/* ---------- iOS 18 降级玻璃 ----------
   三层叠加才有「玻璃感」，缺一层就会变成半透明灰块：
     ultraThinMaterial 打底 → 左上到右下的高光渐变 → 1px 亮边 + 内阴影 */
struct FallbackGlass<S: InsettableShape>: ViewModifier {
  let shape: S
  let tint: Color?
  @Environment(\.colorScheme) private var scheme

  func body(content: Content) -> some View {
    content
      .background {
        ZStack {
          shape.fill(.ultraThinMaterial)
          if let tint {
            shape.fill(tint.opacity(scheme == .dark ? 0.28 : 0.30))
          }
          // 镜面高光：只在左上角出现，模拟光从上方来
          shape.fill(
            LinearGradient(
              colors: [
                .white.opacity(scheme == .dark ? 0.22 : 0.45),
                .white.opacity(0.05),
                .clear
              ],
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
            colors: [
              .white.opacity(scheme == .dark ? 0.30 : 0.55),
              .white.opacity(0.10)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
          ),
          lineWidth: 0.8
        )
      }
      .shadow(color: .black.opacity(scheme == .dark ? 0.30 : 0.12), radius: 16, x: 0, y: 8)
  }
}

/* ---------- 常用玻璃件 ---------- */

/// 悬浮胶囊按钮（主操作）
struct GlassPill: View {
  let title: String
  var systemImage: String? = nil
  var tint: Color = Theme.brand
  var action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 6) {
        if let systemImage {
          Image(systemName: systemImage).font(.system(size: 15, weight: .semibold))
        }
        Text(title).font(Theme.Font.body.weight(.semibold))
      }
      .foregroundStyle(tint)
      .padding(.horizontal, 14)
      .frame(minHeight: 44)
      .glassSurface(in: Capsule(), tint: tint, interactive: true)
    }
    .buttonStyle(.plain)
  }
}

/// 状态胶囊（进行中 / 待出发 / 已完成）—— 圆点 + 文字，不只靠颜色
struct StatusPill: View {
  let status: TripStatus

  private var colors: (fg: Color, bg: Color, dot: Color) {
    switch status {
    case .ongoing: return (Theme.green, Theme.greenSoft, Theme.green)
    case .planned: return (Theme.brand, Theme.brandSoft, Theme.brand)
    case .completed: return (Theme.muted, Theme.hover, Theme.faint)
    }
  }

  var body: some View {
    HStack(spacing: 4) {
      Circle()
        .fill(colors.dot)
        .frame(width: 5, height: 5)
        .accessibilityHidden(true)
      Text(status.label)
        .font(Theme.Font.tiny)
        .foregroundStyle(colors.fg)
    }
    .padding(.horizontal, 8)
    .padding(.vertical, 4)
    .background(colors.bg, in: Capsule())
    .accessibilityElement(children: .combine)
    .accessibilityLabel("状态：\(status.label)")
  }
}
