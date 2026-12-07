import Foundation
import Combine
import UIKit

enum SpeedUnit: String, CaseIterable, Identifiable {
    case kmh, mph
    var id: String { rawValue }
    var title: String { self == .kmh ? "公里/小时 (km/h)" : "英里/小时 (mph)" }
    var short: String { self == .kmh ? "km/h" : "mph" }
    var locale: Locale { Locale(identifier: "zh_CN") }

    func value(fromKmh v: Double) -> Double {
        self == .kmh ? v : v * 0.621371
    }

    func distance(fromKm km: Double) -> Double {
        self == .kmh ? km : km * 0.621371
    }

    var distanceUnit: String { self == .kmh ? "km" : "mi" }
}

/// 全局设置：单位 / 屏幕常亮
final class AppSettings: ObservableObject {

    static let shared = AppSettings()

    @Published var unit: SpeedUnit {
        didSet {
            UserDefaults.standard.set(unit.rawValue, forKey: "gpstracker.unit")
        }
    }

    @Published var keepAwake: Bool {
        didSet {
            UserDefaults.standard.set(keepAwake, forKey: "gpstracker.keepAwake")
            UIApplication.shared.isIdleTimerDisabled = keepAwake
        }
    }

    /// 仪表盘皮肤（持久化）
    @Published var skin: DialSkin {
        didSet {
            UserDefaults.standard.set(skin.rawValue, forKey: "gpstracker.skin")
        }
    }

    /// 歌词显示开关（持久化）
    @Published var lyricsEnabled: Bool {
        didSet {
            UserDefaults.standard.set(lyricsEnabled, forKey: "gpstracker.lyrics")
        }
    }

    /// 表盘形态：经典 / 雷达 / 数字屏 / 光环（持久化）
    @Published var dialStyle: DialStyle {
        didSet {
            UserDefaults.standard.set(dialStyle.rawValue, forKey: "gpstracker.dialStyle")
        }
    }

    /// 3D 建筑（高楼）：iOS 16+ 用 realistic 渲染，老系统自动降级
    @Published var show3DBuildings: Bool {
        didSet {
            UserDefaults.standard.set(show3DBuildings, forKey: "gpstracker.buildings3d")
        }
    }

    /// 实时路况着色
    @Published var showTraffic: Bool {
        didSet {
            UserDefaults.standard.set(showTraffic, forKey: "gpstracker.traffic")
        }
    }

    /// 地图比例尺
    @Published var showScale: Bool {
        didSet {
            UserDefaults.standard.set(showScale, forKey: "gpstracker.scale")
        }
    }

    private init() {
        let raw = UserDefaults.standard.string(forKey: "gpstracker.unit") ?? SpeedUnit.kmh.rawValue
        unit = SpeedUnit(rawValue: raw) ?? .kmh
        keepAwake = UserDefaults.standard.bool(forKey: "gpstracker.keepAwake")
        let skinRaw = UserDefaults.standard.string(forKey: "gpstracker.skin") ?? DialSkin.classic.rawValue
        skin = DialSkin(rawValue: skinRaw) ?? .classic
        if let lyricsOn = UserDefaults.standard.object(forKey: "gpstracker.lyrics") as? Bool {
            lyricsEnabled = lyricsOn
        } else {
            lyricsEnabled = true
        }
        let styleRaw = UserDefaults.standard.string(forKey: "gpstracker.dialStyle") ?? DialStyle.classic.rawValue
        dialStyle = DialStyle(rawValue: styleRaw) ?? .classic
        if let b = UserDefaults.standard.object(forKey: "gpstracker.buildings3d") as? Bool {
            show3DBuildings = b
        } else {
            show3DBuildings = true
        }
        if let t = UserDefaults.standard.object(forKey: "gpstracker.traffic") as? Bool {
            showTraffic = t
        } else {
            showTraffic = false
        }
        if let s = UserDefaults.standard.object(forKey: "gpstracker.scale") as? Bool {
            showScale = s
        } else {
            showScale = false
        }
    }

    func speedText(_ kmh: Double) -> String {
        String(format: "%.0f", unit.value(fromKmh: kmh))
    }

    func distanceText(_ km: Double) -> String {
        let v = unit.distance(fromKm: km)
        return v < 10 ? String(format: "%.2f", v) : String(format: "%.1f", v)
    }
}
