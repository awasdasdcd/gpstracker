//
//  SkyThemeService.swift
//  GPSTracker
//
//  【v2.18.43】六时段山水天空主题：按本地时间自动切换早晨/日出/白昼/落日/黄昏/夜间，
//  原始素材为原创生成的水墨山水横幅（Resources/sky_*.jpg），叠加在车机地图顶部。
//  支持设置页手动选择时段做预览（manualPeriod，nil=跟随时间自动）。
//

import SwiftUI
import Combine
import Foundation

/// 六时段枚举：rawValue 与持久化值对应
enum SkyPeriod: Int, CaseIterable, Identifiable {
    case morning = 0   // 早晨 05-07
    case sunrise = 1   // 日出 07-09
    case daytime = 2   // 白昼 09-16
    case sunset = 3    // 落日 16-18
    case dusk = 4      // 黄昏 18-20
    case night = 5     // 夜间 20-05

    var id: Int { rawValue }

    /// 素材图片名（Resources 根目录）
    var imageName: String {
        switch self {
        case .morning: return "sky_morning"
        case .sunrise: return "sky_sunrise"
        case .daytime: return "sky_daytime"
        case .sunset:  return "sky_sunset"
        case .dusk:    return "sky_dusk"
        case .night:   return "sky_night"
        }
    }

    var title: String {
        switch self {
        case .morning: return "早晨"
        case .sunrise: return "日出"
        case .daytime: return "白昼"
        case .sunset:  return "落日"
        case .dusk:    return "黄昏"
        case .night:   return "夜间"
        }
    }

    var icon: String {
        switch self {
        case .morning: return "sunrise.fill"
        case .sunrise: return "sun.and.horizon.fill"
        case .daytime: return "sun.max.fill"
        case .sunset:  return "sunset.fill"
        case .dusk:    return "moonrise.fill"
        case .night:   return "moon.stars.fill"
        }
    }

    /// 时段区间文案
    var timeRange: String {
        switch self {
        case .morning: return "05:00–07:00"
        case .sunrise: return "07:00–09:00"
        case .daytime: return "09:00–16:00"
        case .sunset:  return "16:00–18:00"
        case .dusk:    return "18:00–20:00"
        case .night:   return "20:00–05:00"
        }
    }

    /// 该时段主题色（用于设置页预览选中态/文字色调）
    var tint: Color {
        switch self {
        case .morning: return Color(red: 0.62, green: 0.82, blue: 0.85)
        case .sunrise: return Color(red: 1.0, green: 0.72, blue: 0.38)
        case .daytime: return Color(red: 0.25, green: 0.62, blue: 0.95)
        case .sunset:  return Color(red: 0.98, green: 0.48, blue: 0.28)
        case .dusk:    return Color(red: 0.62, green: 0.36, blue: 0.78)
        case .night:   return Color(red: 0.20, green: 0.32, blue: 0.62)
        }
    }

    /// 按小时推断所属时段
    static func period(forHour hour: Int) -> SkyPeriod {
        switch hour {
        case 5..<7:   return .morning
        case 7..<9:   return .sunrise
        case 9..<16:  return .daytime
        case 16..<18: return .sunset
        case 18..<20: return .dusk
        default:      return .night   // 20:00–05:00
        }
    }
}

/// 六时段主题单例：提供当前生效时段 + 手动覆盖
final class SkyThemeService: ObservableObject {
    static let shared = SkyThemeService()

    /// 手动选择的时段（nil=自动跟随本地时间）；持久化
    @Published var manualPeriod: SkyPeriod? {
        didSet {
            if let p = manualPeriod {
                UserDefaults.standard.set(p.rawValue, forKey: "gpstracker.skyPeriod")
            } else {
                UserDefaults.standard.removeObject(forKey: "gpstracker.skyPeriod")
            }
        }
    }

    /// 定时刷新节拍（每 60 秒），驱动自动时段到点切换时视图重绘
    @Published var tick: Int = 0
    private var timer: Timer?

    /// 当前生效时段（手动优先，否则按本地时间）；读 tick 以确保定时重绘
    var effectivePeriod: SkyPeriod {
        _ = tick
        if let m = manualPeriod { return m }
        let h = Calendar.current.component(.hour, from: Date())
        return SkyPeriod.period(forHour: h)
    }

