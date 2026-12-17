import SwiftUI

/* ============================================================
 * 筛选与切换：Chip / ChipRail / DayRail
 * ============================================================ */

/// 筛选胶囊：视觉高 34，命中区 44；选中 = 晨雾渐变白字
struct Chip: View {
  let title: String
  var count: Int? = nil
  let selected: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 5) {
        Text(title)
          .font(Theme.Font.caption.weight(.semibold))
          .lineLimit(1)
        if let count {
          Text("\(count)")
            .font(Theme.Font.caption.weight(.bold))
            .opacity(0.78)
        }
      }
      .foregroundStyle(selected ? Color.white : Theme.ink2)
      .padding(.horizontal, 14)
      .frame(height: 34)
      .background {
        if selected {
          Capsule().fill(Theme.gradBrand)
        } else {
          Capsule().fill(Theme.card)
        }
      }
      .overlay {
        if !selected {
          Capsule().strokeBorder(Theme.line, lineWidth: 0.8)
        }
      }
      .frame(minHeight: 44)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(count == nil ? title : "\(title)，\(count ?? 0) 项")
    .accessibilityAddTraits(selected ? AccessibilityTraits.isSelected : AccessibilityTraits())
  }
}

/// 横向可滚动的胶囊轨道（自带左右 20 边距，外层不要再加）
struct ChipRail<Content: View>: View {
  let content: Content

  init(@ViewBuilder content: () -> Content) {
    self.content = content()
  }

  var body: some View {
    ScrollView(.horizontal) {
      HStack(spacing: 8) {
        content
      }
      .padding(.horizontal, Theme.Space.page)
      .padding(.vertical, 2)
    }
    .scrollIndicators(.hidden)
  }
}

/// 天切换轨道的一项
struct DayRailItem: Identifiable, Equatable {
  let id: Int          // 1...N 天；0 = 待规划
  let title: String    // "D1" / "待规划"
  let subtitle: String // "5.12" / "2 个"
  let count: Int
}

/// 天切换轨道：宽 62，选中渐变，待规划虚线边，命中区 ≥ 44
struct DayRail: View {
  let items: [DayRailItem]
  @Binding var selection: Int
  @Namespace private var namespace
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    ScrollView(.horizontal) {
      HStack(spacing: 8) {
        ForEach(items) { item in
          itemButton(item)
        }
      }
      .padding(.horizontal, Theme.Space.page)
      .padding(.vertical, 2)
      .animation(reduceMotion ? nil : Theme.Motion.select, value: selection)
    }
    .scrollIndicators(.hidden)
  }

  private func itemButton(_ item: DayRailItem) -> some View {
    let active = item.id == selection
    return Button {
      selection = item.id
    } label: {
      VStack(spacing: 1) {
        Text(item.title)
          .font(Theme.Font.caption.weight(.bold))
          .lineLimit(1)
          .minimumScaleFactor(0.8)
        Text(item.subtitle)
          .font(Theme.Font.tiny)
          .opacity(active ? 0.9 : 0.75)
      }
      .foregroundStyle(active ? Color.white : Theme.ink2)
      .frame(width: 62, height: 44)
      .background {
        if active {
          RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Theme.gradBrand)
            .matchedGeometryEffect(id: "day-rail-selection", in: namespace)
        } else if item.id == 0 {
          RoundedRectangle(cornerRadius: 14, style: .continuous)
            .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            .foregroundStyle(Theme.faint)
        } else {
          RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Theme.card)
            .overlay(
              RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Theme.line, lineWidth: 0.6)
            )
        }
      }
      .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
    .buttonStyle(.plain)
    .accessibilityLabel("\(item.title) \(item.subtitle)，\(item.count) 个地点")
    .accessibilityAddTraits(active ? AccessibilityTraits.isSelected : AccessibilityTraits())
  }
}
