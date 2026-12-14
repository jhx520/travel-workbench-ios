import CoreLocation
import Foundation
import MapKit
import Observation

/* ============================================================
 * DrivingRoutes —— 驾车路径（MKDirections）
 *
 * 网页版调高德 `/api/drive` 拿贴着道路走的 polyline + 里程 + 耗时。
 * iOS 侧用系统同一件事：MKDirections 逐段算，结果只用于画线，
 * **失败一律退回直线**，不弹错误 —— 在境外或没网时，直线至少还指得出方向。
 *
 * 三个必须处理的东西：
 *   1. 限速：Apple 对 MKDirections 有速率上限，超了回 `loadingThrottled`。
 *      所以逐段串行 + 每段之间让 120ms，并且整体封顶（`maxLegs`）。
 *      超限后剩下的段直接按直线画，并停止继续请求。
 *   2. 太短的段不请求：同一条街上的两个点，算出来的路线还不如直线清楚。
 *   3. 结果按「段」缓存：坐标没变就不重算，切来切去不会翻倍打接口。
 * ============================================================ */

@MainActor
@Observable
final class DrivingRoutes {

  struct Leg: Identifiable {
    let id: String
    let day: Int
    let from: CLLocationCoordinate2D
    let to: CLLocationCoordinate2D
  }

  struct Path: Identifiable {
    let id: String
    let day: Int
    let coordinates: [CLLocationCoordinate2D]
    let meters: Double
    let seconds: Double
  }

  private enum RouteError: Error {
    case noRoute
  }

  /// 一次最多算这么多段：再多就是在拿用户的电和 Apple 的额度开玩笑
  static let maxLegs = 30
  /// 两段之间让一下，别把自己撞进 rate limit。
  /// 120ms 太乐观了（一分钟五百次），按半秒级走：一段一秒不到，结果是一段段
  /// 画上来的，用户看到的是「线在长出来」，不是干等。
  private static let pacing: UInt64 = 350_000_000
  /// 近到这个程度的两点不值得走一次路径规划
  private static let minLegMeters: CLLocationDistance = 30

  private(set) var paths: [String: Path] = [:]
  private(set) var loading = false
  /// 给界面的一句话：正在算 / 已用驾车路径 / 哪几段退回了直线
  private(set) var note = ""

  private var job: Task<Void, Never>?
  private var fingerprint = ""

  /* ---------- 入口 ---------- */

  func load(_ legs: [Leg]) {
    let key = legs.map { leg in
      "\(leg.id)|\(Self.key(leg.from))-\(Self.key(leg.to))"
    }.joined(separator: ";")

    /* 坐标没变就别重算：这一页每次 onAppear 都会走到这里 */
    if key == fingerprint {
      return
    }
    fingerprint = key
    job?.cancel()
    paths = [:]

    guard !legs.isEmpty else {
      loading = false
      note = ""
      return
    }

    loading = true
    note = "正在按 Apple 地图计算驾车路径…"

    let capped = Array(legs.prefix(Self.maxLegs))
    let overflow = legs.count - capped.count

    job = Task { [weak self] in
      guard let self else { return }
      var failed = 0
      var throttled = false

      for leg in capped {
        if Task.isCancelled { return }

        if throttled {
          failed += 1
          continue
        }

        if Self.isTooShort(leg) {
          failed += 1
          continue
        }

        do {
          let path = try await Self.drivingPath(leg)
          if Task.isCancelled { return }
          self.paths[leg.id] = path
        } catch {
          if Task.isCancelled { return }
          failed += 1
          if let mk = error as? MKError, mk.code == .loadingThrottled {
            throttled = true
          }
        }

        try? await Task.sleep(nanoseconds: Self.pacing)
      }

      if Task.isCancelled { return }
      self.loading = false

      var parts: [String] = []
      if failed == 0 && overflow == 0 {
        parts.append("驾车路径 · Apple 地图")
      } else {
        parts.append("部分路段用直线代替")
        if throttled { parts.append("已触发地图接口限速") }
        if overflow > 0 { parts.append("另有 \(overflow) 段未计算") }
      }
      self.note = parts.joined(separator: " · ")
    }
  }

  func cancel() {
    job?.cancel()
    job = nil
    /* 算到一半被关掉：把指纹作废，否则下次打开会「命中缓存」直接返回，
       地图上就停在一半虚线一半实线、还写着「正在计算」的状态里。
       已经算完的情况保留指纹与结果，重开这一页零请求。 */
    if loading {
      fingerprint = ""
      note = ""
    }
    loading = false
  }

  /* ---------- 单段 ---------- */

  private static func drivingPath(_ leg: Leg) async throws -> Path {
    let request = MKDirections.Request()
    request.source = MKMapItem(placemark: MKPlacemark(coordinate: leg.from))
    request.destination = MKMapItem(placemark: MKPlacemark(coordinate: leg.to))
    request.transportType = .automobile
    request.requestsAlternateRoutes = false

    let response = try await MKDirections(request: request).calculate()
    guard let route = response.routes.first else { throw RouteError.noRoute }

    return Path(
      id: leg.id,
      day: leg.day,
      coordinates: route.polyline.coordinates,
      meters: route.distance,
      seconds: route.expectedTravelTime
    )
  }

  private static func isTooShort(_ leg: Leg) -> Bool {
    let a = CLLocation(latitude: leg.from.latitude, longitude: leg.from.longitude)
    let b = CLLocation(latitude: leg.to.latitude, longitude: leg.to.longitude)
    return a.distance(from: b) < minLegMeters
  }

  private static func key(_ c: CLLocationCoordinate2D) -> String {
    String(format: "%.5f,%.5f", c.latitude, c.longitude)
  }
}

extension MKPolyline {
  /// MapKit 只给 `getCoordinates`，转成数组画图方便些
  var coordinates: [CLLocationCoordinate2D] {
    guard pointCount > 0 else { return [] }
    var out = [CLLocationCoordinate2D](
      repeating: kCLLocationCoordinate2DInvalid,
      count: pointCount
    )
    getCoordinates(&out, range: NSRange(location: 0, length: pointCount))
    return out
  }
}
