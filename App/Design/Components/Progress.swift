import SwiftUI

/* ============================================================
 * 进度类：ProgressRing / ProgressBar / StatTile
 * ============================================================ */

/// 环形进度：直径 44 / 72，线宽 5 / 7，圆头；超支传暖色渐变
struct ProgressRing: View {
  let value: Double
  var size: CGFloat = 44
  var lineWidth: CGFloat = 5
  var colors: [Color] = [Theme.brandFill, Theme.teal]
  var track: Color = Theme.line
  var label: String = "进度"

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var clamped: Double {
    min(max(value, 0), 1)
  }

  private var percentText: String {
    "\(Int((clamped * 100).rounded()))%"
  }

  var body: some View {
    ZStack {
      Circle().stroke(track, lineWidth: lineWidth)
      Circle()
        .trim(from: 0, to: CGFloat(clamped))
        .stroke(
          AngularGradient(colors: colors, center: .center),
          style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
        )
        .rotationEffect(.degrees(-90))
        .animation(reduceMotion ? Theme.Motion.fade : Theme.Motion.press, value: clamped)
    }
    .frame(width: size, height: size)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(label)
    .accessibilityValue(percentText)
  }
}

/// 细进度条：高 6，胶囊，渐变填充
struct ProgressBar: View {
  let value: Double
  var height: CGFloat = 6
  var colors: [Color] = [Theme.brandFill, Theme.teal]
  var track: Color = Theme.line

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var clamped: Double {
    min(max(value, 0), 1)
  }

  var body: some View {
    GeometryReader { geo in
      ZStack(alignment: .leading) {
        Capsule().fill(track.opacity(0.7))
        Capsule()
          .fill(
            LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)
          )
          .frame(width: max(height, geo.size.width * CGFloat(clamped)))
      }
    }
    .frame(height: height)
    .animation(reduceMotion ? nil : Theme.Motion.press, value: clamped)
    .accessibilityHidden(true)
  }
}

/// 三格统计块：大数字 24 rounded + eyebrow 标签
struct StatTile: View {
  let value: String
  let label: String
  var tint: Color = Theme.ink

  var body: some View {
    VStack(alignment: .leading, spacing: 5) {
      Text(value)
        .font(Theme.Font.number(.title2, weight: .bold))
        .foregroundStyle(tint)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
      Text(label)
        .font(Theme.Font.eyebrow)
        .tracking(0.6)
        .foregroundStyle(Theme.muted)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 13)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
        .strokeBorder(Theme.ink.opacity(0.05), lineWidth: 0.5)
    )
    .accessibilityElement(children: .combine)
    .accessibilityLabel("\(label) \(value)")
  }
}
