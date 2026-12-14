import Foundation
import MapKit
import SwiftUI
import TravelKit

/* ============================================================
 * TripRouteSheet —— 行程规划的地图（MapKit）
 *
 * 网页版用的是高德瓦片 + 驾车路径规划（`/api/drive`）。iOS 侧不复制那条链路：
 *   · 高德/腾讯/百度的瓦片都要 key，塞进 App 就得跟着包发出去；
 *   · 驾车路径是联网接口，境外基本没有数据 —— 而这正是最需要看地图的时候。
 * 所以这里用系统地图 + **点与点之间的直线**，并在界面上直说「直线示意」。
 * 想要真实驾车路线的，后面接 MKDirections 是渐进增强，不影响现在能用。
 *
 * 坐标来源是网页版从高德 POI 拿到的 GCJ-02。在国内，MapKit 的底图与坐标
 * 也是 GCJ-02 口径，钉点不会偏；出了境网页版拿到的就是 WGS-84 一类的值，
 * 同样对得上。这一点没做坐标转换，是对的。
 * ============================================================ */

struct TripRouteSheet: View {
  let tripName: String
  /// 按天分好组的地点（含「待规划」）
  let groups: [SpotGroup]

  @Environment(\.dismiss) private var dismiss
  @State private var camera: MapCameraPosition = .automatic

  var body: some View {
    NavigationStack {
      Group {
        if stops.isEmpty {
          emptyState
        } else {
          map
        }
      }
      .navigationTitle(tripName.isEmpty ? "路线" : tripName)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("完成") { dismiss() }
        }
      }
    }
  }

  /* ---------- 地图 ---------- */

  private var map: some View {
    Map(position: $camera) {
      /* 每天一条折线：一天一段，颜色区分，不连成一条「跨天」的假路线。
         少于两个点的天画不出线（一个点没有段），只留在图例里。 */
      ForEach(dayPaths.filter { $0.coordinates.count > 1 }) { path in
        MapPolyline(coordinates: path.coordinates)
          .stroke(path.color, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
      }

      ForEach(stops) { stop in
        Annotation("\(stop.dayLabel) 第 \(stop.number) 站 · \(stop.name)",
                   coordinate: stop.coordinate) {
          ZStack {
            Circle()
              .fill(dayColor(stop.day))
              .frame(width: 26, height: 26)
            Text("\(stop.number)")
              .font(.system(size: 12, weight: .bold, design: .rounded))
              .foregroundStyle(.white)
          }
          .overlay(Circle().stroke(.white, lineWidth: 2))
          .shadow(radius: 2, y: 1)
        }
      }
    }
    .mapStyle(.standard(elevation: .flat))
    .safeAreaInset(edge: .bottom) { legend }
    .task { fit() }
  }

  private var emptyState: some View {
    VStack(spacing: 10) {
      Image(systemName: "map")
        .font(.system(size: 30))
        .foregroundStyle(Theme.faint)
      Text("还没有可定位的地点")
        .font(Theme.Font.headline)
        .foregroundStyle(Theme.ink)
      Text("在「规划」里给地点填上纬度经度，这里就会画出路线")
        .font(Theme.Font.caption)
        .foregroundStyle(Theme.muted)
        .multilineTextAlignment(.center)
    }
    .padding(28)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Theme.canvas)
  }

  /* ---------- 图例 ---------- */

  private var legend: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 10) {
        Text("\(stops.count) 个点")
          .font(Theme.Font.caption.weight(.semibold))
          .foregroundStyle(Theme.ink)

        if totalKm > 0 {
          Text("直线合计 \(String(format: "%.1f", totalKm)) km")
            .font(Theme.Font.tiny)
            .foregroundStyle(Theme.muted)
        }
        Spacer()
        Text("直线示意，非驾车路径")
          .font(Theme.Font.tiny)
          .foregroundStyle(Theme.faint)
      }

      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 8) {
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
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 10)
    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 16, style: .continuous)
        .strokeBorder(Theme.line, lineWidth: 0.8)
    )
    .padding(.horizontal, Theme.Space.page)
    .padding(.bottom, 8)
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

  private var dayPaths: [RouteDayPath] {
    groups.map { group in
      let points = stops.filter { $0.day == group.day }.map(\.coordinate)
      /* 一个点画不出线，但它在图例里仍需出现（否则用户会以为那天没安排） */
      return RouteDayPath(
        day: group.day,
        label: group.day == SpotPlan.unplanned ? "待规划" : "第 \(group.day) 天",
        coordinates: points,
        color: dayColor(group.day)
      )
    }
  }

  private var totalKm: Double {
    var meters = 0.0
    for path in dayPaths where path.coordinates.count > 1 {
      for i in 1..<path.coordinates.count {
        let a = CLLocation(latitude: path.coordinates[i - 1].latitude,
                           longitude: path.coordinates[i - 1].longitude)
        let b = CLLocation(latitude: path.coordinates[i].latitude,
                           longitude: path.coordinates[i].longitude)
        meters += a.distance(from: b)
      }
    }
    return meters / 1000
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
    let span = MKCoordinateSpan(
      latitudeDelta: max(0.02, (maxLat - minLat) * 1.5),
      longitudeDelta: max(0.02, (maxLng - minLng) * 1.5)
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

private struct RouteDayPath: Identifiable {
  let day: Int
  let label: String
  let coordinates: [CLLocationCoordinate2D]
  let color: Color

  var id: Int { day }
}

/// 每天一个颜色，取自网页版 `DAY_C`（那一族蓝-青-靛）；
/// 「待规划」用橙色，跟 App 里其它「还没弄完」的状态同色。
private func dayColor(_ day: Int) -> Color {
  if day == SpotPlan.unplanned { return Theme.orange }
  let palette = ["#2f7fed", "#14b8a6", "#6366f1", "#0ea5e9",
                 "#8b5cf6", "#0891b2", "#7c93f0", "#2dd4bf"]
  let index = ((day - 1) % palette.count + palette.count) % palette.count
  return Color(hexString: palette[index])
}
