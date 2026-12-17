import SwiftUI
import UIKit
import ImageIO

/* ============================================================
 * 远程封面：ImageCache（actor）+ CachedCoverImage
 *
 * 为什么不用 AsyncImage：
 *   · 列表里滚出屏幕再滚回来，AsyncImage 会重新下载、重新解码；
 *   · 原图直接进内存，长列表容易顶到 jetsam。
 * 这里做两件事：
 *   1. 内存 NSCache（按像素字节计费）+ 磁盘 URLCache；
 *   2. ImageIO 降采样到 maxPixel（默认 1200），解码在 actor 上，不占主线程。
 * ============================================================ */

actor ImageCache {
  static let shared = ImageCache()

  private let memory = NSCache<NSString, UIImage>()
  private let session: URLSession

  private init() {
    memory.countLimit = 80
    memory.totalCostLimit = 48 * 1024 * 1024

    let config = URLSessionConfiguration.default
    config.urlCache = URLCache(
      memoryCapacity: 16 * 1024 * 1024,
      diskCapacity: 128 * 1024 * 1024,
      directory: nil
    )
    config.requestCachePolicy = .returnCacheDataElseLoad
    session = URLSession(configuration: config)
  }

  /// 取图：内存命中直接返回；否则下载 + 降采样后入内存
  func image(for url: URL, maxPixel: CGFloat = 1200) async -> UIImage? {
    let key = url.absoluteString as NSString
    if let cached = memory.object(forKey: key) { return cached }

    do {
      let (data, _) = try await session.data(from: url)
      guard let decoded = Self.downsample(data: data, maxPixel: maxPixel) else { return nil }
      memory.setObject(decoded, forKey: key, cost: Self.cost(of: decoded))
      return decoded
    } catch {
      return nil
    }
  }

  /// 同步预热（已有缓存时返回 true），留给以后列表预取用
  func cached(for url: URL) -> Bool {
    memory.object(forKey: url.absoluteString as NSString) != nil
  }

  private static func downsample(data: Data, maxPixel: CGFloat) -> UIImage? {
    let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
    guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions as CFDictionary) else {
      return nil
    }
    let thumbOptions: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceShouldCacheImmediately: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: Int(maxPixel)
    ]
    guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary) else {
      return nil
    }
    return UIImage(cgImage: cgImage)
  }

  private static func cost(of image: UIImage) -> Int {
    let pixels = image.size.width * image.size.height * image.scale * image.scale
    return Int(max(pixels, 1) * 4)
  }
}

/// 带缓存的远程封面图：先显示兜底渐变，图到了再淡入
struct CachedCoverImage: View {
  let url: URL
  var maxPixel: CGFloat = 1200

  @State private var image: UIImage?

  var body: some View {
    Group {
      if let image {
        Image(uiImage: image)
          .resizable()
          .scaledToFill()
          .transition(.opacity)
      } else {
        Color.clear
      }
    }
    .animation(Theme.Motion.fade, value: image != nil)
    .task(id: url) {
      image = await ImageCache.shared.image(for: url, maxPixel: maxPixel)
    }
  }
}
