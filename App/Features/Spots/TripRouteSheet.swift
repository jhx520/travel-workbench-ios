import Foundation
import MapKit
import SwiftUI
import TravelKit

/* ============================================================
 * 路线地图（MapKit + MKDirections）
 *
 * 网页版用的是高德瓦片 + 驾车路径规划（`/api/drive`）。iOS 侧分两层：
 *   1. 底图用系统地图。高德/腾讯/百度的瓦片都要 key，塞进 App 就得跟着包发出去。
 *   2. 路径优先用 MKDirections 算真实驾车路线（`DrivingRoutes`）；
 *      算不出来（境外无数据、没网、被限速、两点太近）就退回两点之间的直线。
 *      界面必须让人一眼看出哪一段是估的 —— 所以直线画成虚线。
 *
 * 坐标来源是网页版从高德 POI 拿到的 GCJ-02。在国内，MapKit 的底图与坐标
 * 也是 GCJ-02 口径，钉点不会偏；出了境网页版拿到的就是 WGS-84 一类的值，
 * 同样对得上。这一点没做坐标转换，是对的。
 *
 * 拆成 `TripRouteMap`（纯地图）+ `TripRouteSheet`（外壳）是因为 iPad 上
 * 规划页要把地图常驻在右栏 —— 同一份地图逻辑只能有一处实现。
 * ============================================================ */

/// 画线的两种口径：驾车（能算的段走 MKDirections）／全直线
private enum RouteMode: Hashable {
  case driving
  case straight
}

/* ---------- 外壳：iPhone 上从「规划」弹出来的整页 ---------- */

struct TripRouteSheet: View {
  let tripName: String
  let groups: [SpotGroup]

  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      TripRouteMap(groups: groups)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        .overlay(alignment: .topLeading) {
          GlassIconButton(systemImage: "checkmark", label: "完成路线") {
            dismiss()
          }
          .padding(.leading, 16)
          .padding(.top, 6)
        }
        .interactiveDismissDisabled(true)
        .accessibilityAction(named: "关闭") { dismiss() }
    }
  }
}

/* ---------- 地图本体 ---------- */

struct TripRouteMap: View {
  /// 按天分好组的地点（含「待规划」）
  let groups: [SpotGroup]

  @State private var camera: MapCameraPosition = .automatic
  @State private var mode: RouteMode = .driving
  @State private var router = DrivingRoutes()
  @State private var selectedStop: String?

  var body: some View {
    Group {
      if stops.isEmpty {
        emptyState
      } else {
        map
      }
    }
    /* 地点增删改之后重新取景、重新算路线；
       坐标没变时 DrivingRoutes 自己会命中缓存，不会白打接口 */
    .task(id: signature) {
      guard !stops.isEmpty else { return }
      fit()
      router.load(legs)
    }
    .onDisappear { router.cancel() }
  }

  private var map: some View {
    Map(position: $camera) {
      /* 一段一条线，不按天合并成一条：合并后中间只要有一段退回直线，
         整条线的虚实就无法区分了。颜色按天分，段与段同色衔接看不出接缝。 */
      ForEach(segments) { segment in
        MapPolyline(coordinates: segment.coordinates)
          .stroke(
            segment.color,
            style: StrokeStyle(
              lineWidth: segment.driving ? 4.5 : 3,
              lineCap: .round,
              lineJoin: .round,
              /* 直线是估的，画成虚线；虚实就是「这段准不准」的图例 */
              dash: segment.driving ? [] : [7, 6]
            )
          )
      }

      ForEach(stops) { stop in
        Annotation("", coordinate: stop.coordinate) {
          stopMarker(stop)
        }
      }
    }
    .mapStyle(.standard(elevation: .flat))
    .safeAreaInset(edge: .bottom) { legend }
  }

