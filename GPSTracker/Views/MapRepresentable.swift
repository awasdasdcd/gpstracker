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
/// 视角按车道级导航的构图：俯角 55°、车头朝上、车标压在屏幕下部三分之一。
struct MapRepresentable: UIViewRepresentable {

    var command: MapCommand
    var speedKmh: Double = 0

    /// 镜头俯角（度）。车道级导航一般在 50~60°。
    static let pitchDeg: CGFloat = 55
    /// 默认视距（米）：约等于地面 200m 的视野
    static let defaultDistance: CLLocationDistance = 240
    /// 车在画面里的位置：镜头中心沿车头前移该比例视距，值越大车越靠下
    static let carOffsetFraction: Double = 0.30
    /// 转向平滑：单次镜头朝向最多变化这么多度，避免过弯时镜头猛甩
    static let maxHeadingStep: Double = 12
    /// 低于该速度不更新镜头朝向，避免静止时 GPS 方位噪声导致抖动
    static let headingMinSpeed: Double = 4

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
        map.isRotateEnabled = false        // 镜头朝向由车头决定，不允许手转
        map.isPitchEnabled = false         // 俯角锁定，避免双指误改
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
            MKMapView.CameraZoomRange(minCenterCoordinateDistance: 60,
                                      maxCenterCoordinateDistance: 24000),
            animated: false)

        // 还没定位时也先摆成车道级视角，别一进来是天顶视角
        let start = CLLocationCoordinate2D(latitude: 36.06, longitude: 113.83)
        map.setCamera(MKMapCamera(lookingAtCenter: start,
                                  fromDistance: Self.defaultDistance,
                                  pitch: Self.pitchDeg,
                                  heading: 0),
                      animated: false)

        context.coordinator.attach(map)
        Diagnostics.shared.write("map: makeUIView done (pitch \(Int(Self.pitchDeg))°)")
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

        /// 镜头状态
        private var cameraDistance: CLLocationDistance = 240
        private var lastHeading: CLLocationDirection = 0
        /// 用户手动操作后，暂停自动跟随到这个时间点，避免被立刻拽回去
        private var pauseUntil: Date?

        func attach(_ map: MKMapView) {
            self.map = map
            if let c = validCoordinate(map.userLocation.location) {
                firstFix(map, c)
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

        private func firstFix(_ map: MKMapView, _ c: CLLocationCoordinate2D) {
            if !didZoomOnce { Diagnostics.shared.write("map: 首个定位，进车道级视角") }
            didZoomOnce = true
            cameraDistance = MapRepresentable.defaultDistance
            var heading: CLLocationDirection = 0
            if let loc = map.userLocation.location, loc.course >= 0 { heading = loc.course }
            lastHeading = heading
            map.setCamera(camera(at: c, heading: heading), animated: true)
        }

        func recenter(_ map: MKMapView) {
            guard let c = validCoordinate(map.userLocation.location) else { return }
            pauseUntil = nil
            firstFix(map, c)
        }

        func zoom(_ map: MKMapView, factor: Double) {
            cameraDistance = min(max(cameraDistance * factor, 60), 20000)
            guard let loc = map.userLocation.location, let c = validCoordinate(loc) else { return }
            pauseUntil = nil
            map.setCamera(camera(at: c, heading: lastHeading), animated: true)
        }

        func setSpeed(_ kmh: Double, on map: MKMapView) {
            speed = kmh
        }

        // MARK: 镜头

        /// 车道级构图：中心点沿车头方向前移，车就落在屏幕下方 60% 左右
        private func camera(at c: CLLocationCoordinate2D,
                            heading: CLLocationDirection) -> MKMapCamera {
            let ahead = cameraDistance * MapRepresentable.carOffsetFraction
            let center = offset(c, meters: ahead, heading: heading)
            return MKMapCamera(lookingAtCenter: center,
                               fromDistance: cameraDistance,
                               pitch: MapRepresentable.pitchDeg,
                               heading: heading)
        }

        /// 沿方位角平移一段距离（球面公式，短距离足够准）
        private func offset(_ c: CLLocationCoordinate2D,
                            meters: Double,
                            heading: CLLocationDirection) -> CLLocationCoordinate2D {
            let R = 6_378_137.0
            let brg = heading * .pi / 180
            let lat1 = c.latitude * .pi / 180
            let lon1 = c.longitude * .pi / 180
            let d = meters / R
            let lat2 = asin(sin(lat1) * cos(d) + cos(lat1) * sin(d) * cos(brg))
            let lon2 = lon1 + atan2(sin(brg) * sin(d) * cos(lat1),
                                    cos(d) - sin(lat1) * sin(lat2))
            return CLLocationCoordinate2D(latitude: lat2 * 180 / .pi,
                                          longitude: lon2 * 180 / .pi)
        }

        /// 从当前朝向向目标朝向平滑逼近，单次不超过 maxStep，且走最短角（跨 0/360 也正确）
        static func approach(from current: CLLocationDirection,
                             to target: CLLocationDirection,
                             maxStep: Double) -> CLLocationDirection {
            var diff = (target - current).truncatingRemainder(dividingBy: 360)
            if diff > 180 { diff -= 360 }
            if diff < -180 { diff += 360 }
            let clamped = max(-maxStep, min(maxStep, diff))
            var result = current + clamped
            result = result.truncatingRemainder(dividingBy: 360)
            if result < 0 { result += 360 }
            return result
        }

        private func shouldFollow(_ map: MKMapView, _ loc: CLLocation) -> Bool {
            if let until = pauseUntil {
                if Date() < until { return false }
                pauseUntil = nil
            }
            // 跑起来就跟随；静止时只在车离开画面中心不远时接管，避免硬拽
            if speed > 5 { return true }
            let d = CLLocation(latitude: map.camera.centerCoordinate.latitude,
                               longitude: map.camera.centerCoordinate.longitude)
                .distance(from: loc)
            return d > 400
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
            // 镜头已经跟着车头转，箭头只需抵消地图自身的朝向差
            var deg: CGFloat = 0
            if loc.course >= 0 {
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
            if !didZoomOnce {
                firstFix(mapView, c)
                syncVehicle(mapView, loc)
                return
            }
            syncVehicle(mapView, loc)

            if shouldFollow(mapView, loc) {
                // 低速/静止时方位角噪声大，只在跑起来后更新朝向，避免镜头抖
                let course = loc.course
                if course >= 0, speed > MapRepresentable.headingMinSpeed {
                    lastHeading = Coordinator.approach(from: lastHeading, to: course,
                                                       maxStep: MapRepresentable.maxHeadingStep)
                }
                mapView.setCamera(camera(at: c, heading: lastHeading), animated: true)
            }
        }

        func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) {
            if let loc = mapView.userLocation.location, loc.horizontalAccuracy >= 0 {
                rotateVehicle(mapView, loc)
            }
        }

        /// 手指一按就暂停自动跟随（否则镜头会被立刻抢回去）
        func mapView(_ mapView: MKMapView, regionWillChangeAnimated animated: Bool) {
            if isUserInteracting(mapView) {
                pauseUntil = Date().addingTimeInterval(8)
            }
        }

        /// 手势结束：记住用户自己缩放到多远，恢复跟随时沿用
        func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            if let until = pauseUntil, Date() < until {
                let d = mapView.camera.centerCoordinateDistance
                if d > 30 { cameraDistance = min(max(d, 60), 20000) }
            }
        }

        /// 判断当前变化是不是手指引起的（MapKit 没有直接回调）
        private func isUserInteracting(_ map: MKMapView) -> Bool {
            guard let host = map.subviews.first else { return false }
            for g in host.gestureRecognizers ?? [] {
                if g.state == .began || g.state == .changed { return true }
            }
            return false
        }

        func mapView(_ mapView: MKMapView, didFailToLocateUserWithError error: Error) {
            // 保持当前视野，别跳回世界地图
        }
    }
}
