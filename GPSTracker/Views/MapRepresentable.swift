import SwiftUI
import MapKit
import CoreLocation

/// 系统地图（MKMapView）：原生蓝点 + 街道级跟随，不依赖任何破解 SDK。
///
/// 关键点：`setUserTrackingMode(.follow)` 在地图还没拿到定位时是**无效的**
/// （地图会停在默认的洲际视野，正是"地图停在世界地图"的原因）。
/// 所以这里用 delegate 等第一帧有效定位到达后，手动把 region 压到街道级，再开跟随。
struct MapRepresentable: UIViewRepresentable {

    var recenterTick: Int

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView(frame: .zero)
        map.delegate = context.coordinator
        map.showsUserLocation = true
        map.showsCompass = false
        map.showsScale = false
        map.showsBuildings = true
        map.showsTraffic = false
        map.isRotateEnabled = true
        map.isPitchEnabled = true
        map.pointOfInterestFilter = .includingAll
        map.mapType = .standard
        // 先给一个省会级视野，避免出现"整张亚洲地图"
        map.setRegion(MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 36.06, longitude: 113.83),
                                         latitudinalMeters: 4000,
                                         longitudinalMeters: 4000),
                      animated: false)
        context.coordinator.attach(map)
        return map
    }

    func updateUIView(_ uiView: MKMapView, context: Context) {
        if context.coordinator.lastTick != recenterTick {
            context.coordinator.lastTick = recenterTick
            context.coordinator.recenter(uiView)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, MKMapViewDelegate {

        var lastTick = 0
        private weak var map: MKMapView?
        private var didZoomOnce = false

        func attach(_ map: MKMapView) {
            self.map = map
            // 已有定位（比如刚从别的页切回来）就立刻处理
            if let c = validCoordinate(map.userLocation.location) {
                zoom(map, to: c)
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
        private func zoom(_ map: MKMapView, to c: CLLocationCoordinate2D) {
            didZoomOnce = true
            map.setRegion(MKCoordinateRegion(center: c, latitudinalMeters: 600, longitudinalMeters: 600),
                          animated: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                map.setUserTrackingMode(.followWithHeading, animated: true)
            }
        }

        func recenter(_ map: MKMapView) {
            guard let c = validCoordinate(map.userLocation.location) else { return }
            zoom(map, to: c)
        }

        // MARK: - MKMapViewDelegate

        func mapView(_ mapView: MKMapView, didUpdate userLocation: MKUserLocation) {
            guard !didZoomOnce, let c = validCoordinate(userLocation.location) else { return }
            zoom(mapView, to: c)
        }

        func mapView(_ mapView: MKMapView, didChange mode: MKUserTrackingMode, animated: Bool) {
            // 用户手动拖动地图会把跟随模式置为 .none，这里不强行抢回来，
            // 只在从未定位成功过时补一次。
            if mode == .none, !didZoomOnce, let c = validCoordinate(mapView.userLocation.location) {
                zoom(mapView, to: c)
            }
        }

        func mapView(_ mapView: MKMapView, didFailToLocateUserWithError error: Error) {
            // 定位失败时保持当前视野，避免地图跳回洲际
        }
    }
}