  /// 站点标记：当天色实心圆 + 白描边 + 序号；选中放大并浮出站名气泡
  private func stopMarker(_ stop: RouteStop) -> some View {
    let active = selectedStop == stop.id
    let diameter: CGFloat = active ? 34 : 28
    return Button {
      selectedStop = active ? nil : stop.id
    } label: {
      VStack(spacing: 4) {
        if active {
          Text(stop.name)
            .font(Theme.Font.caption.weight(.semibold))
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .glassSurface(in: Capsule())
        }
        ZStack {
          Circle()
            .fill(Theme.dayColor(stop.day))
            .frame(width: diameter, height: diameter)
          Text("\(stop.number)")
            .font(.system(size: active ? 14 : 12, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
        }
        .overlay(Circle().stroke(Color.white, lineWidth: 2))
        .shadow(color: .black.opacity(0.25), radius: 4, x: 0, y: 2)
      }
    }
    .buttonStyle(.plain)
    .animation(Theme.Motion.select, value: active)
    .accessibilityLabel("\(stop.dayLabel) 第 \(stop.number) 站 \(stop.name)")
    .accessibilityHint(active ? "轻点收起" : "轻点显示站名")
  }

  private var emptyState: some View {
    ZStack {
      PaperBackdrop()
      EmptyState(
        title: "还没有可定位的地点",
        message: "在「规划」里给地点填上纬度经度，这里就会画出路线",
        actionTitle: nil,
        systemImage: "map"
      )
    }
  }

  /* ---------- 图例 ---------- */

  private var legend: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(alignment: .center, spacing: 10) {
        Text("\(stops.count) 个点")
          .font(Theme.Font.number(.caption, weight: .bold))
          .foregroundStyle(Theme.ink)

        if distanceKm > 0 {
          Text(distanceLabel)
            .font(Theme.Font.tiny)
            .foregroundStyle(Theme.muted)
            .lineLimit(1)
        }

        Spacer(minLength: 8)

        Picker("路径方式", selection: $mode) {
          Text("驾车").tag(RouteMode.driving)
          Text("直线").tag(RouteMode.straight)
        }
        .pickerStyle(.segmented)
        .frame(width: 118)
        .accessibilityLabel("路径方式")
      }

      HStack(spacing: 6) {
        if mode == .driving && router.loading {
          ProgressView()
            .controlSize(.mini)
        }
        Text(noteText)
          .font(Theme.Font.tiny)
          .foregroundStyle(Theme.faint)
          .lineLimit(2)
        Spacer(minLength: 0)
      }

      ScrollView(.horizontal) {
        HStack(spacing: 10) {
          ForEach(dayPaths) { path in
            HStack(spacing: 5) {
              Circle().fill(path.color).frame(width: 8, height: 8)
              Text(path.label)
                .font(Theme.Font.tiny)
                .foregroundStyle(Theme.muted)
            }
          }
        }
      }
      .scrollIndicators(.hidden)
      .accessibilityHidden(true)
    }
    .padding(16)
    .glassSurface(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    .padding(.horizontal, Theme.Space.page)
    .padding(.bottom, 8)
  }

  /// 一句话说清「这些线是什么」。绝不能让虚线被当成真实路线。
  private var noteText: String {
    if mode == .straight {
      return "直线示意，非驾车路径"
    }
    if router.loading {
      return router.note.isEmpty ? "正在按 Apple 地图计算驾车路径…" : router.note
    }
    if router.paths.isEmpty {
      return router.note.isEmpty
        ? "直线示意（未能算出驾车路径）"
        : "直线示意（\(router.note)）"
    }
    return router.note.isEmpty ? "驾车路径 · Apple 地图" : router.note
  }

  /* ---------- 派生 ---------- */

  /// 站点：只保留有坐标的；序号仍按当天规划顺序取，
  /// 这样地图上的「3」和列表里的第 3 行对得上（中间的空号是待定位的点）
  private var stops: [RouteStop] {
    var out: [RouteStop] = []
    for group in groups {
      for (index, spot) in group.spots.enumerated() {
        guard spot.located, let lat = spot.lat, let lng = spot.lng else { continue }
        out.append(RouteStop(
          id: spot.id,
          number: index + 1,
          day: group.day,
          name: spot.name,
          coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lng)
        ))
      }
    }
    return out
  }

  /// 相邻两站算一段。跨天不连 —— 一天结束到第二天的第一站之间不存在「驾车」这件事。
  private var legs: [DrivingRoutes.Leg] {
    var out: [DrivingRoutes.Leg] = []
    let byDay = Dictionary(grouping: stops, by: \.day)
    /* 用 groups 的顺序而不是字典顺序，段 id 才稳定（id 变了缓存就失效） */
    for group in groups {
      let points = (byDay[group.day] ?? []).map(\.coordinate)
      guard points.count > 1 else { continue }
      for i in 1..<points.count {
        out.append(DrivingRoutes.Leg(
          id: "\(group.day)-\(i - 1)-\(i)",
          day: group.day,
          from: points[i - 1],
          to: points[i]
        ))
      }
    }
    return out
  }

