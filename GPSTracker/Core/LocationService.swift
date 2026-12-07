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
    private var smoothed: Double = 0

    private override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        manager.activityType = .automotiveNavigation
        manager.distanceFilter = 1
        manager.pausesLocationUpdatesAutomatically = false
        manager.allowsBackgroundLocationUpdates = false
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
        guard let loc = locations.last else { return }
        // 剔除明显无效点
        guard loc.horizontalAccuracy >= 0, loc.horizontalAccuracy < 60 else { return }

        DispatchQueue.main.async {
            self.hasFix = true
            self.accuracy = loc.horizontalAccuracy
            self.latitude = loc.coordinate.latitude
            self.longitude = loc.coordinate.longitude
            if loc.verticalAccuracy >= 0 { self.altitude = loc.altitude }

            var kmh = max(0, loc.speed) * 3.6
            if kmh < 1.2 { kmh = 0 }          // 静止抖动归零
            if loc.speed < 0 { kmh = 0 }      // speed < 0 表示无效
            self.rawSpeedKmh = kmh

            // 指数平滑，避免数字乱跳
            if kmh == 0 {
                self.smoothed = 0
            } else {
                self.smoothed = self.smoothed == 0 ? kmh : self.smoothed * 0.55 + kmh * 0.45
            }
            self.speedKmh = self.smoothed

            let delta = self.consumeDeltaKm(current: loc)
            MotionStats.shared.ingest(speedKmh: self.smoothed, deltaKm: delta)

            // 道路名反查（每 50m 一次），供仪表内车道级显示
            RoadService.shared.update(loc)
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        guard newHeading.headingAccuracy >= 0 else { return }
        let value = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        DispatchQueue.main.async {
            self.heading = value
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
