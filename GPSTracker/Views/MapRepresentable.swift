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

/// 深色、干净的街道级地图（MKMapView）。
/// 视角按车道级导航的构图：俯角 55°、车头朝上、车标压在屏幕下部三分之一。
struct MapRepresentable: UIViewRepresentable {

    var command: MapCommand
    var speedKmh: Double = 0
    /// 设备罗盘真北（0-360）。车头朝上模式下由它驱动镜头旋转，静止转手机也能跟随。
    var heading: Double = 0
    /// 3D 建筑（高楼）。iOS 16+ 用 realistic 高度渲染，老系统自动降级为平面
    var show3DBuildings: Bool = true
    /// 实时路况着色
    var showTraffic: Bool = false
    /// 左下角比例尺
    var showScale: Bool = false
    /// 【v2.18.6】地图类型（Apple 降级层：卫星用 .satellite，其余按深色标准）
    var mapTypeMode: MapTypeMode = .auto

    /// 镜头俯角（度）。车道级导航一般在 50~60°。
    static let pitchDeg: CGFloat = 55
    /// 【v2.18.57】默认视距（米）：240→480，与高德底图视野拉远保持一致
    static let defaultDistance: CLLocationDistance = 480
    /// 车在画面里的位置比例（0.5 = 正中心）。
    /// 车标画在屏幕哪个比例上，镜头中心就必须和车坐标严格重合，否则箭头会离开道路。
    static let anchorY: CGFloat = 0.5
    /// 转向平滑：单次镜头朝向最多变化这么多度，避免过弯时镜头猛甩
    static let maxHeadingStep: Double = 12
    /// 低于该速度不更新镜头朝向，避免静止时 GPS 方位噪声导致抖动
    static let headingMinSpeed: Double = 4

    @available(iOS 16.0, *)
    private static func configuration(buildings3D: Bool) -> MKStandardMapConfiguration {
        // elevationStyle 必须是 .realistic，.flat 会把所有建筑压平
        let cfg = MKStandardMapConfiguration(elevationStyle: buildings3D ? .realistic : .flat,
                                             emphasisStyle: .muted)
        cfg.pointOfInterestFilter = MKPointOfInterestFilter(including: [
            .cafe, .restaurant, .gasStation, .parking, .publicTransport,
            .hotel, .store, .pharmacy, .hospital
        ])
        return cfg
    }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView(frame: .zero)
        map.delegate = context.coordinator
        map.showsUserLocation = true
        map.showsCompass = false
        map.showsScale = false
        map.showsBuildings = show3DBuildings
        map.showsTraffic = showTraffic
        map.showsScale = showScale
        map.isZoomEnabled = true
        map.isScrollEnabled = true
        map.isRotateEnabled = false        // 镜头朝向由车头决定，不允许手转
        map.isPitchEnabled = false         // 俯角锁定，避免双指误改
        map.overrideUserInterfaceStyle = .dark          // 深色底图，跟 App 一个色调