  private var segments: [RouteSegment] {
    legs.map { leg in
      let path = mode == .driving ? router.paths[leg.id] : nil
      return RouteSegment(
        id: leg.id,
        day: leg.day,
        coordinates: (path?.coordinates.count ?? 0) > 1
          ? (path?.coordinates ?? [])
          : [leg.from, leg.to],
        driving: path != nil,
        color: Theme.dayColor(leg.day)
      )
    }
  }

  private var dayPaths: [RouteDayPath] {
    groups.map { group in
      let points = stops.filter { $0.day == group.day }.map(\.coordinate)
      /* 一个点画不出线，但它在图例里仍需出现（否则用户会以为那天没安排） */
      return RouteDayPath(
        day: group.day,
        label: group.day == SpotPlan.unplanned ? "待规划" : "第 \(group.day) 天",
        coordinates: points,
        color: Theme.dayColor(group.day)
      )
    }
  }

  /// 走驾车路径的段用路线里程（比直线长，但那是真实要开的距离），
  /// 退回直线的段用直线距离。混着算至少不会少报。
  private var distanceKm: Double {
    var meters = 0.0
    for leg in legs {
      if mode == .driving, let path = router.paths[leg.id] {
        meters += path.meters
      } else {
        meters += straightMeters(leg)
      }
    }
    return meters / 1000
  }

  private var drivingSeconds: Double {
    var seconds = 0.0
    var driving = false
    for leg in legs {
      guard mode == .driving, let path = router.paths[leg.id] else { continue }
      seconds += path.seconds
      driving = true
    }
    /* 一段都没算出来时不显示「0 分钟」那种假数 */
    return driving ? seconds : 0
  }

  private var distanceLabel: String {
    let km = String(format: "%.1f", distanceKm)
    if drivingSeconds > 0 {
      let minutes = max(1, Int((drivingSeconds / 60).rounded()))
      return "驾车 \(km) km · 约 \(minutes) 分钟"
    }
    return mode == .driving ? "合计 \(km) km" : "直线合计 \(km) km"
  }

  /// 地点变了就得重算：`.task(id:)` 认这个签名
  private var signature: String {
    stops.map { stop in
      "\(stop.id)@\(String(format: "%.5f", stop.coordinate.latitude)),"
        + "\(String(format: "%.5f", stop.coordinate.longitude))"
    }.joined(separator: ";")
  }

  private func straightMeters(_ leg: DrivingRoutes.Leg) -> Double {
    let a = CLLocation(latitude: leg.from.latitude, longitude: leg.from.longitude)
    let b = CLLocation(latitude: leg.to.latitude, longitude: leg.to.longitude)
    return a.distance(from: b)
  }

  /// 把相机框到所有点上；只有一个点时给一个够小的 span，否则会缩到整个半球
  private func fit() {
    let points = stops.map(\.coordinate)
    guard let first = points.first else { return }
    var minLat = first.latitude, maxLat = first.latitude
    var minLng = first.longitude, maxLng = first.longitude
    for p in points {
      minLat = min(minLat, p.latitude); maxLat = max(maxLat, p.latitude)
      minLng = min(minLng, p.longitude); maxLng = max(maxLng, p.longitude)
    }
    let center = CLLocationCoordinate2D(
      latitude: (minLat + maxLat) / 2,
      longitude: (minLng + maxLng) / 2
    )
    /* 驾车路线会绕出点集的多边形之外，span 多留一点边，免得绕路的那截贴边被切掉 */
    let span = MKCoordinateSpan(
      latitudeDelta: max(0.02, (maxLat - minLat) * 1.8),
      longitudeDelta: max(0.02, (maxLng - minLng) * 1.8)
    )
    camera = .region(MKCoordinateRegion(center: center, span: span))
  }
}

/* ---------- 中间结构 ---------- */

private struct RouteStop: Identifiable {
  let id: String
  let number: Int
  let day: Int
  let name: String
  let coordinate: CLLocationCoordinate2D

  var dayLabel: String { day == SpotPlan.unplanned ? "待规划" : "第 \(day) 天" }
}

private struct RouteSegment: Identifiable {
  let id: String
  let day: Int
  let coordinates: [CLLocationCoordinate2D]
  let driving: Bool
  let color: Color
}

private struct RouteDayPath: Identifiable {
  let day: Int
  let label: String
  let coordinates: [CLLocationCoordinate2D]
  let color: Color

  var id: Int { day }
}