    func startTicking() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            self?.tick += 1
        }
    }

    /// 当前时段是否自动（供 UI 显示）
    var isAuto: Bool { manualPeriod == nil }

    private init() {
        if let raw = UserDefaults.standard.object(forKey: "gpstracker.skyPeriod") as? Int,
           let p = SkyPeriod(rawValue: raw) {
            manualPeriod = p
        } else {
            manualPeriod = nil
        }
    }

    /// 恢复自动跟随
    func useAuto() { manualPeriod = nil }

    /// 加载时段图片（Bundle 根目录 jpg）
    static func image(for period: SkyPeriod) -> UIImage? {
        if let img = UIImage(named: period.imageName) { return img }
        if let url = Bundle.main.url(forResource: period.imageName, withExtension: "jpg"),
           let img = UIImage(contentsOfFile: url.path) { return img }
        return nil
    }

    // MARK: - 【v2.18.61】按经纬度估算日出日落，日夜地图不再固定 18:00–06:00

    /// NOAA 简化日照公式：返回本地钟点的日出/日落小时数；无效坐标或极昼极夜回退 6/18。
    /// 纯本地计算，无网络、无额外权限。
    static func daylightWindow(latitude: Double, longitude: Double, date: Date = Date()) -> (sunrise: Double, sunset: Double) {
        let cal = Calendar.current
        guard latitude.isFinite, longitude.isFinite, abs(latitude) <= 66.0,
              let dayOfYear = cal.ordinality(of: .day, in: .year, for: date) else {
            return (6, 18)
        }
        let gamma = 2 * Double.pi / 365.0 * Double(dayOfYear - 1)
        let eqtime = 229.18 * (0.000075 + 0.001868 * cos(gamma) - 0.032077 * sin(gamma)
                               - 0.014615 * cos(2 * gamma) - 0.040849 * sin(2 * gamma))
        let decl = 0.006918 - 0.399912 * cos(gamma) + 0.070257 * sin(gamma)
                   - 0.006758 * cos(2 * gamma) + 0.000907 * sin(2 * gamma)
                   - 0.002697 * cos(3 * gamma) + 0.00148 * sin(3 * gamma)
        let latRad = latitude * Double.pi / 180.0
        let zenith = 90.833 * Double.pi / 180.0
        let cosHA = cos(zenith) / (cos(latRad) * cos(decl)) - tan(latRad) * tan(decl)
        guard cosHA >= -1, cosHA <= 1 else { return (6, 18) }
        let haDeg = acos(cosHA) * 180.0 / Double.pi
        // 太阳时角 → 本地时区钟点：LT = UTC + tzHours，UTC = 12 ± H0/15 - longitude/15 - eqtime/60
        let tzHours = Double(TimeZone.current.secondsFromGMT(for: date)) / 3600.0
        let correction = 60.0 * tzHours - 4.0 * longitude
        let sunrise = (720.0 - 4.0 * haDeg - eqtime + correction) / 60.0
        let sunset  = (720.0 + 4.0 * haDeg - eqtime + correction) / 60.0
        return (min(max(sunrise, 3), 10), min(max(sunset, 14), 22))
    }

    /// 地图/行车电脑统一日夜判定：强制夜间优先；有效坐标按日照±30分钟，否则回退 18–06
    static func isNighttime(latitude: Double? = nil, longitude: Double? = nil, date: Date = Date()) -> Bool {
        if (UserDefaults.standard.object(forKey: "gpstracker.forceNightMap") as? Bool) ?? false { return true }
        let cal = Calendar.current
        let hour = Double(cal.component(.hour, from: date)) + Double(cal.component(.minute, from: date)) / 60.0
        guard let lat = latitude, let lng = longitude,
              lat.isFinite, lng.isFinite,
              abs(lat) > 0.01 || abs(lng) > 0.01 else {
            return hour >= 18 || hour < 6
        }
        let (sr, ss) = daylightWindow(latitude: lat, longitude: lng, date: date)
        return hour < sr - 0.5 || hour > ss + 0.5
    }

    /// 【v2.18.46】卡通皮肤天空：白天/夜间两张原创卡通云图，按时段映射
    static func cuteImage(for period: SkyPeriod) -> UIImage? {
        let name = (period == .night || period == .dusk) ? "cute_sky_night" : "cute_sky_day"
        if let img = UIImage(named: name) { return img }
        if let url = Bundle.main.url(forResource: name, withExtension: "jpg"),
           let img = UIImage(contentsOfFile: url.path) { return img }
        return nil
    }
}
