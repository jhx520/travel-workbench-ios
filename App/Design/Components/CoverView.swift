import SwiftUI
import TravelKit

/* ============================================================
 * 封面系统
 *
 * 优先级：
 *   1. cover 是 http(s):// → CachedCoverImage（ImageCache actor + 降采样）；data: → 本地解码
 *   2. 否则确定性兜底：按 name（空则 id）hash 取 8 组渐变之一
 *      + 等高线 + 左上折角高光
 *   3. 兜底永远只是「画出来的」，绝不写回 payload
 * ============================================================ */

struct CoverView: View {
  let name: String
  var id: String = ""
  var cover: String? = nil
  var cornerRadius: CGFloat = 0
  var scrim: Bool = false
  var showsContour: Bool = true

  private var trimmedCover: String {
    (cover ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private var remoteURL: URL? {
    let t = trimmedCover
    guard t.hasPrefix("http://") || t.hasPrefix("https://") else { return nil }
    return URL(string: t)
  }

  private var dataSource: String? {
    trimmedCover.hasPrefix("data:") ? trimmedCover : nil
  }

  /// 列表缩略图降采样到 400px，大图（详情 Hero / 行程单）留 1400px
  private var remoteMaxPixel: CGFloat {
    cornerRadius >= Theme.Radius.lg ? 1400 : 400
  }

  private var pair: (Color, Color) {
    Theme.Cover.pair(for: name, id: id)
  }

  var body: some View {
    ZStack {
      fallback
      if let remoteURL {
        CachedCoverImage(url: remoteURL, maxPixel: remoteMaxPixel)
      } else if let dataSource {
        DataCoverImage(source: dataSource)
      }
      if scrim {
        Theme.gradScrim
      }
    }
    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    .accessibilityHidden(true)
  }

  private var fallback: some View {
    ZStack {
      LinearGradient(
        colors: [pair.0, pair.1],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
      )
      if showsContour {
        ContourBackdrop(seed: ContourBackdrop.seed(for: name.isEmpty ? id : name))
          .opacity(0.55)
      }
      // 左上折角高光
      LinearGradient(
        colors: [.white.opacity(0.30), .clear],
        startPoint: .topLeading,
        endPoint: .center
      )
    }
  }
}

/// data: 封面（网页版上传的小图会存成 base64），只解一次
private struct DataCoverImage: View {
  let source: String
  @State private var image: UIImage?

  var body: some View {
    Group {
      if let image {
        Image(uiImage: image).resizable().scaledToFill()
      } else {
        Color.clear
      }
    }
    .task(id: source) {
      image = Self.decode(source)
    }
  }

  private static func decode(_ source: String) -> UIImage? {
    guard let comma = source.firstIndex(of: ",") else { return nil }
    let body = String(source[source.index(after: comma)...])
    guard let data = Data(base64Encoded: body, options: .ignoreUnknownCharacters) else {
      return nil
    }
    return UIImage(data: data)
  }
}

/* ============================================================
 * 等高线母题
 * ============================================================ */

struct ContourBackdrop: View {
  var seed: Int = 0
  var color: Color = .white
  var opacity: Double = 0.16
  var lineWidth: CGFloat = 1
  var rings: Int = 7

  static func seed(for key: String) -> Int {
    var k = 7
    for unit in key.utf16 {
      k = (k * 31 + Int(unit)) % 9973
    }
    return k
  }

  var body: some View {
    Canvas { context, size in
      let center = CGPoint(x: size.width * 0.5, y: size.height * 0.58)
      let maxRadius = max(size.width, size.height) * 0.72
      let steps = 48
      for ring in 0..<max(1, rings) {
        let base = maxRadius * CGFloat(ring + 1) / CGFloat(max(1, rings))
        var path = Path()
        for step in 0...steps {
          let angle = Double(step) / Double(steps) * Double.pi * 2
          let wobble = 0.14 * sin(angle * Double(2 + ring % 3) + Double(seed % 17) * 0.37 + Double(ring) * 0.8)
            + 0.07 * sin(angle * 5 + Double(seed % 11))
          let radius = base * CGFloat(1 + wobble)
          let point = CGPoint(
            x: center.x + CGFloat(cos(angle)) * radius,
            y: center.y + CGFloat(sin(angle)) * radius * 0.72
          )
          if step == 0 {
            path.move(to: point)
          } else {
            path.addLine(to: point)
          }
        }
        path.closeSubpath()
        context.stroke(path, with: .color(color.opacity(opacity)), lineWidth: lineWidth)
      }
    }
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}

/* ============================================================
 * 纸感底：暖纸 + 三层极淡径向光（上白、右冷蓝、下暖琥珀）
 * ============================================================ */

struct PaperBackdrop: View {
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    ZStack {
      Theme.paper
      RadialGradient(
        colors: [Color(hex: 0xE8F0FF).opacity(scheme == .dark ? 0.10 : 0.55), .clear],
        center: .topTrailing,
        startRadius: 0,
        endRadius: 380
      )
      RadialGradient(
        colors: [Color(hex: 0xFFF1E2).opacity(scheme == .dark ? 0.05 : 0.45), .clear],
        center: .bottomLeading,
        startRadius: 0,
        endRadius: 420
      )
      if scheme != .dark {
        RadialGradient(
          colors: [Color.white.opacity(0.90), .clear],
          center: .top,
          startRadius: 0,
          endRadius: 300
        )
      }
    }
    .ignoresSafeArea()
    .accessibilityHidden(true)
  }
}
