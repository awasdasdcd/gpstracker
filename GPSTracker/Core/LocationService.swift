import Foundation
import CoreLocation
import Combine

/// 统一的定位服务：速度 / 航向 / 海拔 / 坐标
final class LocationService: NSObject, ObservableObject {

    static let shared = LocationService()

    @Published var speedKmh: Double = 0          // 平滑后的速度
    @Published var rawSpeedKmh: Double = 0
    @Published var heading: Double = 0           // 0-360
    @Published var altitude: Double = 0
    @Published var latitude: Double = 0
    @Published var longitude: Double = 0
    @Published var accuracy: Double = 99
    @Published var hasFix = false
    @Published var authorized = false
    @Published var denied = false

    private let manager = CLLocationManager()
    private var lastLocation: CLLocation?
    private var speedSample: CLLocation?
    private var smoothed: Double = 0
    // 位移算速的滑动窗口：连续几点求平均，抑制单点抖动（隧道/高楼跳点）
    private var speedWindow: [(t: TimeInterval, d: Double)] = []
    private var lastHeading: Double = 0

    private override init() {
        super.init()
        manager.delegate = self
        // 导航级精度 + 车载活动类型：让系统用 GPS+GLONASS+Wi-Fi+气压计融合，冷启动更快定位
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        manager.activityType = .automotiveNavigation
        // distanceFilter 设 kCLDistanceFilterNone 让每一次 GPS 原始点都送到，速度最跟手；
        // 系统导航模式本身会做合理节流，不会过耗电。
        manager.distanceFilter = kCLDistanceFilterNone
        manager.pausesLocationUpdatesAutomatically = false
        manager.allowsBackgroundLocationUpdates = false
        // headingFilter=1 度：车头转向时罗盘跟得更细；didUpdateHeading 内部再做平滑防抖
        manager.headingFilter = 1
    }

    func start() {
        manager.requestWhenInUseAuthorization()
        manager.startUpdatingLocation()
        if CLLocationManager.headingAvailable() {
            manager.startUpdatingHeading()
        }
    }

    func stop() {
        manager.stopUpdatingLocation()
        manager.stopUpdatingHeading()
    }

    /// 上次定位到现在的位移（公里），用于累计里程
    func consumeDeltaKm(current: CLLocation) -> Double {
        defer { lastLocation = current }
        guard let prev = lastLocation else { return 0 }
        return current.distance(from: prev) / 1000.0
    }
}

extension LocationService: CLLocationManagerDelegate {

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        // 用最新点；一次回调里可能有多个缓存点，取最后（时间戳最新）的
        guard let loc = locations.max(by: { $0.timestamp < $1.timestamp }) else { return }
        // 精度过滤分级：精度越差越不可信。>150m 直接丢；>60m 只更新位置不更新速度，
        // 避免高楼/隧道里跳点把速度带飞，但定位仍保住。
        guard loc.horizontalAccuracy >= 0, loc.horizontalAccuracy < 150 else { return }
        let accuracyOK = loc.horizontalAccuracy < 60

        // —— 位移算速 + 时间加权滑动窗口 ——
        // CLLocation.speed 在 iOS 上经常返回 -1（低速/高楼区），必须靠相邻点位移兜底。
        // 用最近 ~2.5 秒的位移/时间做加权平均，单点跳变被摊薄，速度更稳。
        var computed: Double = -1
        if let prev = speedSample {
            let dt = loc.timestamp.timeIntervalSince(prev.timestamp)
            if dt >= 0.15 && dt <= 3.0 {
                let dist = loc.distance(from: prev)
                // 位移小于 0.3m 且间隔够长 → 视为静止（过滤 GPS 微抖）
                if dist < 0.3 && dt >= 0.8 {
                    computed = 0
                } else if dist >= 0.3 {
                    computed = dist / dt * 3.6
                }
                // 记录窗口：时间戳 + 本段位移
                if accuracyOK {
                    speedWindow.append((loc.timestamp.timeIntervalSince1970, dist))
                    let cutoff = loc.timestamp.timeIntervalSince1970 - 2.5
                    speedWindow.removeAll { $0.t < cutoff }
                    // 窗口内总位移/总时长，得到平滑位移速度
                    if speedWindow.count >= 2 {
                        let totalD = speedWindow.reduce(0) { $0 + $1.d }
                        let span = speedWindow.last!.t - speedWindow.first!.t
                        if span > 0.3 {
                            let avg = totalD / span * 3.6
                            computed = computed * 0.4 + avg * 0.6
                        }
                    }
                }
            }
        }
        speedSample = loc

        DispatchQueue.main.async {
            self.hasFix = true
            self.accuracy = loc.horizontalAccuracy
            self.latitude = loc.coordinate.latitude
            self.longitude = loc.coordinate.longitude
            if loc.verticalAccuracy >= 0 { self.altitude = loc.altitude }

            let gps = loc.speed >= 0 ? loc.speed * 3.6 : -1
            var kmh: Double
            if computed >= 0, gps >= 0, accuracyOK {
                kmh = computed * 0.7 + gps * 0.3    // 位移为主，GPS 修正
            } else if computed >= 0 {
                kmh = computed
            } else if gps >= 0, accuracyOK {
                kmh = gps
            } else {
                kmh = self.smoothed                 // 精度差且无有效速度：保持上一值，不乱跳
            }
            if kmh < 1.2 { kmh = 0 }                 // 静止死区归零
            if kmh > 260 { kmh = 260 }               // 异常跳点封顶
            self.rawSpeedKmh = kmh

            // 自适应指数平滑：静止立即归零；加速快跟（0.7），减速稍缓（0.5）防止急停拖尾
            if kmh == 0 {
                self.smoothed = 0
            } else if self.smoothed == 0 {
                self.smoothed = kmh
            } else {
                let w = kmh > self.smoothed ? 0.7 : 0.5
                self.smoothed = self.smoothed * (1 - w) + kmh * w
            }
            self.speedKmh = self.smoothed

            let delta = self.consumeDeltaKm(current: loc)
            MotionStats.shared.ingest(speedKmh: self.smoothed, deltaKm: delta)

            // 道路名反查（服务内部每 50m 一次），供仪表内车道级显示
            RoadService.shared.update(loc)
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        // 精度 <0 表示磁力计受干扰；>40° 抖动太大也不采信，避免罗盘乱转
        guard newHeading.headingAccuracy >= 0, newHeading.headingAccuracy <= 40 else { return }
        let raw = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        DispatchQueue.main.async {
            // 环形平滑：处理 359°→1° 跨零，滤掉单帧抖动，转手机更顺滑
            var diff = raw - self.lastHeading
            if diff > 180 { diff -= 360 }
            if diff < -180 { diff += 360 }
            let smoothed = self.lastHeading + diff * 0.5
            self.lastHeading = (smoothed + 360).truncatingRemainder(dividingBy: 360)
            self.heading = self.lastHeading
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        DispatchQueue.main.async {
            switch status {
            case .authorizedWhenInUse, .authorizedAlways:
                self.authorized = true
                self.denied = false
                manager.startUpdatingLocation()
                if CLLocationManager.headingAvailable() { manager.startUpdatingHeading() }
            case .denied, .restricted:
                self.authorized = false
                self.denied = true
            default:
                self.authorized = false
            }
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // 忽略瞬时失败，定位会自动恢复
    }
}
