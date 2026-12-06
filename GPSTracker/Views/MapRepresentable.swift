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

/// 自绘车标（箭头 + 光晕）
final class VehicleAnnotation: NSObject, MKAnnotation {
    dynamic var coordinate: CLLocationCoordinate2D
    init(_ c: CLLocationCoordinate2D) {
        coordinate = c
        super.init()
    }
}

/// 深色、干净的街道级地图（MKMapView）。
/// 关闭 POI 干扰、限制缩放范围、车标跟随车头，并给一个自绘蓝色箭头。
struct MapRepresentable: UIViewRepresentable {

    var command: MapCommand
    var speedKmh: Double = 0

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
        map.overrideUserInterfaceStyle = .dark          // 深色底图，跟 App 一个色调

        if #available(iOS 16.0, *) {
            let cfg = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
            cfg.pointOfInterestFilter = MKPointOfInterestFilter(including: [
                .cafe, .restaurant, .gasStation, .parking, .publicTransport,
                .hotel, .store, .pharmacy, .hospital
            ])
            map.preferredConfiguration = cfg
        } else {
            map.mapType = .standard
            map.pointOfInterestFilter = MKPointOfInterestFilter(including: [
                .cafe, .restaurant, .gasStation, .parking, .publicTransport
            ])
        }

        // 只允许街道级 ↔ 城市级，避免误缩到洲际/世界视野
        map.setCameraZoomRange(
            MKMapView.CameraZoomRange(minCenterCoordinateDistance: 80,
                                      maxCenterCoordinateDistance: 24000),
            animated: false)

        map.setRegion(MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 36.06, longitude: 113.83),
                                         latitudinalMeters: 1200, longitudinalMeters: 1200),
                      animated: false)
        context.coordinator.attach(map)
        Diagnostics.shared.write("map: makeUIView done")
        return map
    }

    func updateUIView(_ uiView: MKMapView, context: Context) {
        let c = context.coordinator
        c.setSpeed(speedKmh, on: uiView)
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
        private var vehicle: VehicleAnnotation?
        private var speed: Double = 0
        private var lastRotation: CGFloat = 0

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

        /// 街道级：约 350m 视野，跟车头
        private func zoomToStreet(_ map: MKMapView, _ c: CLLocationCoordinate2D) {
            if !didZoomOnce { Diagnostics.shared.write("map: 首个定位，进街道级") }
            didZoomOnce = true
            map.setRegion(MKCoordinateRegion(center: c, latitudinalMeters: 350, longitudinalMeters: 350),
                          animated: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.30) {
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

        /// 静止时正北朝上，跑起来再跟车头 —— 避免停车时图随罗盘抖
        func setSpeed(_ kmh: Double, on map: MKMapView) {
            speed = kmh
            guard map.userTrackingMode != .none else { return }
            let want: MKUserTrackingMode = kmh > 8 ? .followWithHeading : .follow
            if map.userTrackingMode != want {
                map.setUserTrackingMode(want, animated: true)
            }
        }

        // MARK: 车标

        private func syncVehicle(_ map: MKMapView, _ loc: CLLocation) {
            let c = loc.coordinate
            if let v = vehicle {
                v.coordinate = c
            } else {
                let v = VehicleAnnotation(c)
                vehicle = v
                map.addAnnotation(v)
            }
            rotateVehicle(map, loc)
        }

        private func rotateVehicle(_ map: MKMapView, _ loc: CLLocation) {
            guard let v = vehicle,
                  let view = map.view(for: v) as? MKAnnotationView else { return }
            // 跟车头模式下箭头朝屏幕上方；正北朝上时按方位角旋转
            var deg: CGFloat = 0
            if map.userTrackingMode != .followWithHeading, loc.course >= 0 {
                deg = CGFloat(loc.course) - map.camera.heading
            }
            let rad = deg * .pi / 180
            if abs(rad - lastRotation) > 0.01 {
                lastRotation = rad
                view.transform = CGAffineTransform(rotationAngle: rad)
            }
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if annotation is MKUserLocation {
                // 用一个空视图顶掉系统蓝点（车标自己画）
                let id = "userHidden"
                let v = mapView.dequeueReusableAnnotationView(withIdentifier: id)
                    ?? MKAnnotationView(annotation: annotation, reuseIdentifier: id)
                v.annotation = annotation
                v.image = nil
                v.canShowCallout = false
                v.isEnabled = false
                return v
            }
            if let v = annotation as? VehicleAnnotation {
                let id = "vehicle"
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: id)
                    ?? MKAnnotationView(annotation: v, reuseIdentifier: id)
                view.annotation = v
                view.image = Coordinator.puck(size: 44)
                view.canShowCallout = false
                view.isEnabled = false
                view.displayPriority = .required
                view.centerOffset = .zero
                return view
            }
            return nil
        }

        private static var puckCache: UIImage?
        static func puck(size: CGFloat) -> UIImage {
            if let c = puckCache { return c }
            let img = UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { ctx in
                let c = ctx.cgContext
                let cx = size / 2, cy = size / 2
                // 光晕
                c.setFillColor(UIColor.black.withAlphaComponent(0.30).cgColor)
                c.fillEllipse(in: CGRect(x: cx - size * 0.30, y: cy - size * 0.30,
                                         width: size * 0.60, height: size * 0.60))
                // 箭头
                let p = UIBezierPath()
                p.move(to: CGPoint(x: cx, y: cy - size * 0.30))
                p.addLine(to: CGPoint(x: cx + size * 0.24, y: cy + size * 0.28))
                p.addLine(to: CGPoint(x: cx, y: cy + size * 0.15))
                p.addLine(to: CGPoint(x: cx - size * 0.24, y: cy + size * 0.28))
                p.close()
                UIColor(red: 0.17, green: 0.48, blue: 0.96, alpha: 1).setFill()
                p.fill()
                UIColor.white.setStroke()
                p.lineWidth = size * 0.050
                p.stroke()
            }
            puckCache = img
            return img
        }

        // MARK: delegate

        func mapView(_ mapView: MKMapView, didUpdate userLocation: MKUserLocation) {
            guard let loc = userLocation.location, let c = validCoordinate(loc) else { return }
            if !didZoomOnce { zoomToStreet(mapView, c) }
            syncVehicle(mapView, loc)

            // 手动拖远后，跑动中自动回到跟随（600m 以外）
            if mapView.userTrackingMode == .none, speed > 6 {
                let d = CLLocation(latitude: mapView.centerCoordinate.latitude,
                                   longitude: mapView.centerCoordinate.longitude)
                    .distance(from: loc)
                if d > 600 { mapView.setUserTrackingMode(.followWithHeading, animated: true) }
            }
        }

        func mapView(_ mapView: MKMapView, didChange mode: MKUserTrackingMode, animated: Bool) {
            if mode == .none, !didZoomOnce, let c = validCoordinate(mapView.userLocation.location) {
                zoomToStreet(mapView, c)
            }
            lastRotation = -999      // 强制刷新箭头角度
            if let loc = mapView.userLocation.location { rotateVehicle(mapView, loc) }
        }

        func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) {
            if let loc = mapView.userLocation.location, loc.horizontalAccuracy >= 0 {
                rotateVehicle(mapView, loc)
            }
        }

        func mapView(_ mapView: MKMapView, didFailToLocateUserWithError error: Error) {
            // 保持当前视野，别跳回世界地图
        }
    }
}
