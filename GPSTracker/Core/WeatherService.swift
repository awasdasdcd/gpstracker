import Foundation
import CoreLocation
import Combine

/// 天气类型：用于地图区滤镜
enum WeatherKind: String, CaseIterable, Identifiable {
    case clear      // 晴 / 多云（无滤镜）
    case rain       // 雨
    case snow       // 雪
    case fog        // 雾 / 霾
    case sand       // 沙尘

    var id: String { rawValue }

    var title: String {
        switch self {
        case .clear: return "晴"
        case .rain:  return "雨"
        case .snow:  return "雪"
        case .fog:   return "雾"
        case .sand:  return "沙尘"
        }
    }

    var icon: String {
        switch self {
        case .clear: return "sun.max.fill"
        case .rain:  return "cloud.rain.fill"
        case .snow:  return "cloud.snow.fill"
        case .fog:   return "cloud.fog.fill"
        case .sand:  return "wind"
        }
    }
}

/// 实时天气服务：按当前 GPS 坐标取 Open-Meteo 的 WMO weather_code，映射到滤镜类型。
/// - 完全免 key、免鉴权；失败静默降级（保持上一次结果或晴天），绝不影响主功能。
/// - 节流：距上次成功 < 10 分钟且位移 < 3km 时不重复请求。
final class WeatherService: ObservableObject {

    static let shared = WeatherService()

    @Published var kind: WeatherKind = .clear
    @Published var temperature: Int? = nil
    @Published var code: Int = -1
    @Published var updatedAt: Date? = nil

    private var lastFetch: Date? = nil
    private var lastCoord: CLLocationCoordinate2D? = nil
    private var inFlight = false
    /// 【v2.18.61】请求超时兜底与期间新坐标排队，避免 inFlight 卡死或天气滞后
    private var inFlightSince: Date? = nil
    private var pendingCoord: CLLocationCoordinate2D? = nil

    private let session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 8
        cfg.timeoutIntervalForResource = 12
        cfg.waitsForConnectivity = false
        return URLSession(configuration: cfg)
    }()

    private init() {}

    /// 由定位回调驱动；内部自己做节流判断
    func updateIfNeeded(latitude: Double, longitude: Double) {
        let coord = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        if let last = lastFetch, let prev = lastCoord,
           Date().timeIntervalSince(last) < 600 {
            let moved = CLLocation(latitude: prev.latitude, longitude: prev.longitude)
                .distance(from: CLLocation(latitude: coord.latitude, longitude: coord.longitude))
            if moved < 3000 { return }   // 10 分钟内、移动不到 3km：跳过
        }
        if inFlight {
            let stuck = inFlightSince.map { Date().timeIntervalSince($0) > 15 } ?? false
            if !stuck {
                pendingCoord = coord   // 记下期间新坐标，请求结束后补拉一次
                return
            }
            inFlight = false           // 系统回调丢失时自愈，不让天气永久卡住
        }
        fetch(coord)
    }

    /// 手动强制刷新（设置页「立即刷新」用）
    func refreshNow(latitude: Double, longitude: Double) {
        if inFlight { return }
        fetch(CLLocationCoordinate2D(latitude: latitude, longitude: longitude))
    }

    private func flushPending() {
        guard let p = pendingCoord else { return }
        pendingCoord = nil
        updateIfNeeded(latitude: p.latitude, longitude: p.longitude)
    }

    private func fetch(_ coord: CLLocationCoordinate2D) {
        inFlight = true
        inFlightSince = Date()
        pendingCoord = nil
        let lat = coord.latitude
        let lon = coord.longitude
        guard var comps = URLComponents(string: "https://api.open-meteo.com/v1/forecast") else {
            inFlight = false; inFlightSince = nil; return
        }
        comps.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.4f", lat)),
            URLQueryItem(name: "longitude", value: String(format: "%.4f", lon)),
            URLQueryItem(name: "current", value: "weather_code,temperature_2m,relative_humidity_2m"),
            URLQueryItem(name: "timezone", value: "auto")
        ]
        guard let url = comps.url else { inFlight = false; inFlightSince = nil; return }

        // 【v2.18.61】限流 + 状态回主线程统一更新，消除 inFlight 跨线程竞态
        let request = URLRequest(url: url)
        session.dataTask(with: request) { [weak self] data, _, error in
            guard let self = self else { return }
            DispatchQueue.main.async {
                self.inFlight = false
                self.inFlightSince = nil
                guard error == nil, let data = data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let current = json["current"] as? [String: Any] else {
                    self.flushPending()
                    return
                }

                let code = (current["weather_code"] as? Int) ?? -1
                let temp = (current["temperature_2m"] as? Double).map { Int($0.rounded()) }
                let humidity = (current["relative_humidity_2m"] as? Int) ?? 50
                let kind = Self.map(code: code, humidity: humidity)

                self.code = code
                self.temperature = temp
                self.kind = kind
                self.updatedAt = Date()
                self.lastFetch = Date()
                self.lastCoord = coord
                self.flushPending()
            }
        }.resume()
    }

    /// WMO weather_code -> 滤镜类型
    /// 0 晴, 1 大部晴, 2 局部多云, 3 阴
    /// 45/48 雾（48 为沉积雾凇）
    /// 51-57 毛毛雨, 61-67 雨, 80-82 阵雨, 95-99 雷雨
    /// 71-77 雪, 85-86 阵雪
    /// 沙尘：WMO 无独立编码；用「阴/雾码 + 极低湿度(<25)」近似为沙尘天气
    static func map(code: Int, humidity: Int) -> WeatherKind {
        switch code {
        case 0, 1, 2, 3:
            return .clear
        case 45, 48:
            return humidity < 25 ? .sand : .fog
        case 51, 53, 55, 56, 57, 61, 63, 65, 66, 67, 80, 81, 82, 95, 96, 99:
            return .rain
        case 71, 73, 75, 77, 85, 86:
            return .snow
        default:
            // 其他罕见码（如冰粒）按雾雾处理，避免完全无反馈
            return .fog
        }
    }
}
