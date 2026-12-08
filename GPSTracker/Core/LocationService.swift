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
    // 【v2.1.0 静止锁定】连续 N 个 GPS 点位移低于阈值即判定静止，锁定速度为 0，
    // 杜绝原地蹦数字；只有累计位移明确超过阈值才解冻。彻底不依赖高德定位。
    private var stillCounter: Int = 0
    private var isStationary: Bool = false
    private var stationaryAnchor: CLLocation?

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

        // 系统速度：iOS 内部已用 Kalman 滤波，静止最稳、加速也跟手，作为首选速度源。
        // CLLocation.speed 在低速/高楼区常返回 -1，那时才用下面的位移算速兜底。
        let gpsSpeed: Double = loc.speed >= 0 ? loc.speed * 3.6 : -1

        // —— 位移算速（兜底）——
        // 【乱跑根因】静止时 GPS 每点有 0.2~0.5m 漂移，旧逻辑把每段 dist 全累加，
        // 2.5 秒窗口攒下 1~2m → 算出 1.8km/h，越过 1.2 死区，表盘就乱跳。
        // 修法：设「噪声地板」——单段位移小于 max(0.6m, 精度*0.25) 直接当作 0，
        // 漂移不再累加；窗口跨度要求 >=0.8s，避免短突发抖动。
        var derivedSpeed: Double = -1
        if let prev = speedSample {
            let dt = loc.timestamp.timeIntervalSince(prev.timestamp)
            if dt >= 0.2 && dt <= 3.0 {
                let dist = loc.distance(from: prev)
                let noiseFloor = max(0.6, loc.horizontalAccuracy * 0.25)
                let effectiveDist = dist > noiseFloor ? (dist - noiseFloor) : 0
                if accuracyOK {
                    speedWindow.append((loc.timestamp.timeIntervalSince1970, effectiveDist))
                    let cutoff = loc.timestamp.timeIntervalSince1970 - 2.5
                    speedWindow.removeAll { $0.t < cutoff }
                    if speedWindow.count >= 2 {
                        let totalD = speedWindow.reduce(0) { $0 + $1.d }
                        let span = speedWindow.last!.t - speedWindow.first!.t
                        if span >= 0.8 {
                            derivedSpeed = totalD / span * 3.6
                        }
                    }
                }
            }
        }
        // —— 【v2.1.0 静止检测】以锚点累计位移判定真静止，杜绝原地蹦数字 ——
        // 只用本机 GPS（CLLocation），完全不读高德定位/速度。
        let anchor = stationaryAnchor ?? loc
        let distFromAnchor = loc.distance(from: anchor)
        if isStationary {
            // 静止中：锚点累计位移 > 6m 或系统速度 > 5km/h 才解冻
            if distFromAnchor > 6.0 || (loc.speed >= 0 && loc.speed * 3.6 > 5.0) {
                isStationary = false
                stillCounter = 0
                stationaryAnchor = loc
                speedWindow.removeAll()
            } else {
                stationaryAnchor = loc  // 锚点跟随漂移，避免长期使用旧锚点误判
            }
        } else {
            // 运动中：连续 4 个点（约 2~4s）锚点位移都 < 1.2m，判定为静止
            if distFromAnchor < 1.2 {
                stillCounter += 1
                if stillCounter >= 4 {
                    isStationary = true
                    stillCounter = 0
                    speedWindow.removeAll()
                }
            } else {
                stillCounter = 0
                stationaryAnchor = loc
            }
        }

        speedSample = loc

        DispatchQueue.main.async {
            self.hasFix = true
            self.accuracy = loc.horizontalAccuracy
            self.latitude = loc.coordinate.latitude
            self.longitude = loc.coordinate.longitude
            if loc.verticalAccuracy >= 0 { self.altitude = loc.altitude }

            // 【实时准确】优先用系统 Kalman 速度；系统速度不可用（-1）才用位移算速兜底。
            // 两者都可用时以系统为准，位移只做轻微修正，避免漂移累加带飞表盘。
            var kmh: Double
            if gpsSpeed >= 0, accuracyOK {
                if derivedSpeed >= 0 {
                    kmh = gpsSpeed * 0.85 + derivedSpeed * 0.15
                } else {
                    kmh = gpsSpeed
                }
            } else if derivedSpeed >= 0 {
                kmh = derivedSpeed
            } else if gpsSpeed >= 0 {
                kmh = gpsSpeed
            } else {
                kmh = self.smoothed                 // 精度差且无有效速度：保持上一值，不乱跳
            }
            if kmh < 2.0 { kmh = 0 }                 // 静止死区归零（2km/h 更稳，杜绝低速乱跳）
            // 【v2.1.0】判定静止时无条件归零——即使系统 speed 有残余噪声也不显示
            if self.isStationary { kmh = 0 }
            if kmh > 260 { kmh = 260 }               // 异常跳点封顶
            self.rawSpeedKmh = kmh

            // 自适应指数平滑：静止立即归零；加速快跟（0.8），减速稍缓（0.6）防止急停拖尾
            if kmh == 0 {
                self.smoothed = 0
            } else if self.smoothed == 0 {
                self.smoothed = kmh
            } else {
                let w = kmh > self.smoothed ? 0.8 : 0.6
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
