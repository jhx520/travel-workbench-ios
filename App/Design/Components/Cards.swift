import SwiftUI
import TravelKit

/* ============================================================
 * 卡片与数据展示：HeroTripCard / TripRowCard / AvatarStack
 *                CategorySquircle / AmountText
 * ============================================================ */

/// 首页「下一趟」：高 220，圆角 28，信息压在 scrim 上
struct HeroTripCard: View {
  let title: String
  var id: String = ""
  var cover: String? = nil
  let subtitle: String
  let status: TripStatus
  var badge: String? = nil
  var progress: Double = 0
  var progressText: String = ""
  var moneyText: String = ""
  var companions: [String] = []
  var action: () -> Void

  var body: some View {
    Button(action: action) {
      ZStack(alignment: .bottomLeading) {
        CoverView(
          name: title,
          id: id,
          cover: cover,
          cornerRadius: Theme.Radius.hero,
          scrim: true
        )
        VStack(alignment: .leading, spacing: 9) {
          HStack(alignment: .center, spacing: 8) {
            StatusPill(status: status)
            Spacer(minLength: 4)
            if let badge, !badge.isEmpty {
              Text(badge)
                .font(Theme.Font.tiny)
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .glassSurface(in: Capsule())
            }
          }
          Spacer(minLength: 0)
          Text(title)
            .font(Theme.Font.displayHero)
            .foregroundStyle(.white)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            .multilineTextAlignment(.leading)
          if !subtitle.isEmpty {
            Text(subtitle)
              .font(Theme.Font.caption)
              .foregroundStyle(.white.opacity(0.88))
              .lineLimit(1)
          }
          HStack(spacing: 9) {
            ProgressRing(
              value: progress,
              size: 32,
              lineWidth: 4,
              colors: [.white, .white.opacity(0.85)],
              track: .white.opacity(0.25),
              label: "预算进度"
            )
            .accessibilityHidden(true)
            if !progressText.isEmpty {
              Text(progressText)
                .font(Theme.Font.number(.caption, weight: .bold))
                .foregroundStyle(.white)
            }
            if !moneyText.isEmpty {
              Text(moneyText)
                .font(Theme.Font.caption.weight(.medium))
                .foregroundStyle(.white.opacity(0.90))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 4)
            if !companions.isEmpty {
              AvatarStack(names: companions, size: 24, ring: .white.opacity(0.9))
            }
          }
        }
        .padding(18)
      }
      .frame(height: 220)
      .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.hero, style: .continuous))
      .elevation(.hero)
    }
    .buttonStyle(PressableStyle())
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(status.label)行程，\(title)，\(subtitle)，预算已用 \(progressText)")
    .accessibilityAddTraits(.isButton)
  }
}

/// 列表行程卡：左 76×76 缩略图 + 右信息，约 112 高
struct TripRowCard: View {
  let title: String
  var id: String = ""
  var cover: String? = nil
  let city: String
  let dateLine: String
  let status: TripStatus
  var progress: Double = 0
  var progressText: String = ""
  var meta: String = ""
  var selected: Bool = false

  var body: some View {
    HStack(alignment: .top, spacing: 14) {
      CoverView(
        name: title,
        id: id,
        cover: cover,
        cornerRadius: Theme.Radius.md
      )
      .frame(width: 76, height: 76)

      VStack(alignment: .leading, spacing: 4) {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          Text(title)
            .font(Theme.Font.headline)
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
          Spacer(minLength: 4)
          StatusPill(status: status)
        }
        if !city.isEmpty {
          Text(city)
            .font(Theme.Font.caption)
            .foregroundStyle(Theme.muted)
            .lineLimit(1)
        }
        Text(dateLine)
          .font(Theme.Font.caption)
          .foregroundStyle(Theme.muted)
          .lineLimit(1)
        HStack(spacing: 8) {
          ProgressBar(value: progress, height: 5)
          if !progressText.isEmpty {
            Text(progressText)
              .font(Theme.Font.number(.caption, weight: .semibold))
              .foregroundStyle(Theme.ink2)
          }
        }
        .padding(.top, 2)
        if !meta.isEmpty {
          Text(meta)
            .font(Theme.Font.tiny)
            .foregroundStyle(Theme.faint)
            .lineLimit(1)
        }
      }
    }
    .padding(14)
    .frame(maxWidth: .infinity, alignment: .leading)
    .cardSurface(cornerRadius: Theme.Radius.card)
    .overlay {
      if selected {
        RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
          .strokeBorder(Theme.brand, lineWidth: 1.5)
      }
    }
    .accessibilityElement(children: .combine)
  }
}

/// 同行人头像叠：直径 26，描边 2pt，最多 3 + 「+N」
struct AvatarStack: View {
  let names: [String]
  var size: CGFloat = 26
  var maxCount: Int = 3
  var ring: Color = Theme.card

  var body: some View {
    HStack(spacing: -size * 0.32) {
      ForEach(Array(names.prefix(maxCount).enumerated()), id: \.offset) { entry in
        avatar(entry.element)
      }
      if names.count > maxCount {
        Circle()
          .fill(Theme.cardAlt)
          .frame(width: size, height: size)
          .overlay(Circle().stroke(ring, lineWidth: 2))
          .overlay(
            Text("+\(names.count - maxCount)")
              .font(.system(size: size * 0.36, weight: .semibold))
              .foregroundStyle(Theme.muted)
          )
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(names.isEmpty ? "暂无同行人" : "同行人 \(names.count) 位")
  }

  private func avatar(_ name: String) -> some View {
    let pair = Theme.Cover.pair(for: name)
    return Circle()
      .fill(
        LinearGradient(
          colors: [pair.0, pair.1],
          startPoint: .topLeading,
          endPoint: .bottomTrailing
        )
      )
      .frame(width: size, height: size)
      .overlay(Circle().stroke(ring, lineWidth: 2))
      .overlay(
        Text(String(name.trimmingCharacters(in: .whitespaces).prefix(1)))
          .font(.system(size: size * 0.42, weight: .semibold))
          .foregroundStyle(.white)
      )
  }
}

/// 分类图标底：38×38，圆角 12，浅色底 + 同色系符号
struct CategorySquircle: View {
  let symbol: String
  let color: Color
  var size: CGFloat = 38

  var body: some View {
    RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
      .fill(color.opacity(0.14))
      .frame(width: size, height: size)
      .overlay(
        Image(systemName: symbol)
          .font(.system(size: size * 0.44, weight: .semibold))
          .foregroundStyle(color)
      )
      .accessibilityHidden(true)
  }
}

/// 金额：rounded + 等宽数字 + numericText 过渡
struct AmountText: View {
  let text: String
  var font: Font = Theme.Font.number(.title3, weight: .bold)
  var color: Color = Theme.ink

  var body: some View {
    Text(text)
      .font(font)
      .foregroundStyle(color)
      .monospacedDigit()
      .contentTransition(.numericText())
      .lineLimit(1)
      .minimumScaleFactor(0.6)
  }
}
