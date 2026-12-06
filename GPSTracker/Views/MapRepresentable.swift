import SwiftUI
import MapKit
import CoreLocation

/// 地图命令（缩放 / 回中），由上层控制
enum MapAction: Equatable {
    case none, recenter, zoomIn, zoomOut
}

struct MapCommand: Equatable {
    var tick: Int = 0
    var action: MapAction = .none

    static func make(_ action: MapAction, tick: Int) -> MapCommand {
        MapCommand(tick: tick, action: action)
    }
}

/// 系统地图（MKMapView）：原生蓝点 + 街道级跟随，不依赖任何破解 SDK。
///
/// 关键点：`setUserTrackingMode(.follow)` 在地图还没拿到定位时是**无效的**
/// 所以这里用 delegate 等第一帧有效定位到达后，手动把 region 压到街道级，再开跟随。
/// 之后用户的捏合缩放、拖动、旋转一律不抢回来（点"回中"按钮才会复位）。
struct MapRepresentable: UIViewRepresentable {

    var command: MapCommand

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView(frame: .zero)
        map.delegate = context.coordinator
        map.showsUserLocation = true
        map.showsCompass = false
        map.showsScale = false
        map.showsBuildings = true
        map.showsTraffic = false
        map.isZoomEnabled = true
        map.isScrollEnabled = true
        map.isRotateEnabled = true
        map.isPitchEnabled = false
        map.pointOfInterestFilter = .includingAll
        map.mapType = .standard
        map.setRegion(MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 36.06, longitude: 113.83),
                                         latitudinalMeters: 4000,
                                         longitudinalMeters: 4000),
                      animated: false)
        context.coordinator.attach(map)
        return map
    }

    func updateUIView(_ uiView: MKMapView, context: Context) {
        let c = context.coordinator
        guard c.lastTick != command.tick else { return }
        c.lastTick = command.tick
        switch command.action {
        case .recenter: c.recenter(uiView)
        case .zoomIn:   c.zoom(uiView, factor: 0.55)
        case .zoomOut:  c.zoom(uiView, factor: 1.9)
        case .none:     break
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, MKMapViewDelegate {

        var lastTick = 0
        private weak var map: MKMapView?
        private var didZoomOnce = false

        func attach(_ map: MKMapView) {
            self.map = map
            if let c = validCoordinate(map.userLocation.location) {
                zoomToStreet(map, c)
            }
        }

        private func validCoordinate(_ loc: CLLocation?) -> CLLocationCoordinate2D? {
            guard let loc = loc else { return nil }
            let c = loc.coordinate
            guard CLLocationCoordinate2DIsValid(c),
                  abs(c.latitude) > 0.0001, abs(c.longitude) > 0.0001,
                  loc.horizontalAccuracy >= 0, loc.horizontalAccuracy < 500 else { return nil }
            return c
        }

        /// 压到街道级并开启跟随
        private func zoomToStreet(_ map: MKMapView, _ c: CLLocationCoordinate2D) {
            didZoomOnce = true
            map.setRegion(MKCoordinateRegion(center: c, latitudinalMeters: 600, longitudinalMeters: 600),
                          animated: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                map.setUserTrackingMode(.followWithHeading, animated: true)
            }
        }

        func recenter(_ map: MKMapView) {
            guard let c = validCoordinate(map.userLocation.location) else { return }
            zoomToStreet(map, c)
        }

        /// 以当前中心缩放（保持用户手动缩放后的位置）
        func zoom(_ map: MKMapView, factor: Double) {
            var region = map.region
            region.span.latitudeDelta = min(max(region.span.latitudeDelta * factor, 0.0008), 40)
            region.span.longitudeDelta = min(max(region.span.longitudeDelta * factor, 0.0008), 40)
            map.setRegion(region, animated: true)
        }

        func mapView(_ mapView: MKMapView, didUpdate userLocation: MKUserLocation) {
            guard !didZoomOnce, let c = validCoordinate(userLocation.location) else { return }
            zoomToStreet(mapView, c)
        }

        func mapView(_ mapView: MKMapView, didChange mode: MKUserTrackingMode, animated: Bool) {
            if mode == .none, !didZoomOnce, let c = validCoordinate(mapView.userLocation.location) {
                zoomToStreet(mapView, c)
            }
        }

        func mapView(_ mapView: MKMapView, didFailToLocateUserWithError error: Error) {
            // 定位失败时保持当前视野，避免地图跳回洲际
        }
    }
}
