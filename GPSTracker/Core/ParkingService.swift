import Foundation
import CoreLocation
import Combine
import UIKit

/// 【v2.18.22】停车位置记录与找车。
/// 车辆从"移动"转为"静止"且稳定数秒后，自动记下当前坐标/时间/地址，持久化到 UserDefaults。
/// 找车时用 URL scheme 唤起高德地图（优先）或系统苹果地图导航到停车点，巨魔环境无需额外权限。
/// 存 WGS84 原始坐标；唤起高德时转 GCJ-02，唤起苹果地图用原始坐标。
final class ParkingService: ObservableObject {

    static let shared = ParkingService()

    struct Spot: Codable, Equatable {
        let lat: Double          // WGS84
        let lng: Double
        let time: Date
        let address: String
        var note: String = ""     // 【v2.18.41】楼层/车位号备注

        enum CodingKeys: String, CodingKey { case lat, lng, time, address, note }

        init(lat: Double, lng: Double, time: Date, address: String, note: String = "") {
            self.lat = lat
            self.lng = lng
            self.time = time
            self.address = address
            self.note = note
        }

        // 兼容老数据：没有 note 字段时默认空串，避免升级后停车点丢失
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            lat = try c.decode(Double.self, forKey: .lat)
            lng = try c.decode(Double.self, forKey: .lng)
            time = try c.decode(Date.self, forKey: .time)
            address = try c.decode(String.self, forKey: .address)
            note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        }
    }

    @Published var lastSpot: Spot?
    @Published var autoRecordEnabled: Bool {
        didSet { UserDefaults.standard.set(autoRecordEnabled, forKey: "gpstracker.parkingAutoRecord") }
    }

    private let defaultsKey = "gpstracker.parkingSpot"
    /// 【v2.18.41】静止持续多久才认定"停好了"并记录（秒）：12→120，避免等红灯被误记成停车
    private let settleSeconds: TimeInterval = 120
    private var stillSince: Date?
    private var lastRecordedAt: Date?
    /// 最近一次有效定位（用于手动"记录当前位置"）
    private var lastLat: Double?
    private var lastLng: Double?
    private var lastAddress: String = ""

    private init() {
        autoRecordEnabled = (UserDefaults.standard.object(forKey: "gpstracker.parkingAutoRecord") as? Bool) ?? true
        if let data = UserDefaults.standard.data(forKey: defaultsKey) {
            lastSpot = try? JSONDecoder().decode(Spot.self, from: data)
        }
    }

    /// 由 RootView 在定位回调里驱动：moving=true 时清计时；moving=false（静止）时累计，
    /// 连续静止超过 settleSeconds 才记一次，且与上次记录间隔 > 30s 才更新，避免原地反复刷。
    func onMotionState(_ moving: Bool, lat: Double, lng: Double, accuracy: Double, address: String) {
        // 【v2.18.41】随时缓存最近有效定位，供手动"记录当前位置"使用
        if accuracy >= 0, accuracy < 60 {
            lastLat = lat
            lastLng = lng
            if !address.isEmpty { lastAddress = address }
        }
        guard autoRecordEnabled, accuracy >= 0, accuracy < 60 else {
            stillSince = nil
            return
        }
        if moving {
            stillSince = nil
            return
        }
        // 静止：首次进入打时间戳
        if stillSince == nil { stillSince = Date() }
        guard let since = stillSince, Date().timeIntervalSince(since) >= settleSeconds else { return }
        // 已经记过且间隔不足，不重复（120s 判定 + 5min 去重，避免同一停车点反复刷）
        if let last = lastRecordedAt, Date().timeIntervalSince(last) < 300 { return }
        record(lat: lat, lng: lng, address: address)
    }

    /// 统一落库（自动/手动共用）
    private func record(lat: Double, lng: Double, address: String) {
        lastRecordedAt = Date()
        // 【v2.18.61】仅同一停车点（50m 内且 30 分钟内）重记才保留备注；
        // 换了停车场/楼层必须清空，避免上一处车位号串到新停车点
        let keepNote: String
        if let prev = lastSpot,
           CLLocation(latitude: prev.lat, longitude: prev.lng)
            .distance(from: CLLocation(latitude: lat, longitude: lng)) < 50,
           abs(prev.time.timeIntervalSinceNow) < 1800 {
            keepNote = prev.note
        } else {
            keepNote = ""
        }
        let spot = Spot(lat: lat, lng: lng, time: Date(), address: address, note: keepNote)
        lastSpot = spot
        persist(spot)
    }

    private func persist(_ spot: Spot) {
        if let data = try? JSONEncoder().encode(spot) {
            UserDefaults.standard.set(data, forKey: defaultsKey)
        }
    }

    /// 【v2.18.41】手动记录当前位置（不依赖静止计时，停车即点即用）
    @discardableResult
    func recordCurrentManually() -> Bool {
        guard let lat = lastLat, let lng = lastLng else { return false }
        record(lat: lat, lng: lng, address: lastAddress)
        return true
    }

    /// 【v2.18.41】更新停车备注（楼层/车位号），不改动坐标时间
    func updateNote(_ note: String) {
        guard var spot = lastSpot else { return }
        spot.note = note
        lastSpot = spot
        persist(spot)
    }

    func clear() {
        lastSpot = nil
        stillSince = nil
        lastRecordedAt = nil
        UserDefaults.standard.removeObject(forKey: defaultsKey)
    }

    /// 唤起地图导航到停车点。优先高德（iosamap），失败回退苹果地图（maps）。
    /// 需要在 Info.plist 的 LSApplicationQueriesSchemes 里声明 iosamap / maps。
    @discardableResult
    func navigateToParkedSpot() -> Bool {
        guard let spot = lastSpot else { return false }
        let name = "停车位置"

        // 高德：需要 GCJ-02 坐标
        let gcj = CoordTransform.wgs84ToGcj02(lat: spot.lat, lon: spot.lng)
        var amap = URLComponents(string: "iosamap://navi")
        amap?.queryItems = [
            URLQueryItem(name: "sourceApplication", value: "gpstracker"),
            URLQueryItem(name: "poiname", value: name),
            URLQueryItem(name: "lat", value: String(format: "%.6f", gcj.latitude)),
            URLQueryItem(name: "lon", value: String(format: "%.6f", gcj.longitude)),
            URLQueryItem(name: "dev", value: "0"),
            URLQueryItem(name: "style", value: "2")
        ]
        if let url = amap?.url, UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
            return true
        }

        // 苹果地图：WGS84 坐标
        var apple = URLComponents(string: "maps://")
        apple?.queryItems = [
            URLQueryItem(name: "daddr", value: String(format: "%.6f,%.6f", spot.lat, spot.lng)),
            URLQueryItem(name: "q", value: name)
        ]
        if let url = apple?.url, UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
            return true
        }
        return false
    }

    /// 停车时长（用于 UI 展示）
    func parkedDurationText(now: Date = Date()) -> String {
        guard let spot = lastSpot else { return "" }
        let mins = Int(max(0, now.timeIntervalSince(spot.time)) / 60)
        if mins < 60 { return "已停 \(mins) 分钟" }
        let h = mins / 60, m = mins % 60
        return "已停 \(h) 小时 \(m) 分"
    }
}
