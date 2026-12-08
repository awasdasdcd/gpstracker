import Foundation
import SwiftUI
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

/// 音乐盘封面风格（移植自换肤预览台第③层）
enum MusicFace: String, CaseIterable, Identifiable, Equatable {
    case cover   // 原生封面 / 音符
    case vinyl   // 黑胶唱片纹
    case wave    // 全息声波柱

    var id: String { rawValue }
    var name: String {
        switch self {
        case .cover: return "原生封面"
        case .vinyl: return "黑胶唱片"
        case .wave:  return "全息声波"
        }
    }
    var icon: String {
        switch self {
        case .cover: return "photo"
        case .vinyl: return "record.circle"
        case .wave:  return "waveform"
        }
    }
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

    /// 氛围遮罩皮肤（持久化）：铺在地图之上、双盘之下的盘外暗区氛围
    @Published var atmosphere: AtmosphereSkin {
        didSet {
            UserDefaults.standard.set(atmosphere.rawValue, forKey: "gpstracker.atmosphere")
        }
    }

    /// 音乐盘封面风格（持久化）
    @Published var musicFace: MusicFace {
        didSet {
            UserDefaults.standard.set(musicFace.rawValue, forKey: "gpstracker.musicFace")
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

    /// 天气滤镜（雨/雪/雾/沙尘，按实时天气自动切换）
    @Published var weatherFilterEnabled: Bool {
        didSet {
            UserDefaults.standard.set(weatherFilterEnabled, forKey: "gpstracker.weatherFilter")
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
        let atmoRaw = UserDefaults.standard.string(forKey: "gpstracker.atmosphere") ?? AtmosphereSkin.none.rawValue
        atmosphere = AtmosphereSkin(rawValue: atmoRaw) ?? .none
        let faceRaw = UserDefaults.standard.string(forKey: "gpstracker.musicFace") ?? MusicFace.cover.rawValue
        musicFace = MusicFace(rawValue: faceRaw) ?? .cover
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
        if let w = UserDefaults.standard.object(forKey: "gpstracker.weatherFilter") as? Bool {
            weatherFilterEnabled = w
        } else {
            weatherFilterEnabled = true
        }
    }

    /// 成套预设（移植自换肤预览台 PRESETS）：一键套用四层配色与形态
    enum Preset: String, CaseIterable, Identifiable {
        case cyber, classic, blossom, holo
        var id: String { rawValue }
        var name: String {
            switch self {
            case .cyber:   return "青蓝科技"
            case .classic: return "暖金经典"
            case .blossom: return "粉紫萌系"
            case .holo:    return "紫蓝全息"
            }
        }
        var swatch: Color {
            switch self {
            case .cyber:   return Color(red: 0.22, green: 0.88, blue: 0.84)
            case .classic: return Color(red: 0.78, green: 0.64, blue: 0.35)
            case .blossom: return Color(red: 1.0, green: 0.45, blue: 0.75)
            case .holo:    return Color(red: 0.65, green: 0.55, blue: 0.98)
            }
        }
    }

    /// 实时生效的调色板：若用户通过网址加载了自定义皮肤，优先用它的配色，
    /// 缺失字段回退到内置皮肤。这样视图层无需区分内置/自定义。
    /// 【v2.0.3 排除法诊断开关】true=临时忽略网址皮肤配色，只用内置皮肤色。
    /// 皮肤数据与设置 UI 完全不变，仅不让自定义 Color 进入首屏视图树，
    /// 用于验证 swift_dynamicCast 首帧崩溃是否来自自定义皮肤注入。
    private static let diagnosticIgnoreCustomSkin = true

    var effectivePalette: SkinPalette {
        let base = skin.palette
        if Self.diagnosticIgnoreCustomSkin { return base }
        guard let c = CustomSkinManager.shared.skin else { return base }
        return SkinPalette(
            bezel: CustomSkin.color(c.dialFace.first, fallback: base.bezel),
            bezelGlow: CustomSkin.color(c.accent.isEmpty ? nil : c.accent, fallback: base.bezelGlow),
            rim: CustomSkin.color(c.dialArc.isEmpty ? nil : c.dialArc, fallback: base.rim),
            tick: CustomSkin.color(c.dialTick.isEmpty ? nil : c.dialTick, fallback: base.tick),
            bigNum: CustomSkin.color(c.dialBig.isEmpty ? nil : c.dialBig, fallback: base.bigNum),
            unit: CustomSkin.color(c.dialUnit.isEmpty ? nil : c.dialUnit, fallback: base.unit),
            needle: CustomSkin.color(c.needle.isEmpty ? nil : c.needle, fallback: base.needle),
            battery: CustomSkin.color(c.accent.isEmpty ? nil : c.accent, fallback: base.battery),
            cardBg: CustomSkin.color(c.musicCard.first, fallback: base.cardBg),
            accent: CustomSkin.color(c.accent.isEmpty ? nil : c.accent, fallback: base.accent)
        )
    }

    func applyPreset(_ p: Preset) {
        switch p {
        case .cyber:
            skin = .cyber; dialStyle = .arc; atmosphere = .cyber; musicFace = .wave
        case .classic:
            skin = .amber; dialStyle = .classic; atmosphere = .amber; musicFace = .cover
        case .blossom:
            skin = .anime; dialStyle = .dual; atmosphere = .sakura; musicFace = .vinyl
        case .holo:
            skin = .neonGrid; dialStyle = .hud; atmosphere = .midnight; musicFace = .wave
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
