import Foundation
import CoreLocation
import Combine

/// 道路名反查：给「仪表内车道级」提供当前道路名称。
///
/// 说明：真正的车道级导航需要高德导航 SDK 的路径引导数据（当前 App 是巡航模式，
/// 没有路径规划，拿不到逐车道转向）。这里做轻量版车道级：反查当前道路名，
/// 配合表盘内的车道参考条，让仪表本身就带导航信息，而不是只有一块表。
final class RoadService: ObservableObject {

    static let shared = RoadService()

    /// 当前道路名（如「姚村镇府前街」），空字符串表示还没拿到
    @Published private(set) var roadName: String = ""
    /// 道路等级描述（主干道 / 次干道 / 其他）
    @Published private(set) var roadKind: String = ""

    private let geocoder = CLGeocoder()
    private var last: CLLocation?
    private var busy = false

    private init() {}

    /// 每移动 50m 反查一次，避免频繁打 Apple 地理编码接口
    func update(_ loc: CLLocation) {
        guard loc.horizontalAccuracy >= 0, loc.horizontalAccuracy < 60 else { return }
        if let p = last, loc.distance(from: p) < 50 { return }
        guard !busy else { return }

        busy = true
        last = loc
        geocoder.reverseGeocodeLocation(loc) { [weak self] places, _ in
            guard let self = self else { return }
            self.busy = false
            guard let place = places?.first else { return }
            let name = Self.bestName(place)
            DispatchQueue.main.async {
                if self.roadName != name { self.roadName = name }
                let kind = Self.kindText(place)
                if self.roadKind != kind { self.roadKind = kind }
            }
        }
    }

    private static func bestName(_ p: CLPlacemark) -> String {
        if let t = p.thoroughfare, !t.isEmpty { return t }
        if let n = p.name, !n.isEmpty { return n }
        if let a = p.subLocality, !a.isEmpty { return a }
        return ""
    }

    private static func kindText(_ p: CLPlacemark) -> String {
        if let d = p.subThoroughfare, !d.isEmpty { return "街道" }
        if let a = p.areasOfInterest?.first, !a.isEmpty { return a }
        return "道路"
    }

    func reset() {
        geocoder.cancelGeocode()
        busy = false
        last = nil
        roadName = ""
        roadKind = ""
    }
}
