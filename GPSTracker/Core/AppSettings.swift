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

/// 【v2.18.6】地图底图类型。rawValue 对应高德 MAMapType 常量：
/// 0=标准(白天) 1=卫星 2=夜间标准；"auto"(-1)=跟随日夜自动切标准/夜间。
/// 【v2.18.42】satellite3D(3)=卫星影像 + 强制 3D 立体楼，视觉效果最佳。
enum MapTypeMode: Int, CaseIterable, Identifiable {
    case auto = -1
    case standard = 0
    case satellite = 1
    case night = 2
    case satellite3D = 3
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .auto: return "自动"
        case .standard: return "标准"
        case .satellite: return "卫星"
        case .night: return "夜间"
        case .satellite3D: return "卫星3D"
        }
    }
    /// 【v2.18.42】该模式是否强制开启 3D 立体建筑（卫星影像叠楼效果最佳）
    var forces3DBuildings: Bool { self == .satellite3D }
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

    /// 【v2.11.5】皮肤重绘令牌：皮肤值实际存放在 CustomSkinManager，而表盘视图观察的是本对象。
    /// 皮肤导入后自增此值，强制所有观察 settings 的视图重算（配色/特效/装饰/壁纸即时生效）。
    @Published var skinVersion: Int = 0

    @Published var unit: SpeedUnit {
        didSet {
            UserDefaults.standard.set(unit.rawValue, forKey: "gpstracker.unit")
            if Self.ready { PerformanceService.shared.refreshUnit() }
        }
    }

    /// 【v2.18.5】速度校准总开关：补偿 GPS 地速与车机轮速的系统性偏差（默认关）
    @Published var speedCalEnabled: Bool {
        didSet { UserDefaults.standard.set(speedCalEnabled, forKey: "gpstracker.speedCalEnabled") }
    }
    /// 校准倍率 0.90~1.10（1.0=不缩放），用于修「稳定偏高/偏低固定百分比」
    @Published var speedCalFactor: Double {
        didSet { UserDefaults.standard.set(speedCalFactor, forKey: "gpstracker.speedCalFactor") }
    }
    /// 校准偏移 -10~+10 km/h，叠加在倍率之后，用于修「固定差几 km/h」
    @Published var speedCalOffset: Double {
        didSet { UserDefaults.standard.set(speedCalOffset, forKey: "gpstracker.speedCalOffset") }
    }

    /// 【v2.18.20 优化③】分段校准开关：开启后用「低速/高速两锚点」分段线性曲线，
    /// 可修正"低速准、高速偏"这类单一倍率无法覆盖的非线性系统偏差。
    @Published var speedCalCurveEnabled: Bool {
        didSet { UserDefaults.standard.set(speedCalCurveEnabled, forKey: "gpstracker.speedCalCurveEnabled") }
    }
    /// 表盘显示 40km/h 时的真实速度（锚点一），范围 30~50
    @Published var speedCalLowReal: Double {
        didSet { UserDefaults.standard.set(speedCalLowReal, forKey: "gpstracker.speedCalLowReal") }
    }
    /// 表盘显示 100km/h 时的真实速度（锚点二），范围 80~120
    @Published var speedCalHighReal: Double {
        didSet { UserDefaults.standard.set(speedCalHighReal, forKey: "gpstracker.speedCalHighReal") }
    }

    /// 对源头速度应用校准：速度为 0 时原样返回（静止不蹦数），上限 260。
    /// - 分段模式：以 (0,0)、(40,lowReal)、(100,highReal) 三点分段线性插值，高速段按斜率延伸；
    /// - 线性模式（原方案）：先乘倍率再加偏移。
    func calibratedSpeed(_ kmh: Double) -> Double {
        guard speedCalEnabled, kmh > 0 else { return kmh }
        let out: Double
        if speedCalCurveEnabled {
            let a: Double = 40, b: Double = 100
            let ra = speedCalLowReal, rb = speedCalHighReal
            if kmh <= a {
                // 0→40 段：按低速锚点比例缩放
                out = kmh * (ra / a)
            } else if kmh <= b {
                // 40→100 段：两点线性插值
                out = ra + (kmh - a) * ((rb - ra) / (b - a))
            } else {
                // >100 段：沿用 40-100 段斜率延伸
                out = rb + (kmh - b) * ((rb - ra) / (b - a))
            }
        } else {
            out = kmh * speedCalFactor + speedCalOffset
        }
        return min(260, max(0, out))
    }

    @Published var keepAwake: Bool {
        didSet {
            UserDefaults.standard.set(keepAwake, forKey: "gpstracker.keepAwake")
            UIApplication.shared.isIdleTimerDisabled = keepAwake
        }
    }

    /// 【v2.18.24】后台定位续里程开关（默认关，因后台持续定位耗电）。
    /// 开启后请求 Always 权限并在锁屏/切 App 后继续记录里程；巨魔环境需保活配合。
    @Published var backgroundLocationEnabled: Bool {
        didSet { UserDefaults.standard.set(backgroundLocationEnabled, forKey: "gpstracker.bgLocation") }
    }

    /// 【v2.18.24】油耗估算：百公里油耗 (L/100km)，0 表示未设置。
    @Published var fuelConsumption: Double {
        didSet { UserDefaults.standard.set(fuelConsumption, forKey: "gpstracker.fuelConsumption") }
    }
    /// 油价 (元/升)，0 表示未设置。
    @Published var fuelPrice: Double {
        didSet { UserDefaults.standard.set(fuelPrice, forKey: "gpstracker.fuelPrice") }
    }
    /// 油耗估算总开关（默认关，需先填好油耗与油价）。
    @Published var fuelCalcEnabled: Bool {
        didSet { UserDefaults.standard.set(fuelCalcEnabled, forKey: "gpstracker.fuelCalcEnabled") }
    }

    /// 【v2.18.60】手动限速兜底：巡航未识别到限速（无摄像头/巡航未开）时的超速判断基准。
    @Published var manualSpeedLimitEnabled: Bool {
        didSet { UserDefaults.standard.set(manualSpeedLimitEnabled, forKey: "gpstracker.manualLimitOn") }
    }
    /// 手动限速值（km/h），默认 80。
    @Published var manualSpeedLimit: Int {
        didSet { UserDefaults.standard.set(manualSpeedLimit, forKey: "gpstracker.manualLimit") }
    }

    /// 【v2.18.25 省电】静止时降定位功耗（默认开）。静止约20秒后降精度+停罗盘，
    /// 移动/起步立即恢复全速，不影响速度与静止判定。
    @Published var lowPowerWhenStill: Bool {
        didSet { UserDefaults.standard.set(lowPowerWhenStill, forKey: "gpstracker.lowPowerStill") }
    }
    /// 【v2.18.25】GPS 信号弱提示开关（默认开）。信号差时表盘顶部主动提示。
    @Published var signalWarnEnabled: Bool {
        didSet { UserDefaults.standard.set(signalWarnEnabled, forKey: "gpstracker.signalWarn") }
    }

    /// 初始化完成标记：避免 init 读档时的 didSet 提前实例化 LocationService
    private static var ready = false

    /// 【v2.18.52 旧系统流畅】流畅模式（默认按系统版本自动开：iOS 15/16 开，iOS 17+ 关）。
    /// 降低 GPS/航向采样与界面发布频率、动画限帧、去毛玻璃，减轻旧设备 SwiftUI/Canvas 卡顿。
    @Published var smoothPerformanceEnabled: Bool {
        didSet {
            UserDefaults.standard.set(smoothPerformanceEnabled, forKey: "gpstracker.smoothPerf")
            // 【v2.18.58】切换流畅模式即时生效：同步更新定位精度与 CoreMotion 采样率，无需重启 App
            if Self.ready { LocationService.shared.refreshPerformanceMode() }
        }
    }

    /// 【v2.18.70】特效档位：0=简洁（零动态层）、1=标准（默认，去重复光效+雨雪去重）、
    /// 2=全开（保留旧版全部流光与满密度粒子）。纯渲染收敛，不改定位、里程与仪表布局。
    @Published var effectLevel: Int {
        didSet {
            effectLevel = min(max(effectLevel, 0), 2)
            UserDefaults.standard.set(effectLevel, forKey: "gpstracker.effectLevel")
            if Self.ready { skinVersion += 1 }
        }
    }
    /// 兼容旧开关：v2.18.68 的「特效总静默」已升级为三档，简洁档即原静默。
    var effectsMuted: Bool { effectLevel == 0 }
    /// 简洁档：关闭所有动态特效层（底衬、开窗、表盘与限速环不受影响）
    var isMinimalFx: Bool { effectLevel == 0 }
    /// 全开档：补回车速流光环与盘缘泛光，粒子密度放宽、帧率不随流畅模式降档
    var isFullFx: Bool { effectLevel == 2 }

    /// 【v2.18.70】装饰动画统一帧间隔：简洁档无需轮询；标准档沿用流畅模式 12fps / 其余 24fps；
    /// 全开档固定 24fps。所有 12 处 TimelineView 统一读取，避免多层各自满帧拖慢旧机。
    static var effectFrameInterval: TimeInterval {
        if shared.isFullFx { return 1.0 / 24.0 }
        return shared.smoothPerformanceEnabled ? 1.0 / 12.0 : 1.0 / 24.0
    }
    /// 粒子密度倍率：标准档在流畅模式减半；全开档 1.25×；简洁档 0
    static var effectParticleScale: Double {
        if shared.isMinimalFx { return 0 }
        if shared.isFullFx { return 1.25 }
        return shared.smoothPerformanceEnabled ? 0.5 : 1.0
    }

    /// 旧系统判定：iOS 15/16 上 SwiftUI Canvas 合成与毛玻璃明显更慢
    static var isLegacySystem: Bool {
        if #available(iOS 17.0, *) { return false }
        return true
    }

    /// 【v2.18.31】苹果车机风主题：一键切换浅色盘面 + 顶部时间温度 + 底部状态栏 + 氛围光环随封面变色。
    /// 开启时覆盖 skin 配色与 isLightSkin（纯视觉，不改测速）。默认关，避免改变老用户体验。
    @Published var carMachineEnabled: Bool {
        didSet { UserDefaults.standard.set(carMachineEnabled, forKey: "gpstracker.carMachine") }
    }

    /// 【v2.18.43】六时段山水天空主题：车机地图顶部叠加随时段变化的山水横幅。默认开。
    @Published var skyThemeEnabled: Bool {
        didSet { UserDefaults.standard.set(skyThemeEnabled, forKey: "gpstracker.skyTheme") }
    }

    /// 【v2.18.45】天空强度：0=淡雅(默认,不挡POI) 1=标准 2=浓郁。老用户升级无此 key → 默认淡雅。
    @Published var skyThemeIntensity: Int {
        didSet { UserDefaults.standard.set(skyThemeIntensity, forKey: "gpstracker.skyIntensity") }
    }

    /// 【v2.18.46】原创卡通可爱皮肤：橘猫车标 + 卡通云朵天空 + 奶油橘配色。
    /// 【v2.18.50】改为独立生效（不再依赖苹果车机风），默认开。
    @Published var cuteSkinEnabled: Bool {
        didSet { UserDefaults.standard.set(cuteSkinEnabled, forKey: "gpstracker.cuteSkin") }
    }

    /// 【v2.18.50】卡通可爱皮肤主题（3 套）：橘猫奶油 / 水豚青草 / 兔子蜜桃
    @Published var cuteSkinStyle: CuteSkinStyle {
        didSet { UserDefaults.standard.set(cuteSkinStyle.rawValue, forKey: "gpstracker.cuteStyle") }
    }

    /// 【v2.18.63】信息优先·驾驶专用布局：全屏地图 + 高对比大数字车速盘 + 限速环，
    /// 收敛天空层、装饰层、季节/粒子特效与光环，让驾驶信息一眼可读（旧机也更顺）。
    /// 只做渲染短路，不改用户已保存的可爱皮肤 / 车机风 / 天空等设置，关掉即原样恢复。
    @Published var focusDriveEnabled: Bool {
        didSet {
            UserDefaults.standard.set(focusDriveEnabled, forKey: "gpstracker.focusDrive")
            skinVersion += 1
        }
    }

    /// 【v2.18.63】导航态融合收敛：进入高德导航后自动隐藏自建装饰/天空/特效层，
    /// 让高德导航与车速融合成一个专注界面；退出导航自动恢复。默认开。
    @Published var navConvergeEnabled: Bool {
        didSet {
            UserDefaults.standard.set(navConvergeEnabled, forKey: "gpstracker.navConverge")
            skinVersion += 1
        }
    }

    /// 【v2.18.65】挡风玻璃 HUD：纯黑全屏 + 单个超粗镜像大字，放仪表台经前挡反射读数；
    /// 自动常亮并拉满亮度，退出后恢复原亮度与休眠设置。
    @Published var hudMirrorEnabled: Bool {
        didSet {
            UserDefaults.standard.set(hudMirrorEnabled, forKey: "gpstracker.hudMirror")
            skinVersion += 1
        }
    }

    /// 【v2.18.65】速度自适应信息密度：高速(≥80)自动收敛装饰/音乐/天气只留核心，
    /// 低速/停车(<20)自动展开辅助信息；异常（超速/弱信号）始终前置。
    @Published var adaptiveDensityEnabled: Bool {
        didSet {
            UserDefaults.standard.set(adaptiveDensityEnabled, forKey: "gpstracker.adaptiveDensity")
            skinVersion += 1
        }
    }

    /// 【v2.18.66】挡风玻璃 HUD 参数：镜像/正读、配色、字号、垂直位置、限速角标。
    /// 手机平放仪表台靠前挡反射时开镜像；支架竖立直视时关镜像。
    @Published var hudMirrorText: Bool {
        didSet { UserDefaults.standard.set(hudMirrorText, forKey: "gpstracker.hudMirrorText") }
    }
    /// HUD 大字配色：0=纯白 1=琥珀（夜间低眩光） 2=冷绿（反射式 HUD 常用）
    @Published var hudColorMode: Int {
        didSet { UserDefaults.standard.set(hudColorMode, forKey: "gpstracker.hudColorMode") }
    }
    /// HUD 字号档位：0=标准 1=大 2=特大
    @Published var hudSizeStep: Int {
        didSet { UserDefaults.standard.set(hudSizeStep, forKey: "gpstracker.hudSizeStep") }
    }
    /// HUD 大字垂直偏移（-0.15 ~ +0.15，按屏高比例），适配不同车型挡风玻璃高度
    @Published var hudVerticalOffset: Double {
        didSet { UserDefaults.standard.set(hudVerticalOffset, forKey: "gpstracker.hudVOffset") }
    }
    /// HUD 顶部限速小角标（不镜像，避免重影）
    @Published var hudShowLimit: Bool {
        didSet { UserDefaults.standard.set(hudShowLimit, forKey: "gpstracker.hudShowLimit") }
    }

    /// HUD 大字主色（超速由视图强制转红）
    var hudPrimaryColor: Color {
        switch hudColorMode {
        case 1: return Color(red: 1.0, green: 0.74, blue: 0.30)   // 琥珀
        case 2: return Color(red: 0.42, green: 0.96, blue: 0.60)   // 冷绿
        default: return .white
        }
    }

    /// 信息优先模式专用高对比配色（深底 + 白字 + 青绿强调，强日光下仍清晰）
    var focusDrivePalette: SkinPalette {
        SkinPalette(bezel: SafeColor.make("#0d141a", fallback: .black),
                    bezelGlow: SafeColor.make("#3ee0c8", fallback: Theme.cyan),
                    rim: SafeColor.make("#3ee0c8", fallback: Theme.cyan),
                    tick: SafeColor.make("#7a8f9e", fallback: .gray),
                    bigNum: .white,
                    unit: SafeColor.make("#a9c2d0", fallback: .white),
                    needle: SafeColor.make("#3ee0c8", fallback: Theme.cyan),
                    battery: SafeColor.make("#3ee0c8", fallback: Theme.cyan),
                    cardBg: SafeColor.make("#0d141a", fallback: .black),
                    accent: SafeColor.make("#3ee0c8", fallback: Theme.cyan))
    }

    /// 根据里程计算油费（元）。未开启或参数未设置返回 nil。
    func fuelCost(forKm km: Double) -> Double? {
        guard fuelCalcEnabled, fuelConsumption > 0, fuelPrice > 0, km > 0 else { return nil }
        return km / 100.0 * fuelConsumption * fuelPrice
    }
    /// 根据里程计算油耗量（升）。
    func fuelLiters(forKm km: Double) -> Double? {
        guard fuelCalcEnabled, fuelConsumption > 0, km > 0 else { return nil }
        return km / 100.0 * fuelConsumption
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

    /// 【v2.1.3】歌词字号档位：0=标准 1=大 2=特大
    @Published var lyricSizeStep: Int {
        didSet { UserDefaults.standard.set(lyricSizeStep, forKey: "gpstracker.lyricSizeStep") }
    }
    /// 【v2.1.3】歌词彩色字开关：当前行按彩虹渐变上色
    @Published var lyricRainbow: Bool {
        didSet { UserDefaults.standard.set(lyricRainbow, forKey: "gpstracker.lyricRainbow") }
    }
    /// 【v2.1.3】歌词跑马灯开关：长句单行横向滚动
    /// 【v2.2.9】默认关闭——跑马灯会把长句滚动显示成"重复"，改用彩色静态直显
    @Published var lyricMarquee: Bool {
        didSet { UserDefaults.standard.set(lyricMarquee, forKey: "gpstracker.lyricMarquee") }
    }

    /// 【v2.2.9】歌词延迟档位：0=准时 1=略迟(0.35s) 2=更迟(0.8s)。
    /// 让歌词比音乐进度稍晚切换，避免"抢拍"和刚显示就跳走的重复感。
    @Published var lyricDelayStep: Int {
        didSet { UserDefaults.standard.set(lyricDelayStep, forKey: "gpstracker.lyricDelayStep") }
    }

    /// 【v2.2.9】音乐盘边框样式：0=无 1=经典描边 2=音律跳动（随节拍脉动的声波环）
    @Published var musicFrameStyle: Int {
        didSet { UserDefaults.standard.set(musicFrameStyle, forKey: "gpstracker.musicFrameStyle") }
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

    /// 【v2.18.57】地图视野远近：0=近(17.8) / 1=标准(16.5) / 2=远(15.2)
    /// high zoom=更近；标准档默认拉远约 3 倍，巡航能提前看到路口与拥堵。
    @Published var mapViewRange: Int {
        didSet { UserDefaults.standard.set(mapViewRange, forKey: "gpstracker.mapViewRange") }
    }
    /// 当前档位对应的高德基准 zoomLevel（3~20，越小视野越广）
    var mapDefaultZoom: Float {
        let table: [Float] = [17.8, 16.5, 15.2]
        return table[min(max(mapViewRange, 0), table.count - 1)]
    }

    /// 【v2.18.56】POI 标注（商铺/学校/景点等兴趣点图标）：驾驶时可关闭让路网更清爽
    @Published var showPOI: Bool {
        didSet {
            UserDefaults.standard.set(showPOI, forKey: "gpstracker.showPOI")
        }
    }

    /// 【v2.18.6】地图类型：标准(跟随日夜自动浅/暗) / 卫星图 / 夜间暗色（卫星仅高德有效，Apple 降级为 standard）
    @Published var mapTypeMode: MapTypeMode {
        didSet { UserDefaults.standard.set(mapTypeMode.rawValue, forKey: "gpstracker.mapTypeMode") }
    }
    /// 【v2.18.6】动态跟车视角：高速镜头拉远（看得远）、低速拉近（看得细）
    /// 【v2.18.58】默认开：让 v2.18.57 的高速动态拉远真正生效，老用户一次性迁移；手动关闭后永久尊重
    @Published var dynamicFollowView: Bool {
        didSet { UserDefaults.standard.set(dynamicFollowView, forKey: "gpstracker.dynamicFollowView") }
    }
    /// 【v2.18.6】路口放大图：复杂路口高德原生放大图，默认开（布局C原先关闭）
    @Published var showCrossView: Bool {
        didSet { UserDefaults.standard.set(showCrossView, forKey: "gpstracker.showCrossView") }
    }
    /// 【v2.18.6】导航原生速度浮层：默认关（我们用自绘表盘），可开作对照/备用
    @Published var showNativeSpeedView: Bool {
        didSet { UserDefaults.standard.set(showNativeSpeedView, forKey: "gpstracker.showNativeSpeedView") }
    }

    /// 【v2.18.11】地图页行车电脑 HUD：米白表盘 + 红针 + 左右数据分列，默认开
    @Published var speedComputerEnabled: Bool {
        didSet { UserDefaults.standard.set(speedComputerEnabled, forKey: "gpstracker.speedComputerEnabled") }
    }

    /// 天气滤镜（雨/雪/雾/沙尘，按实时天气自动切换）
    @Published var weatherFilterEnabled: Bool {
        didSet {
            UserDefaults.standard.set(weatherFilterEnabled, forKey: "gpstracker.weatherFilter")
        }
    }

    /// 【v2.18.0】四季场景特效总开关：飞花/落雨/落叶/落雪铺在表盘上，默认开
    @Published var seasonEffectEnabled: Bool {
        didSet { UserDefaults.standard.set(seasonEffectEnabled, forKey: "gpstracker.seasonFxEnabled") }
    }
    /// 【v2.18.0】四季特效档位：auto=默认(按当前皮肤自动匹配) / blossom / rain / leaf / snow / off
    @Published var seasonEffect: SeasonEffect {
        didSet { UserDefaults.standard.set(seasonEffect.rawValue, forKey: "gpstracker.seasonEffect") }
    }

    // MARK: - 【v2.18.4】拖动/缩放流畅度：拖动中暂缓落盘，结束时一次性写入
    /// 拖动/缩放进行中为 true。期间 dial* / windowScale 的 didSet 只更新内存值（UI 仍实时跟手），
    /// 不逐帧写 UserDefaults；手势结束时调用 commitDialTransforms() 统一落盘，避免每帧 IO 卡顿。
    var isLiveTransforming = false
    private func persistDial(_ value: Double, _ key: String) {
        if !isLiveTransforming { UserDefaults.standard.set(value, forKey: key) }
    }
    /// 手势结束：结束拖动态并把当前所有变换值一次性写入磁盘。
    func commitDialTransforms() {
        guard isLiveTransforming else { return }
        isLiveTransforming = false
        let d = UserDefaults.standard
        d.set(dialScale, forKey: "gpstracker.dialScale")
        d.set(dialOffsetY, forKey: "gpstracker.dialOffsetY")
        d.set(dialOffsetX, forKey: "gpstracker.dialOffsetX")
        d.set(dialRightOffsetX, forKey: "gpstracker.dialRightOffsetX")
        d.set(dialRightOffsetY, forKey: "gpstracker.dialRightOffsetY")
        d.set(windowScale, forKey: "gpstracker.windowScale")
    }

    /// 表盘缩放比例（v2.0.5：盘上捏合调节，0.55~1.35，1.0=原始大小）
    @Published var dialScale: Double {
        didSet { persistDial(dialScale, "gpstracker.dialScale") }
    }
    /// 表盘整体垂直偏移（v2.0.5：盘上拖动调节，负=上移，正=下移，单位=屏高比例）
    @Published var dialOffsetY: Double {
        didSet { persistDial(dialOffsetY, "gpstracker.dialOffsetY") }
    }
    /// 左盘（车速）水平偏移（v2.1.2：盘上左右拖动调节，负=左移，正=右移，单位=屏宽比例）
    @Published var dialOffsetX: Double {
        didSet { persistDial(dialOffsetX, "gpstracker.dialOffsetX") }
    }

    /// 【v2.1.3】右盘（音乐）独立水平偏移：与左盘分开拖动，负=左移，正=右移
    @Published var dialRightOffsetX: Double {
        didSet { persistDial(dialRightOffsetX, "gpstracker.dialRightOffsetX") }
    }
    /// 【v2.1.3】右盘（音乐）独立垂直偏移：负=上移，正=下移（单位=屏高比例）
    @Published var dialRightOffsetY: Double {
        didSet { persistDial(dialRightOffsetY, "gpstracker.dialRightOffsetY") }
    }

    /// 地图开窗大小档位（v2.1.2：来自换肤台 MAP_SIZE）
    @Published var mapWindowSize: MapWindowSize {
        didSet { UserDefaults.standard.set(mapWindowSize.rawValue, forKey: "gpstracker.mapWindowSize") }
    }
    /// 开窗形状手动覆盖（v2.1.2：nil=跟随皮肤，非 nil=用户强制指定）
    @Published var windowShapeOverride: WindowShape? {
        didSet {
            if let v = windowShapeOverride {
                UserDefaults.standard.set(v.rawValue, forKey: "gpstracker.windowShapeOverride")
            } else {
                UserDefaults.standard.removeObject(forKey: "gpstracker.windowShapeOverride")
            }
        }
    }
    /// 沉浸透明（v2.1.2：来自换肤台 IMMERSIVE.flush，遮罩全透明只剩表盘+开窗描边）
    @Published var immersiveTransparent: Bool {
        didSet { UserDefaults.standard.set(immersiveTransparent, forKey: "gpstracker.immersiveTransparent") }
    }
    /// 【v2.11.10】双盘盘面透明模块：车速盘/音乐盘底色三档透明（原样/半透/全透/磨砂）。
    /// didSet 自增 skinVersion 触发表盘重绘（复用皮肤重绘令牌，无需新增订阅）。
    @Published var dialTransparency: DialTransparency {
        didSet {
            UserDefaults.standard.set(dialTransparency.rawValue, forKey: "gpstracker.dialTransparency")
            skinVersion += 1
        }
    }

    /// 【v2.8.1】强制夜间地图：让高德底图全天走夜间暗色。
    /// 【v2.8.1 调亮白天】默认改为「关闭」→ 跟随本地时间：白天浅色、夜间暗色，
    /// 红蓝掌机的深色游戏层会按昼夜自动减弱/加强 wash，白天不再灰黑一片。
    @Published var forceNightMap: Bool {
        didSet { UserDefaults.standard.set(forceNightMap, forKey: "gpstracker.forceNightMap") }
    }
    /// 【v2.8.1】掌机角色·金币动效档位：0=关闭 1=静态 2=动态（默认动态）。
    /// 把换肤台的小人跑动/金币翻转/能量条流光做成表盘可选项。
    @Published var consoleSpriteMode: Int {
        didSet { UserDefaults.standard.set(consoleSpriteMode, forKey: "gpstracker.consoleSpriteMode") }
    }

    /// 指针样式（v2.1.2：来自换肤台 NEEDLE_STYLES）
    @Published var needleStyle: NeedleStyle {
        didSet { UserDefaults.standard.set(needleStyle.rawValue, forKey: "gpstracker.needleStyle") }
    }
    /// 指针特效（v2.1.2：来自换肤台 NEEDLE_FX）
    @Published var needleFx: NeedleFx {
        didSet { UserDefaults.standard.set(needleFx.rawValue, forKey: "gpstracker.needleFx") }
    }
    /// 表盘边框辉光增强（v2.1.2：来自换肤台 BEZEL_STYLES.glow/glass）
    @Published var bezelGlowBoost: Bool {
        didSet { UserDefaults.standard.set(bezelGlowBoost, forKey: "gpstracker.bezelGlowBoost") }
    }
    /// 表盘外装饰框（v2.1.4：参考图那圈彩色描边+控制点，默认开）
    @Published var dialFrameEnabled: Bool {
        didSet { UserDefaults.standard.set(dialFrameEnabled, forKey: "gpstracker.dialFrameEnabled") }
    }
    /// 开窗大小微调倍率（v2.1.5：0.6~1.4，叠加在 mapWindowSize 档位之上）
    @Published var windowScale: Double {
        didSet { persistDial(windowScale, "gpstracker.windowScale") }
    }
    /// 已删除的内置皮肤 key 列表（v2.1.5：长按删除后持久化）
    @Published var deletedSkinKeys: [String] {
        didSet { UserDefaults.standard.set(deletedSkinKeys, forKey: "gpstracker.deletedSkinKeys") }
    }
    /// 开屏画面开关（v2.1.6：诗词开屏，默认开）
    @Published var splashEnabled: Bool {
        didSet { UserDefaults.standard.set(splashEnabled, forKey: "gpstracker.splashEnabled") }
    }
    /// 表盘内嵌导航引导（v2.1.7：转向箭头/距离/路名，默认开）
    @Published var naviInDialEnabled: Bool {
        didSet { UserDefaults.standard.set(naviInDialEnabled, forKey: "gpstracker.naviInDialEnabled") }
    }
    /// 【v2.11.11】导航全屏专注模式：开启后导航时隐藏氛围开窗遮罩让高德地图铺满全屏，
    /// 双盘缩小为半透明悬浮窗移到左下/右下角，结束导航自动恢复。默认开启。
    @Published var naviFullscreenFocus: Bool {
        didSet {
            UserDefaults.standard.set(naviFullscreenFocus, forKey: "gpstracker.naviFullscreenFocus")
            skinVersion += 1
        }
    }
    /// 【v2.12.1】导航界面布局 C（扩窗·表盘外移）：转向卡顶部居中、车道条紧跟其下、
    /// ETA 条底部居中，全部收敛到中间地图安全区，避开底部两角悬浮双盘；控制钮收拢到右上角。
    /// 关闭则回到 v2.11 的全宽顶部条旧布局。默认开启。
    @Published var naviLayoutC: Bool {
        didSet { UserDefaults.standard.set(naviLayoutC, forKey: "gpstracker.naviLayoutC") }
    }
    /// 车速表随手机方向旋转（v2.1.7：表盘跟随本机 heading 旋转，默认关避免晕眩）
    @Published var dialRotateWithHeading: Bool {
        didSet { UserDefaults.standard.set(dialRotateWithHeading, forKey: "gpstracker.dialRotateWithHeading") }
    }
    /// 贴盘精细调节（v2.1.7：来自换肤台 SLIDER_GROUPS，0.5~1.5 倍率）
    @Published var dialOuterScale: Double {
        didSet { UserDefaults.standard.set(dialOuterScale, forKey: "gpstracker.dialOuterScale") }
    }
    @Published var dialFaceScale: Double {
        didSet { UserDefaults.standard.set(dialFaceScale, forKey: "gpstracker.dialFaceScale") }
    }
    private init() {
        let raw = UserDefaults.standard.string(forKey: "gpstracker.unit") ?? SpeedUnit.kmh.rawValue
        unit = SpeedUnit(rawValue: raw) ?? .kmh
        if let calOn = UserDefaults.standard.object(forKey: "gpstracker.speedCalEnabled") as? Bool {
            speedCalEnabled = calOn
        } else {
            speedCalEnabled = false
        }
        let calFactor = UserDefaults.standard.double(forKey: "gpstracker.speedCalFactor")
        speedCalFactor = calFactor > 0 ? calFactor : 1.0
        if UserDefaults.standard.object(forKey: "gpstracker.speedCalOffset") != nil {
            speedCalOffset = UserDefaults.standard.double(forKey: "gpstracker.speedCalOffset")
        } else {
            speedCalOffset = 0
        }
        // 【v2.18.20 优化③】分段校准读档（默认关；锚点默认 40→40、100→100 即不校准）
        speedCalCurveEnabled = (UserDefaults.standard.object(forKey: "gpstracker.speedCalCurveEnabled") as? Bool) ?? false
        let lowReal = UserDefaults.standard.double(forKey: "gpstracker.speedCalLowReal")
        speedCalLowReal = lowReal > 0 ? lowReal : 40
        let highReal = UserDefaults.standard.double(forKey: "gpstracker.speedCalHighReal")
        speedCalHighReal = highReal > 0 ? highReal : 100
        keepAwake = UserDefaults.standard.bool(forKey: "gpstracker.keepAwake")
        // 【v2.18.24】后台定位默认关（耗电），油耗估算默认关
        backgroundLocationEnabled = (UserDefaults.standard.object(forKey: "gpstracker.bgLocation") as? Bool) ?? false
        let fc = UserDefaults.standard.double(forKey: "gpstracker.fuelConsumption")
        fuelConsumption = fc > 0 ? fc : 0
        let fp = UserDefaults.standard.double(forKey: "gpstracker.fuelPrice")
        fuelPrice = fp > 0 ? fp : 0
        fuelCalcEnabled = (UserDefaults.standard.object(forKey: "gpstracker.fuelCalcEnabled") as? Bool) ?? false
        // 【v2.18.25】省电与信号提示开关，均默认开（object(forKey:) 区分"未设置"与 false）
        lowPowerWhenStill = (UserDefaults.standard.object(forKey: "gpstracker.lowPowerStill") as? Bool) ?? true
        signalWarnEnabled = (UserDefaults.standard.object(forKey: "gpstracker.signalWarn") as? Bool) ?? true
        // 【v2.18.52】旧系统流畅模式：iOS 15/16 默认开，新系统默认关；用户手动设置优先
        smoothPerformanceEnabled = (UserDefaults.standard.object(forKey: "gpstracker.smoothPerf") as? Bool) ?? Self.isLegacySystem
        // 【v2.18.70】老用户「特效总静默」平滑迁移到简洁档；新档位优先
        let legacyMuted = (UserDefaults.standard.object(forKey: "gpstracker.effectsMuted") as? Bool) ?? false
        let savedFxLevel = UserDefaults.standard.object(forKey: "gpstracker.effectLevel") as? Int
        effectLevel = savedFxLevel ?? (legacyMuted ? 0 : 1)
        // 【v2.18.31】苹果车机风主题默认关
        carMachineEnabled = (UserDefaults.standard.object(forKey: "gpstracker.carMachine") as? Bool) ?? false
        // 【v2.18.43】六时段山水天空主题默认开（仅车机风下渲染）
        skyThemeEnabled = (UserDefaults.standard.object(forKey: "gpstracker.skyTheme") as? Bool) ?? true
        // 【v2.18.45】天空强度默认淡雅(0)；老用户无此 key → 落到 0，解决山水遮挡地图问题
        skyThemeIntensity = UserDefaults.standard.object(forKey: "gpstracker.skyIntensity") as? Int ?? 0
        // 【v2.18.50】卡通皮肤改为默认开（用户主动关闭才生效 false）；老用户无 key → 落到 true
        cuteSkinEnabled = (UserDefaults.standard.object(forKey: "gpstracker.cuteSkin") as? Bool) ?? true
        // 【v2.18.50】卡通主题默认橘猫奶油
        let cuteStyleRaw = UserDefaults.standard.string(forKey: "gpstracker.cuteStyle") ?? CuteSkinStyle.catCream.rawValue
        cuteSkinStyle = CuteSkinStyle(rawValue: cuteStyleRaw) ?? .catCream
        // 【v2.18.63】信息优先驾驶布局默认关；导航融合收敛默认开
        focusDriveEnabled = (UserDefaults.standard.object(forKey: "gpstracker.focusDrive") as? Bool) ?? false
        navConvergeEnabled = (UserDefaults.standard.object(forKey: "gpstracker.navConverge") as? Bool) ?? true
        // 【v2.18.65】HUD 镜像默认关（需主动进入）；速度自适应降噪默认开
        hudMirrorEnabled = (UserDefaults.standard.object(forKey: "gpstracker.hudMirror") as? Bool) ?? false
        adaptiveDensityEnabled = (UserDefaults.standard.object(forKey: "gpstracker.adaptiveDensity") as? Bool) ?? true
        hudMirrorText = (UserDefaults.standard.object(forKey: "gpstracker.hudMirrorText") as? Bool) ?? true
        hudColorMode = min(max(UserDefaults.standard.object(forKey: "gpstracker.hudColorMode") as? Int ?? 0, 0), 2)
        hudSizeStep = min(max(UserDefaults.standard.object(forKey: "gpstracker.hudSizeStep") as? Int ?? 0, 0), 2)
        hudVerticalOffset = min(max(UserDefaults.standard.object(forKey: "gpstracker.hudVOffset") as? Double ?? 0.0, -0.15), 0.15)
        hudShowLimit = (UserDefaults.standard.object(forKey: "gpstracker.hudShowLimit") as? Bool) ?? false
        let skinRaw = UserDefaults.standard.string(forKey: "gpstracker.skin") ?? DialSkin.classic.rawValue
        skin = DialSkin(rawValue: skinRaw) ?? .classic
        if let lyricsOn = UserDefaults.standard.object(forKey: "gpstracker.lyrics") as? Bool {
            lyricsEnabled = lyricsOn
        } else {
            lyricsEnabled = true
        }
        lyricSizeStep = UserDefaults.standard.integer(forKey: "gpstracker.lyricSizeStep")
        lyricRainbow = UserDefaults.standard.bool(forKey: "gpstracker.lyricRainbow")
        // 【v2.2.9】跑马灯默认关闭：旧版开启导致长句滚动被看成"歌词重复"
        if let mq = UserDefaults.standard.object(forKey: "gpstracker.lyricMarquee") as? Bool {
            lyricMarquee = mq
        } else {
            lyricMarquee = false
        }
        lyricDelayStep = UserDefaults.standard.integer(forKey: "gpstracker.lyricDelayStep")
        musicFrameStyle = UserDefaults.standard.object(forKey: "gpstracker.musicFrameStyle") as? Int ?? 1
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
        // 【v2.18.57】默认标准档（视野拉远）；老用户无存档时同步获得更远视野
        let rangeRaw = UserDefaults.standard.object(forKey: "gpstracker.mapViewRange") as? Int
        mapViewRange = min(max(rangeRaw ?? 1, 0), 2)
        showPOI = (UserDefaults.standard.object(forKey: "gpstracker.showPOI") as? Bool) ?? true
        // 【v2.18.6】地图优化开关读档
        let mtRaw = UserDefaults.standard.integer(forKey: "gpstracker.mapTypeMode")
        mapTypeMode = MapTypeMode(rawValue: mtRaw) ?? .auto
        // 【v2.18.58】一次性迁移：v2.18.57 的高速动态拉远此前被默认关挡住，
        // 老用户升级后默认打开；迁移标记落盘后，用户再手动关闭不会被重新覆盖。
        if !UserDefaults.standard.bool(forKey: "gpstracker.dynamicFollowMigrated") {
            dynamicFollowView = true
            UserDefaults.standard.set(true, forKey: "gpstracker.dynamicFollowMigrated")
        } else {
            dynamicFollowView = (UserDefaults.standard.object(forKey: "gpstracker.dynamicFollowView") as? Bool) ?? true
        }
        showCrossView = (UserDefaults.standard.object(forKey: "gpstracker.showCrossView") as? Bool) ?? true
        showNativeSpeedView = (UserDefaults.standard.object(forKey: "gpstracker.showNativeSpeedView") as? Bool) ?? false
        // 【v2.18.11】行车电脑 HUD 默认开
        speedComputerEnabled = (UserDefaults.standard.object(forKey: "gpstracker.speedComputerEnabled") as? Bool) ?? true
        if let w = UserDefaults.standard.object(forKey: "gpstracker.weatherFilter") as? Bool {
            weatherFilterEnabled = w
        } else {
            weatherFilterEnabled = true
        }
        // 【v2.18.0】四季特效：总开关默认开；档位默认 auto（按皮肤匹配）
        if let se = UserDefaults.standard.object(forKey: "gpstracker.seasonFxEnabled") as? Bool {
            seasonEffectEnabled = se
        } else { seasonEffectEnabled = true }
        let seasonRaw = UserDefaults.standard.string(forKey: "gpstracker.seasonEffect") ?? SeasonEffect.auto.rawValue
        seasonEffect = SeasonEffect(rawValue: seasonRaw) ?? .auto
        let scaleRaw = UserDefaults.standard.double(forKey: "gpstracker.dialScale")
        dialScale = scaleRaw > 0 ? min(1.35, max(0.55, scaleRaw)) : 1.0
        // 用局部变量承接，避免 init 中通过 self 访问尚未全部初始化的属性
        let offY = UserDefaults.standard.double(forKey: "gpstracker.dialOffsetY")
        let offX = UserDefaults.standard.double(forKey: "gpstracker.dialOffsetX")
        dialOffsetY = offY
        dialOffsetX = offX
        // 【v2.1.3】右盘独立位置：首次升级时跟随左盘，之后各自记忆
        let ud = UserDefaults.standard
        if ud.object(forKey: "gpstracker.dialRightOffsetX") == nil {
            dialRightOffsetX = offX
            dialRightOffsetY = offY
        } else {
            dialRightOffsetX = ud.double(forKey: "gpstracker.dialRightOffsetX")
            dialRightOffsetY = ud.double(forKey: "gpstracker.dialRightOffsetY")
        }

        let mwRaw = UserDefaults.standard.string(forKey: "gpstracker.mapWindowSize") ?? ""
        mapWindowSize = MapWindowSize(rawValue: mwRaw) ?? .mid
        if let wsRaw = UserDefaults.standard.string(forKey: "gpstracker.windowShapeOverride") {
            windowShapeOverride = WindowShape(rawValue: wsRaw)
        } else { windowShapeOverride = nil }
        immersiveTransparent = UserDefaults.standard.bool(forKey: "gpstracker.immersiveTransparent")
        // 【v2.8.1 调亮白天】强制夜间地图默认关闭（跟随本地时间自动切日夜）
        if let fnm = UserDefaults.standard.object(forKey: "gpstracker.forceNightMap") as? Bool {
            forceNightMap = fnm
        } else { forceNightMap = false }
        // 【v2.8.1】掌机角色·金币动效：默认动态(2)
        if let csm = UserDefaults.standard.object(forKey: "gpstracker.consoleSpriteMode") as? Int {
            consoleSpriteMode = csm
        } else { consoleSpriteMode = 2 }

        // 【v2.11.10】盘面透明：默认 solid 原样，升级不影响现有观感
        let transRaw = UserDefaults.standard.string(forKey: "gpstracker.dialTransparency") ?? ""
        dialTransparency = DialTransparency(rawValue: transRaw) ?? .solid

        let needleRaw = UserDefaults.standard.string(forKey: "gpstracker.needleStyle") ?? ""
        needleStyle = NeedleStyle(rawValue: needleRaw) ?? .standard
        let fxRaw = UserDefaults.standard.string(forKey: "gpstracker.needleFx") ?? ""
        needleFx = NeedleFx(rawValue: fxRaw) ?? .off
        bezelGlowBoost = UserDefaults.standard.bool(forKey: "gpstracker.bezelGlowBoost")
        // 表盘外装饰框：首次升级默认开启（用 object(forKey:) 区分"没设过"与"设为false"）
        if let frameOn = UserDefaults.standard.object(forKey: "gpstracker.dialFrameEnabled") as? Bool {
            dialFrameEnabled = frameOn
        } else {
            dialFrameEnabled = true
        }
        // v2.1.5：开窗微调、已删除皮肤
        let wsRaw = UserDefaults.standard.double(forKey: "gpstracker.windowScale")
        windowScale = wsRaw > 0 ? min(1.4, max(0.6, wsRaw)) : 1.0
        deletedSkinKeys = UserDefaults.standard.stringArray(forKey: "gpstracker.deletedSkinKeys") ?? []
        // 开屏画面：首次升级默认开启
        if let on = UserDefaults.standard.object(forKey: "gpstracker.splashEnabled") as? Bool {
            splashEnabled = on
        } else {
            splashEnabled = true
        }
        // 表盘内嵌导航引导：首次升级默认开启
        if let on = UserDefaults.standard.object(forKey: "gpstracker.naviInDialEnabled") as? Bool {
            naviInDialEnabled = on
        } else {
            naviInDialEnabled = true
        }
        // 【v2.11.11】导航全屏专注模式：首次升级默认开启
        if let on = UserDefaults.standard.object(forKey: "gpstracker.naviFullscreenFocus") as? Bool {
            naviFullscreenFocus = on
        } else {
            naviFullscreenFocus = true
        }
        // 布局C：首次升级默认开启；关闭可回到旧的全宽顶部条布局
        if let on = UserDefaults.standard.object(forKey: "gpstracker.naviLayoutC") as? Bool {
            naviLayoutC = on
        } else {
            naviLayoutC = true
        }
        // 表盘随方向旋转：首次升级默认关闭
        dialRotateWithHeading = UserDefaults.standard.bool(forKey: "gpstracker.dialRotateWithHeading")
        // 贴盘精细调节倍率：默认 1.0
        let osRaw = UserDefaults.standard.double(forKey: "gpstracker.dialOuterScale")
        dialOuterScale = osRaw > 0 ? min(1.5, max(0.5, osRaw)) : 1.0
        let fsRaw = UserDefaults.standard.double(forKey: "gpstracker.dialFaceScale")
        dialFaceScale = fsRaw > 0 ? min(1.5, max(0.5, fsRaw)) : 1.0
        // 【v2.18.60】手动限速兜底默认关，默认档 80
        manualSpeedLimitEnabled = (UserDefaults.standard.object(forKey: "gpstracker.manualLimitOn") as? Bool) ?? false
        let ml = UserDefaults.standard.integer(forKey: "gpstracker.manualLimit")
        manualSpeedLimit = ml > 0 ? ml : 80
        Self.ready = true
    }

    /// 最终开窗形状：用户手动覆盖优先，否则跟随当前皮肤
    var effectiveWindowShape: WindowShape {
        windowShapeOverride ?? currentWindowShape
    }

    /// 【v2.1.9】开窗交互：点击循环切换开窗样式（位置始终固定正中，只改形状）
    func cycleWindowShape() {
        let all = WindowShape.allCases
        let base = effectiveWindowShape
        let idx = all.firstIndex(of: base) ?? 0
        windowShapeOverride = all[(idx + 1) % all.count]
    }

    /// 【v2.1.9】开窗交互：拖放调节开窗大小（0.6~1.4），位置保持不变
    func adjustWindowScale(by delta: CGFloat) {
        windowScale = min(1.4, max(0.6, windowScale + Double(delta)))
    }

    /// 【v2.2.6】当前皮肤的特效标识（通用，来自换肤台 fx 字段）。
    /// 从皮肤模型直接读取，任何新皮肤（内置或网址导入）只要页面带 fx/motion 就自动套用特效，
    /// 不再按皮肤名硬编码。没有 fx 的皮肤 fx 为空 → 光环样式走主题色默认（仍有基础环绕）。
    var currentSkinFx: String {
        CustomSkinManager.shared.skin?.fx ?? ""
    }

    /// 【v2.9.0】当前皮肤的背景装饰标识（来自换肤台 MASK_SKINS.motion）。
    /// SkinDecorLayer 按此分发装饰（yanyu/white/...），实现数据驱动热换肤——
    /// 新皮肤只要在网页定义里带 motion，导入后即自动出对应装饰，无需改渲染代码。
    var currentSkinMotion: String {
        CustomSkinManager.shared.skin?.motion ?? ""
    }

    /// 【v2.18.2】当前皮肤装饰层文字字体名（皮肤包自带字体，导入时已注册到系统）。
    /// 为空或字体不可用时，GenericDecorLayer 自动回退系统字体。
    var currentDecorFont: String {
        let name = CustomSkinManager.shared.skin?.decorFont ?? ""
        return SkinFontManager.isFontAvailable(name) ? name : SkinFontManager.fallbackName
    }

    /// 【v2.18.0】四季特效最终生效档位。
    /// 用户手动选了具体特效/关闭时直接用；选「默认」时按当前皮肤名称/壁纸/主题关键词自动匹配，
    /// 让每个自制皮肤自带与主题相符的动画（雪/雨/叶/花），匹配不到则不渲染。
    var effectiveSeasonEffect: SeasonEffect {
        guard seasonEffectEnabled else { return .off }
        switch seasonEffect {
        case .auto:
            let s = CustomSkinManager.shared.skin
            // 【v2.18.26 B】优先用皮肤显式声明的 particle 字段（网页四季皮肤精确映射），
            // 打通"网页写了 particle 但导入后靠关键词猜"的断链。
            if let p = s?.particle, !p.isEmpty {
                if let mapped = SeasonEffect.from(particle: p) { return mapped }
            }
            let probe = [
                s?.name ?? "", s?.wallpaper ?? "", s?.motion ?? "",
                s?.fx ?? "", self.skin.name, self.skin.rawValue
            ].joined(separator: " ")
            return SeasonEffect.autoMatch(name: probe) ?? .off
        case .off:
            return .off
        default:
            return seasonEffect
        }
    }

    /// 当前皮肤匹配到的四季特效名称（用于设置页副标题展示）
    var effectiveSeasonName: String {
        effectiveSeasonEffect.label
    }

    /// 【v2.9.0/v2.10.0】浅底皮肤（白地青花 white / 宣纸水墨 paper）：
    /// 盘面需转浅底深字，避免深色字画在黑盘上看不清。
    var isLightSkin: Bool {
        carMachineEnabled || cuteSkinEnabled || currentSkinMotion == "white" || currentSkinMotion == "paper"
    }

    /// 【v2.10.0 B方案】当前皮肤的声明式装饰文档（来自网页 decor 数据）。
    /// 非空时 SpeedometerView 挂载 GenericDecorLayer 通用渲染器。
    var currentDecorDoc: DecorDoc? {
        CustomSkinManager.shared.skin?.decorDoc
    }

    /// 【v2.2.1】背景交互：点击开窗外的氛围区，循环切换下一套内置成套皮肤。
    /// 跳过用户已删除的皮肤；网址皮肤(非内置)则从第一套开始。即时生效，无需重启。
    func cycleBackgroundSkin() {
        let available = SkinLibrary.all.filter { !deletedSkinKeys.contains($0.key) }
        guard !available.isEmpty else { return }
        let mgr = CustomSkinManager.shared
        // 当前是否为内置皮肤：sourceURL 形如 "内置·<key>"
        var currentIdx: Int? = nil
        if mgr.sourceURL.hasPrefix("内置·") {
            let key = String(mgr.sourceURL.dropFirst("内置·".count))
            currentIdx = available.firstIndex { $0.key == key }
        }
        let nextIdx = currentIdx.map { ($0 + 1) % available.count } ?? 0
        mgr.apply(preset: available[nextIdx])
    }

    /// 【v2.18.3】点击开窗外背景/边缘，循环切换「已导入的皮肤包」。
    /// 官方内置皮肤库已下线，改以用户自己导入并永久保留的皮肤为轮播源。
    /// 只有 0 套已导入皮肤时什么也不做；当前皮肤不在列表里则从第一套开始。
    func cycleImportedSkin() {
        let mgr = CustomSkinManager.shared
        let imported = mgr.importedSkins
        guard !imported.isEmpty else { return }
        let currentSource = mgr.sourceURL
        var currentIdx: Int? = nil
        if let idx = imported.firstIndex(where: { $0.source == currentSource }) {
            currentIdx = idx
        }
        let nextIdx = currentIdx.map { ($0 + 1) % imported.count } ?? 0
        // 【v2.18.4】换肤与开窗贴盘解耦：applyImported 会把开窗形状强制改成皮肤自带值，
        // 这里在换肤前记下用户当前的开窗形状，换肤后原样恢复，保证点边框换肤不影响贴盘。
        let shapeBefore = windowShapeOverride
        mgr.applyImported(imported[nextIdx])
        windowShapeOverride = shapeBefore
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

    /// 实时生效的调色板：若用户通过网址加载或内置预设选了皮肤，优先用它的配色，
    /// 缺失字段回退到内置皮肤。这样视图层无需区分内置/自定义。
    /// 【v2.0.4 崩溃根治】所有自定义颜色统一走 SafeColor.make（deviceRGB 初始化器），
    /// 与 v1.9.9 已验证稳定的内置皮肤完全一致，不再使用 Color(.sRGB,...) 桥接构造。
    var effectivePalette: SkinPalette {
        // 【v2.18.50】卡通可爱皮肤（独立生效）：按选中的主题取配色，优先于车机风与自定义皮肤
        if cuteSkinEnabled { return cuteSkinStyle.palette }
        // 【v2.18.31】车机模式：整体走苹果车机风配色（浅盘深字 + 冰蓝氛围），纯视觉覆盖
        if carMachineEnabled { return DialSkin.carMachine.palette }
        let base = skin.palette
        guard let c = CustomSkinManager.shared.skin else { return base }
        func col(_ hex: String?, _ fallback: Color) -> Color { SafeColor.make(hex, fallback: fallback) }
        return SkinPalette(
            bezel: col(c.dialFace.first, base.bezel),
            bezelGlow: col(c.accent.isEmpty ? nil : c.accent, base.bezelGlow),
            rim: col(c.dialArc.isEmpty ? nil : c.dialArc, base.rim),
            tick: col(c.dialTick.isEmpty ? nil : c.dialTick, base.tick),
            bigNum: col(c.dialBig.isEmpty ? nil : c.dialBig, base.bigNum),
            unit: col(c.dialUnit.isEmpty ? nil : c.dialUnit, base.unit),
            needle: col(c.needle.isEmpty ? nil : c.needle, base.needle),
            battery: col(c.accent.isEmpty ? nil : c.accent, base.battery),
            cardBg: col(c.musicCard.first, base.cardBg),
            accent: col(c.accent.isEmpty ? nil : c.accent, base.accent)
        )
    }

    /// 当前皮肤的表盘外形（网址皮肤/内置预设优先，否则圆盘）
    var currentShape: SkinShape {
        CustomSkinManager.shared.skin?.skinShape ?? .circle
    }
    /// 当前皮肤的开窗形状（网址皮肤/内置预设优先，否则弧开窗）
    var currentWindowShape: WindowShape {
        CustomSkinManager.shared.skin?.windowShape ?? .arc
    }

    /// 当前皮肤的背景壁纸名（v2.1.0：来自 RideSpeed-skins 预设）
    var currentWallpaperName: String {
        CustomSkinManager.shared.skin?.wallpaper ?? ""
    }

    /// 当前皮肤背景壁纸的 wash 渐变色（hex），无自定义皮肤时返回空（走内置氛围皮肤）
    var currentWash: [String] {
        guard CustomSkinManager.shared.skin != nil else { return [] }
        let w = CustomSkinManager.shared.skin?.wash ?? []
        return w.count >= 2 ? w : ["#101820", "#05080c"]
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