        // 【v2.18.6】卫星图走系统 .satellite（iOS 全版本可用）；其余维持深色标准配置
        // 【v2.18.42】satellite3D 降级时同样走卫星图（Apple 地图无独立 3D 楼着色，影像即最佳效果）
        if mapTypeMode == .satellite || mapTypeMode == .satellite3D {
            map.mapType = .satellite
        } else if #available(iOS 16.0, *) {
            let cfg = Self.configuration(buildings3D: show3DBuildings)
            map.preferredConfiguration = cfg
        } else {
            map.mapType = .standard
            map.pointOfInterestFilter = MKPointOfInterestFilter(including: [
                .cafe, .restaurant, .gasStation, .parking, .publicTransport
            ])
        }
        context.coordinator.appliedBuildings = show3DBuildings
        context.coordinator.appliedMapType = mapTypeMode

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
        c.setHeading(heading, on: uiView)

        // 3D 建筑 / 路况开关：设置页改完立即生效，不重建地图、不丢跟随状态
        if c.appliedBuildings != show3DBuildings {
            c.appliedBuildings = show3DBuildings
            if #available(iOS 16.0, *) {
                uiView.preferredConfiguration = Self.configuration(buildings3D: show3DBuildings)
            }
            uiView.showsBuildings = show3DBuildings
        }
        if c.appliedTraffic != showTraffic {
            c.appliedTraffic = showTraffic
            uiView.showsTraffic = showTraffic
        }
        if c.appliedScale != showScale {
            c.appliedScale = showScale
            uiView.showsScale = showScale
        }
        // 【v2.18.6】地图类型切换（卫星↔标准）
        if c.appliedMapType != mapTypeMode {
            c.appliedMapType = mapTypeMode
            if mapTypeMode == .satellite || mapTypeMode == .satellite3D {
                uiView.mapType = .satellite
            } else if #available(iOS 16.0, *) {
                uiView.preferredConfiguration = Self.configuration(buildings3D: show3DBuildings)
            } else {
                uiView.mapType = .standard
            }
        }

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
        var appliedBuildings: Bool = true
        var appliedTraffic: Bool = false
        var appliedScale: Bool = false
        var appliedMapType: MapTypeMode? = nil
        private weak var map: MKMapView?
        private var didZoomOnce = false
        private var speed: Double = 0

        /// 镜头状态
        private var cameraDistance: CLLocationDistance = 240
        private var lastHeading: CLLocationDirection = 0
        private var lastCoordinate: CLLocationCoordinate2D?
        /// 程序自己改镜头的时间窗：这段时间内的 regionDidChange 不当作"用户手势"处理
        private var programmaticUntil = Date.distantPast

        func attach(_ map: MKMapView) {
            self.map = map
            if let c = displayCoordinate(map) {
                firstFix(map, c)
            }
        }

        /// 取"地图显示坐标"。
        ///
        /// 国内地图瓦片是 GCJ-02，而 CLLocationManager 给的是 WGS-84，两者差几百米。
        /// 直接拿 `loc.coordinate` 去定镜头、画车标，整体就会偏出道路——表现就是"箭头不在路上"。
        /// `MKUserLocation.coordinate` 是 MapKit 把定位投影到自己底图之后的坐标，与瓦片严格一致。
        private func displayCoordinate(_ map: MKMapView) -> CLLocationCoordinate2D? {
            guard let loc = map.userLocation.location,
                  loc.horizontalAccuracy >= 0, loc.horizontalAccuracy < 500 else { return nil }
            let c = map.userLocation.coordinate
            guard CLLocationCoordinate2DIsValid(c),
                  abs(c.latitude) > 0.0001, abs(c.longitude) > 0.0001 else { return nil }
            return c
        }

        /// 所有镜头变更统一走这里。
        /// 只有带动画的变更才开"程序触发"时间窗（避免动画结束的回调被当成用户手势）；
        /// 高德跟随用的 animated:false 不开窗，否则会把用户捏合缩放误判成程序行为。
        private func applyCamera(_ map: MKMapView,
                                 at c: CLLocationCoordinate2D,
                                 animated: Bool) {
            if animated { programmaticUntil = Date().addingTimeInterval(1.0) }
            map.setCamera(camera(at: c, heading: lastHeading), animated: animated)
            MapController.shared.syncDistance(cameraDistance)
        }

        private func firstFix(_ map: MKMapView, _ c: CLLocationCoordinate2D) {
            if !didZoomOnce { Diagnostics.shared.write("map: 首个定位，进车道级视角") }
            didZoomOnce = true
            cameraDistance = MapRepresentable.defaultDistance
            lastCoordinate = c
            // 首个定位优先用设备罗盘真北，其次 GPS course，都没有就正北
            var heading: CLLocationDirection = lastHeading
            if let loc = map.userLocation.location, loc.course >= 0 {
                heading = loc.course
            }
            lastHeading = heading
            applyCamera(map, at: c, animated: true)
        }

        func recenter(_ map: MKMapView) {
            guard let c = displayCoordinate(map) else { return }
            cameraDistance = MapRepresentable.defaultDistance
            lastCoordinate = c
            applyCamera(map, at: c, animated: true)
        }

        func zoom(_ map: MKMapView, factor: Double) {
            cameraDistance = min(max(cameraDistance * factor, 60), 20000)
            guard let c = displayCoordinate(map) else { return }
            lastCoordinate = c
            // 直接到位：避免动画期间被下一次定位打断，看起来像"指针飘"
            applyCamera(map, at: c, animated: false)
        }

        func setSpeed(_ kmh: Double, on map: MKMapView) {
            speed = kmh
        }

        /// 由设备罗盘真北驱动镜头朝向（车头朝上）。静止转手机也会跟随。
        func setHeading(_ heading: Double, on map: MKMapView) {
            guard heading >= 0, heading < 360 else { return }
            let next = Coordinator.approach(from: lastHeading, to: heading,
                                             maxStep: MapRepresentable.maxHeadingStep)
            guard abs(next - lastHeading) > 0.3 else { return }
            lastHeading = next
            // 手指正在操作地图时先不抢
            guard !isUserInteracting(map) else { return }
            guard let c = lastCoordinate ?? displayCoordinate(map) else { return }
            applyCamera(map, at: c, animated: false)
        }

        // MARK: 镜头

        /// 车道级构图：**镜头中心就是车本身**。
        /// 车标在 SwiftUI 层固定在画面中心（见 MapSurface），中心与车坐标重合，
        /// 箭头才会始终压在路的中心线上；一旦把中心往前挪，箭头就成了"漂在别处"的贴纸。
        private func camera(at c: CLLocationCoordinate2D,
                            heading: CLLocationDirection) -> MKMapCamera {
            MKMapCamera(lookingAtCenter: c,
                        fromDistance: cameraDistance,
                        pitch: MapRepresentable.pitchDeg,
                        heading: heading)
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

        // MARK: 车标
        // 车标不再作为地图 annotation：annotation 会随 pitch 投影漂到画面别处。
        // 改为在 SwiftUI 层把箭头固定在屏幕中心（见 MapSurface），地图绕它转与移动。

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if annotation is MKUserLocation {
                // 顶掉系统蓝点，车标由 SwiftUI 固定层绘制
                let id = "userHidden"
                let v = mapView.dequeueReusableAnnotationView(withIdentifier: id)
                    ?? MKAnnotationView(annotation: annotation, reuseIdentifier: id)
                v.annotation = annotation
                v.image = nil
                v.canShowCallout = false
                v.isEnabled = false
                return v
            }
            return nil
        }

        // MARK: delegate

        func mapView(_ mapView: MKMapView, didUpdate userLocation: MKUserLocation) {
            guard let c = displayCoordinate(mapView) else { return }
            lastCoordinate = c
            if !didZoomOnce {
                firstFix(mapView, c)
                return
            }
            // 手指正在捏合/拖动时先让位，松手后 regionDidChange 会立即拉回车上
            if isUserInteracting(mapView) { return }
            // 常态跟随不做动画：定位每秒 1~5 次，动画会叠加成"慢半拍"的漂移感
            applyCamera(mapView, at: c, animated: false)
        }

        /// 手势结束：吸收用户缩放到的新距离，然后**立刻**把镜头拉回车上。
        /// 之前这里会暂停跟随 8 秒，期间车在动、镜头不动，看起来就是"车标飘了/不跟 GPS"。
        func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            let d = mapView.camera.centerCoordinateDistance
            MapController.shared.syncDistance(d)

            // 程序自己触发的镜头变化（applyCamera）不算用户手势
            if Date() < programmaticUntil { return }

            if d > 40 { cameraDistance = min(max(d, 60), 20000) }
            guard let c = displayCoordinate(mapView) else { return }
            lastCoordinate = c
            applyCamera(mapView, at: c, animated: true)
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
