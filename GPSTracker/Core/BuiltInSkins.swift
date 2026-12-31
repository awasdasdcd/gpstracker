import Foundation
import SwiftUI

/// 表盘外形：circle=圆盘，squircle=圆角方盘（来自 RideSpeed 换肤台 shape 字段）
enum SkinShape: String, CaseIterable {
    case circle
    case squircle
}

/// 中间开窗形状：来自换肤台 WIN_SHAPE，v2.1.8 扩展方形/长形/椭圆/两边弧形
enum WindowShape: String, CaseIterable {
    case arc          // 贴盘弧形（超圆角，两端贴合表盘）
    case round        // 圆角方窗
    case square       // 方形（小圆角）
    case circle       // 圆形窗
    case capsule      // 两边弧形（胶囊/药丸，竖长条两端半圆）—— 参考巡航图
    case ellipse      // 椭圆形
    case rectangle    // 长形（竖长矩形，直边小圆角）
    case waist        // 束腰形（上下宽、两侧中间内凹，四角圆润）—— 用户手绘黄色区域
    case fitDisc      // 贴盘丝滑（v2.2.3）：腰线按左右盘真实外缘内收，四角顺手机圆角丝滑收窄，盘窗共用 scale
    case carMachine   // 【v2.16.0】车机贴盘·弧：852×393 画布 arc 双弧沙漏，跟随盘心盘径
    case carRound     // 【v2.16.1】车机·圆角方窗：左右矩形墙 x=294/558（mapHalfW=132）
    case carSquare    // 【v2.16.1】车机·居中小方块：evenodd 洞 (326,90.5)-(526,302.5) r=22
    case carCircle    // 【v2.16.1】车机·圆窗：圆心(426,196.5) r=156，meet 等比缩放

    /// 是否属于"车机开窗模板"家族（四种都由皮肤自带壁纸/文字，本层只做几何）
    var isCarMachineFamily: Bool {
        switch self {
        case .carMachine, .carRound, .carSquare, .carCircle: return true
        default: return false
        }
    }

    /// 设置页展示名
    var label: String {
        switch self {
        case .arc: return "贴盘弧形"
        case .round: return "圆角方窗"
        case .square: return "方形"
        case .circle: return "圆形"
        case .capsule: return "两边弧形"
        case .ellipse: return "椭圆形"
        case .rectangle: return "长形"
        case .waist: return "束腰形"
        case .fitDisc: return "贴盘丝滑"
        case .carMachine: return "车机·贴盘弧"
        case .carRound: return "车机·圆角窗"
        case .carSquare: return "车机·方块窗"
        case .carCircle: return "车机·圆窗"
        }
    }
}

/// 地图开窗大小档位：来自换肤台 MAP_SIZE（narrow/mid/wide）
enum MapWindowSize: String, CaseIterable {
    case narrow
    case mid
    case wide

    var label: String {
        switch self {
        case .narrow: return "收窄"
        case .mid: return "标准"
        case .wide: return "放宽"
        }
    }
    /// 开窗宽度占屏宽比例（v2.1.2：按档位可调）
    var widthRatio: CGFloat {
        switch self {
        case .narrow: return 0.28
        case .mid: return 0.34
        case .wide: return 0.44
        }
    }
    /// 开窗高度占屏高比例
    var heightRatio: CGFloat {
        switch self {
        case .narrow: return 0.40
        case .mid: return 0.47
        case .wide: return 0.55
        }
    }
}

/// 表盘指针样式：来自换肤台 NEEDLE_STYLES（精选常用款，避免全量 16 种把设置页撑爆）
enum NeedleStyle: String, CaseIterable {
    case standard   // 标准细针（默认，对应原版）
    case slim       // 柳叶针
    case blade      // 刀形针
    case diamond    // 菱形针
    case glow       // 辉光针
    case none       // 无指针

    var label: String {
        switch self {
        case .standard: return "标准"
        case .slim: return "柳叶"
        case .blade: return "刀形"
        case .diamond: return "菱形"
        case .glow: return "辉光"
        case .none: return "无指针"
        }
    }
}

/// 【v2.11.10】双盘盘面透明模块：车速盘/音乐盘的盘面底色可切三档透明。
/// solid=原样默认(升级不影响现有观感)，semi=半透，clear=全透，frosted=磨砂透。
enum DialTransparency: String, CaseIterable, Identifiable, Equatable {
    case solid      // 原样（默认）
    case semi       // 半透：底色降透明度，地图隐约透出
    case clear      // 全透：底色完全透明，只留刻度/数字/指针
    case frosted    // 磨砂透：毛玻璃，地图模糊透出

    var id: String { rawValue }
    var label: String {
        switch self {
        case .solid: return "原样"
        case .semi: return "半透"
        case .clear: return "全透"
        case .frosted: return "磨砂"
        }
    }
    /// 盘面底色透明度（半透 0.5，磨砂保留极淡底色 0.12，全透 0）
    var faceOpacity: Double {
        switch self {
        case .solid: return 1.0
        case .semi: return 0.5
        case .clear: return 0.0
        case .frosted: return 0.12
        }
    }
}

/// 指针特效：来自换肤台 NEEDLE_FX
enum NeedleFx: String, CaseIterable {
    case off
    case pulse
    case laser
    case both

    var label: String {
        switch self {
        case .off: return "关闭"
        case .pulse: return "脉冲"
        case .laser: return "激光"
        case .both: return "脉冲+激光"
        }
    }
}

/// 【v2.18.69】皮肤动效档位：直接写在每套 SkinPreset 上，取代按 key 硬编码特判。
/// quiet  = 静态读数（信息优先/强光日间/夜间护眼），关闭呼吸律动与指针光效；
/// soft   = 轻呼吸 + 轻柔指针脉冲；
/// lively = 动感节拍 + 指针脉冲（neonFx 时升级为 both 光效）。
enum SkinFxProfile: String, CaseIterable {
    case quiet, soft, lively

    var rhythm: String {
        switch self {
        case .quiet:  return ""
        case .soft:   return "soft"
        case .lively: return "beat"
        }
    }

    func needleFx(neon: Bool = false) -> String {
        switch self {
        case .quiet:  return "off"
        case .soft:   return neon ? "both" : "pulse"
        case .lively: return neon ? "both" : "pulse"
        }
    }
}

/// 内置皮肤库：完整取自用户提供的 RideSpeed-skins（47 套预设）。
/// 每套含：背景壁纸文件名、wash 渐变、完整表盘/音乐盘配色、表盘与开窗形状。
struct SkinPreset: Identifiable, Hashable {
    let key: String
    let name: String
    let shape: SkinShape
    let winShape: WindowShape
    let wallpaper: String       // 壁纸文件名（Bundle 内），空=无壁纸用纯色渐变
    let washTop: String         // wash 渐变起色
    let washBottom: String      // wash 渐变终色
    let bezel: String
    let bezelGlow: String
    let rim: String
    let tick: String
    let bigNum: String
    let unit: String
    let needle: String
    let battery: String
    let cardBg: String
    let accent: String
    /// 【v2.2.6】盘内特效标识（来自换肤台 fx），空=无专属特效。有默认值，旧构造点无需改。
    var fx: String = ""
    /// 【v2.9.0】背景装饰动效标识（来自换肤台 MASK_SKINS.motion）。
    /// SkinDecorLayer 按此值分发装饰（yanyu/white/...），实现数据驱动热换肤。
    /// 有默认值，旧构造点无需改；空时 customSkin 回退用 fx。
    var motion: String = ""
    /// 【v2.15.0】数据驱动的表盘形态 / 指针形状（可选，空=用全局设置）
    var dialStyle: String = ""
    var needleStyle: String = ""
    /// 【v2.18.69】动效档位（静态/轻呼吸/动感），直接数据化到预设
    var fxProfile: SkinFxProfile = .soft
    /// 【v2.18.69】科幻/能量类叠加指针双层光效
    var neonFx: Bool = false
    var id: String { key }
    /// 是否存在背景壁纸
    var hasWallpaper: Bool { !wallpaper.isEmpty }
}

/// 安全颜色构造：统一使用 deviceRGB 初始化器（Color(red:green:blue:)），
/// 避免 Color(.sRGB,...) 桥接在 iOS 首帧 AttributeGraph 求值时触发强转崩溃。
enum SafeColor {
    static func make(_ hex: String?, fallback: Color) -> Color {
        guard var s = hex else { return fallback }
        s = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        if s.hasPrefix("0x") || s.hasPrefix("0X") { s.removeFirst(2) }
        if s.count == 8 { s = String(s.suffix(6)) }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return fallback }
        return Color(red: Double((v >> 16) & 0xFF) / 255.0,
                     green: Double((v >> 8) & 0xFF) / 255.0,
                     blue: Double(v & 0xFF) / 255.0)
    }
}

enum SkinLibrary {
    static let all: [SkinPreset] = [
        SkinPreset(key: "cyber", name: "青蓝科技", shape: .circle, winShape: .arc,
                  wallpaper: "", washTop: "#12303c", washBottom: "#081318",
                  bezel: "#16232e", bezelGlow: "#38e1d6", rim: "#38e1d6", tick: "#cfe3f0",
                  bigNum: "#f4f9ff", unit: "#8ecfdb", needle: "#ff4d5e", battery: "#38e1d6",
                  cardBg: "#183440", accent: "#38e1d6", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "classic", name: "暖金经典", shape: .circle, winShape: .arc,
                  wallpaper: "", washTop: "#231f18", washBottom: "#0d0b08",
                  bezel: "#1c1914", bezelGlow: "#c8a25a", rim: "#c8a25a", tick: "#e8d9b8",
                  bigNum: "#fbf3e2", unit: "#b89a62", needle: "#e0483a", battery: "#c8a25a",
                  cardBg: "#241f14", accent: "#c8a25a", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "blossom", name: "粉紫萌系", shape: .circle, winShape: .arc,
                  wallpaper: "cute.jpg", washTop: "#2a1d30", washBottom: "#120b16",
                  bezel: "#221016", bezelGlow: "#ff5c7a", rim: "#ff5c7a", tick: "#ffd6dc",
                  bigNum: "#fff0f2", unit: "#ff9aa8", needle: "#ffd23a", battery: "#ff77bb",
                  cardBg: "#3a1830", accent: "#ff5c7a", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "brand_vw", name: "大众", shape: .circle, winShape: .arc,
                  wallpaper: "", washTop: "#151c26", washBottom: "#0a0e15",
                  bezel: "#18222e", bezelGlow: "#2e9bff", rim: "#2e9bff", tick: "#e6eef7",
                  bigNum: "#ffffff", unit: "#7fb4e0", needle: "#2e9bff", battery: "#2e9bff",
                  cardBg: "#16283a", accent: "#2e9bff", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "brand_bmw", name: "宝马", shape: .circle, winShape: .arc,
                  wallpaper: "", washTop: "#1c0d10", washBottom: "#080506",
                  bezel: "#1c0e12", bezelGlow: "#ff2d3f", rim: "#ff2d3f", tick: "#ffd9dd",
                  bigNum: "#ffffff", unit: "#ff8a96", needle: "#ff2d3f", battery: "#ff2d3f",
                  cardBg: "#2a1016", accent: "#ff2d3f", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "brand_audi", name: "奥迪", shape: .circle, winShape: .arc,
                  wallpaper: "", washTop: "#171014", washBottom: "#0a0709",
                  bezel: "#171014", bezelGlow: "#e0303e", rim: "#e0303e", tick: "#f2e4e7",
                  bigNum: "#ffffff", unit: "#e08a94", needle: "#e0303e", battery: "#e0303e",
                  cardBg: "#241016", accent: "#e0303e", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "brand_xiaomi", name: "小米", shape: .squircle, winShape: .round,
                  wallpaper: "", washTop: "#1d1510", washBottom: "#0c0907",
                  bezel: "#1d140c", bezelGlow: "#ff6a00", rim: "#ff6a00", tick: "#ffe6d0",
                  bigNum: "#ffffff", unit: "#ffb070", needle: "#ff6a00", battery: "#ff6a00",
                  cardBg: "#2a1c10", accent: "#ff6a00", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "brand_li", name: "理想", shape: .squircle, winShape: .round,
                  wallpaper: "", washTop: "#121a16", washBottom: "#080d0a",
                  bezel: "#121a16", bezelGlow: "#2fd07a", rim: "#2fd07a", tick: "#dff5e8",
                  bigNum: "#ffffff", unit: "#7fd8a4", needle: "#2fd07a", battery: "#2fd07a",
                  cardBg: "#12281c", accent: "#2fd07a", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "galaxy", name: "星河银河", shape: .circle, winShape: .arc,
                  wallpaper: "galaxy.jpg", washTop: "#0e1a33", washBottom: "#05080f",
                  bezel: "#16232e", bezelGlow: "#38e1d6", rim: "#38e1d6", tick: "#cfe3f0",
                  bigNum: "#f4f9ff", unit: "#8ecfdb", needle: "#ff4d5e", battery: "#38e1d6",
                  cardBg: "#183440", accent: "#38e1d6", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "nebula", name: "星盘融合", shape: .squircle, winShape: .square,
                  wallpaper: "nebula.jpg", washTop: "#0b1328", washBottom: "#04060d",
                  bezel: "#16232e", bezelGlow: "#38e1d6", rim: "#38e1d6", tick: "#cfe3f0",
                  bigNum: "#f4f9ff", unit: "#8ecfdb", needle: "#ff4d5e", battery: "#38e1d6",
                  cardBg: "#183440", accent: "#38e1d6", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "anime_star", name: "星夜云海", shape: .squircle, winShape: .square,
                  wallpaper: "animeStar.jpg", washTop: "#101633", washBottom: "#05070f",
                  bezel: "#16232e", bezelGlow: "#38e1d6", rim: "#38e1d6", tick: "#cfe3f0",
                  bigNum: "#f4f9ff", unit: "#8ecfdb", needle: "#ff4d5e", battery: "#38e1d6",
                  cardBg: "#183440", accent: "#38e1d6", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "anime_city", name: "霓虹都市", shape: .squircle, winShape: .square,
                  wallpaper: "animeCity.jpg", washTop: "#121a30", washBottom: "#070a16",
                  bezel: "#16232e", bezelGlow: "#38e1d6", rim: "#38e1d6", tick: "#cfe3f0",
                  bigNum: "#f4f9ff", unit: "#8ecfdb", needle: "#ff4d5e", battery: "#38e1d6",
                  cardBg: "#183440", accent: "#38e1d6", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "anime_dusk", name: "黄昏天空", shape: .squircle, winShape: .square,
                  wallpaper: "animeDusk.jpg", washTop: "#2e1c2e", washBottom: "#120a14",
                  bezel: "#16232e", bezelGlow: "#38e1d6", rim: "#38e1d6", tick: "#cfe3f0",
                  bigNum: "#f4f9ff", unit: "#8ecfdb", needle: "#ff4d5e", battery: "#38e1d6",
                  cardBg: "#183440", accent: "#38e1d6", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "top10_neon", name: "榜1·霓虹雨夜", shape: .squircle, winShape: .square,
                  wallpaper: "top10_neon.jpg", washTop: "#0c1426", washBottom: "#05070f",
                  bezel: "#16232e", bezelGlow: "#38e1d6", rim: "#38e1d6", tick: "#cfe3f0",
                  bigNum: "#f4f9ff", unit: "#8ecfdb", needle: "#ff4d5e", battery: "#38e1d6",
                  cardBg: "#183440", accent: "#38e1d6", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "top10_aurora", name: "榜2·极光雪原", shape: .squircle, winShape: .square,
                  wallpaper: "top10_aurora.jpg", washTop: "#0a1a22", washBottom: "#040a10",
                  bezel: "#16232e", bezelGlow: "#38e1d6", rim: "#38e1d6", tick: "#cfe3f0",
                  bigNum: "#f4f9ff", unit: "#8ecfdb", needle: "#ff4d5e", battery: "#38e1d6",
                  cardBg: "#183440", accent: "#38e1d6", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "top10_space", name: "榜3·星际漂移", shape: .squircle, winShape: .square,
                  wallpaper: "top10_space.jpg", washTop: "#0d1030", washBottom: "#05060f",
                  bezel: "#16232e", bezelGlow: "#38e1d6", rim: "#38e1d6", tick: "#cfe3f0",
                  bigNum: "#f4f9ff", unit: "#8ecfdb", needle: "#ff4d5e", battery: "#38e1d6",
                  cardBg: "#183440", accent: "#38e1d6", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "top10_coast", name: "榜4·落日海岸", shape: .squircle, winShape: .square,
                  wallpaper: "top10_coast.jpg", washTop: "#2e1826", washBottom: "#120810",
                  bezel: "#16232e", bezelGlow: "#38e1d6", rim: "#38e1d6", tick: "#cfe3f0",
                  bigNum: "#f4f9ff", unit: "#8ecfdb", needle: "#ff4d5e", battery: "#38e1d6",
                  cardBg: "#183440", accent: "#38e1d6", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "top10_desert", name: "榜5·破晓沙海", shape: .squircle, winShape: .square,
                  wallpaper: "top10_desert.jpg", washTop: "#2c1c10", washBottom: "#120a05",
                  bezel: "#16232e", bezelGlow: "#38e1d6", rim: "#38e1d6", tick: "#cfe3f0",
                  bigNum: "#f4f9ff", unit: "#8ecfdb", needle: "#ff4d5e", battery: "#38e1d6",
                  cardBg: "#183440", accent: "#38e1d6", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "top10_gold", name: "榜6·鎏金暗夜", shape: .squircle, winShape: .square,
                  wallpaper: "top10_gold.jpg", washTop: "#14120c", washBottom: "#070604",
                  bezel: "#16232e", bezelGlow: "#38e1d6", rim: "#38e1d6", tick: "#cfe3f0",
                  bigNum: "#f4f9ff", unit: "#8ecfdb", needle: "#ff4d5e", battery: "#38e1d6",
                  cardBg: "#183440", accent: "#38e1d6", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "top10_forest", name: "榜7·雾林秘境", shape: .squircle, winShape: .square,
                  wallpaper: "top10_forest.jpg", washTop: "#0e201c", washBottom: "#06100d",
                  bezel: "#16232e", bezelGlow: "#38e1d6", rim: "#38e1d6", tick: "#cfe3f0",
                  bigNum: "#f4f9ff", unit: "#8ecfdb", needle: "#ff4d5e", battery: "#38e1d6",
                  cardBg: "#183440", accent: "#38e1d6", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "top10_guofeng", name: "榜8·国潮山水", shape: .squircle, winShape: .square,
                  wallpaper: "top10_guofeng.jpg", washTop: "#0e2420", washBottom: "#061210",
                  bezel: "#16232e", bezelGlow: "#38e1d6", rim: "#38e1d6", tick: "#cfe3f0",
                  bigNum: "#f4f9ff", unit: "#8ecfdb", needle: "#ff4d5e", battery: "#38e1d6",
                  cardBg: "#183440", accent: "#38e1d6", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "top10_cloud", name: "榜9·动漫云海", shape: .squircle, winShape: .square,
                  wallpaper: "top10_cloud.jpg", washTop: "#2a1a30", washBottom: "#100814",
                  bezel: "#16232e", bezelGlow: "#38e1d6", rim: "#38e1d6", tick: "#cfe3f0",
                  bigNum: "#f4f9ff", unit: "#8ecfdb", needle: "#ff4d5e", battery: "#38e1d6",
                  cardBg: "#183440", accent: "#38e1d6", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "top10_flow", name: "榜10·极简流光", shape: .squircle, winShape: .square,
                  wallpaper: "top10_flow.jpg", washTop: "#0a1226", washBottom: "#04060e",
                  bezel: "#16232e", bezelGlow: "#38e1d6", rim: "#38e1d6", tick: "#cfe3f0",
                  bigNum: "#f4f9ff", unit: "#8ecfdb", needle: "#ff4d5e", battery: "#38e1d6",
                  cardBg: "#183440", accent: "#38e1d6", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "season_spring", name: "春·樱语", shape: .squircle, winShape: .square,
                  wallpaper: "cute.jpg", washTop: "#2a1d30", washBottom: "#120b16",
                  bezel: "#221016", bezelGlow: "#ff5c7a", rim: "#ff5c7a", tick: "#ffd6dc",
                  bigNum: "#fff0f2", unit: "#ff9aa8", needle: "#ffd23a", battery: "#ff77bb",
                  cardBg: "#3a1830", accent: "#ff5c7a", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "season_summer", name: "夏·晴海", shape: .squircle, winShape: .square,
                  wallpaper: "top10_coast.jpg", washTop: "#2e1826", washBottom: "#120810",
                  bezel: "#16232e", bezelGlow: "#38e1d6", rim: "#38e1d6", tick: "#cfe3f0",
                  bigNum: "#f4f9ff", unit: "#8ecfdb", needle: "#ff4d5e", battery: "#38e1d6",
                  cardBg: "#183440", accent: "#38e1d6", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "season_autumn", name: "秋·枫语", shape: .squircle, winShape: .square,
                  wallpaper: "top10_desert.jpg", washTop: "#2c1c10", washBottom: "#120a05",
                  bezel: "#1c1914", bezelGlow: "#c8a25a", rim: "#c8a25a", tick: "#e8d9b8",
                  bigNum: "#fbf3e2", unit: "#b89a62", needle: "#e0483a", battery: "#c8a25a",
                  cardBg: "#241f14", accent: "#c8a25a", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "season_winter", name: "冬·雪境", shape: .squircle, winShape: .square,
                  wallpaper: "top10_aurora.jpg", washTop: "#0a1a22", washBottom: "#040a10",
                  bezel: "#18222e", bezelGlow: "#2e9bff", rim: "#2e9bff", tick: "#e6eef7",
                  bigNum: "#ffffff", unit: "#7fb4e0", needle: "#2e9bff", battery: "#2e9bff",
                  cardBg: "#16283a", accent: "#2e9bff", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "imm_star", name: "套系·星穹沉浸", shape: .squircle, winShape: .square,
                  wallpaper: "top10_space.jpg", washTop: "#0d1030", washBottom: "#05060f",
                  bezel: "#16232e", bezelGlow: "#38e1d6", rim: "#38e1d6", tick: "#cfe3f0",
                  bigNum: "#f4f9ff", unit: "#8ecfdb", needle: "#ff4d5e", battery: "#38e1d6",
                  cardBg: "#183440", accent: "#38e1d6", fxProfile: .lively, neonFx: true),
        SkinPreset(key: "imm_spring", name: "套系·樱语漫舞", shape: .squircle, winShape: .square,
                  wallpaper: "cute.jpg", washTop: "#2a1d30", washBottom: "#120b16",
                  bezel: "#221016", bezelGlow: "#ff5c7a", rim: "#ff5c7a", tick: "#ffd6dc",
                  bigNum: "#fff0f2", unit: "#ff9aa8", needle: "#ffd23a", battery: "#ff77bb",
                  cardBg: "#3a1830", accent: "#ff5c7a", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "imm_aurora", name: "套系·极光幻境", shape: .squircle, winShape: .square,
                  wallpaper: "top10_aurora.jpg", washTop: "#0a1a22", washBottom: "#040a10",
                  bezel: "#16232e", bezelGlow: "#38e1d6", rim: "#38e1d6", tick: "#cfe3f0",
                  bigNum: "#f4f9ff", unit: "#8ecfdb", needle: "#ff4d5e", battery: "#38e1d6",
                  cardBg: "#183440", accent: "#38e1d6", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "imm_guofeng", name: "套系·国潮山水", shape: .squircle, winShape: .square,
                  wallpaper: "top10_guofeng.jpg", washTop: "#0e2420", washBottom: "#061210",
                  bezel: "#1c1914", bezelGlow: "#c8a25a", rim: "#c8a25a", tick: "#e8d9b8",
                  bigNum: "#fbf3e2", unit: "#b89a62", needle: "#e0483a", battery: "#c8a25a",
                  cardBg: "#241f14", accent: "#c8a25a", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "imm_forest", name: "套系·雾林萤火", shape: .squircle, winShape: .square,
                  wallpaper: "top10_forest.jpg", washTop: "#0e201c", washBottom: "#06100d",
                  bezel: "#121a16", bezelGlow: "#2fd07a", rim: "#2fd07a", tick: "#dff5e8",
                  bigNum: "#ffffff", unit: "#7fd8a4", needle: "#2fd07a", battery: "#2fd07a",
                  cardBg: "#12281c", accent: "#2fd07a", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "imm_coast", name: "套系·落日海岸", shape: .squircle, winShape: .square,
                  wallpaper: "top10_coast.jpg", washTop: "#2e1826", washBottom: "#120810",
                  bezel: "#1c1914", bezelGlow: "#c8a25a", rim: "#c8a25a", tick: "#e8d9b8",
                  bigNum: "#fbf3e2", unit: "#b89a62", needle: "#e0483a", battery: "#c8a25a",
                  cardBg: "#241f14", accent: "#c8a25a", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "set_mecha", name: "机甲·重装", shape: .squircle, winShape: .square,
                  wallpaper: "mecha.jpg", washTop: "#16243f", washBottom: "#0a1020",
                  bezel: "#2a3038", bezelGlow: "#ff8a2a", rim: "#ff8a2a", tick: "#d8e0e8",
                  bigNum: "#f2f6fa", unit: "#ffb066", needle: "#ff5a1f", battery: "#ff8a2a",
                  cardBg: "#241c12", accent: "#ff8a2a", fxProfile: .lively, neonFx: false),
        SkinPreset(key: "set_holo", name: "科幻·全息", shape: .circle, winShape: .arc,
                  wallpaper: "top10_space.jpg", washTop: "#0d1030", washBottom: "#05060f",
                  bezel: "#0e2a3a", bezelGlow: "#46e6ff", rim: "#46e6ff", tick: "#c8f6ff",
                  bigNum: "#eafcff", unit: "#6fd8f0", needle: "#7ff0ff", battery: "#46e6ff",
                  cardBg: "#0e2434", accent: "#46e6ff", fxProfile: .soft, neonFx: true),
        SkinPreset(key: "set_future", name: "未来·极简", shape: .squircle, winShape: .square,
                  wallpaper: "top10_flow.jpg", washTop: "#0a1226", washBottom: "#04060e",
                  bezel: "#1c2640", bezelGlow: "#8ab4ff", rim: "#8ab4ff", tick: "#e6eeff",
                  bigNum: "#ffffff", unit: "#a9c2ff", needle: "#cfe0ff", battery: "#8ab4ff",
                  cardBg: "#16203a", accent: "#8ab4ff", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "set_carbon", name: "赛道·碳纤", shape: .circle, winShape: .arc,
                  wallpaper: "top10_neon.jpg", washTop: "#0c1426", washBottom: "#05070f",
                  bezel: "#1e1e24", bezelGlow: "#ff2d3f", rim: "#ff2d3f", tick: "#e8e8ec",
                  bigNum: "#ffffff", unit: "#ff8a96", needle: "#ffd23a", battery: "#ff2d3f",
                  cardBg: "#220e12", accent: "#ff2d3f", fxProfile: .lively, neonFx: false),
        SkinPreset(key: "set_starship", name: "星舰·指挥舱", shape: .squircle, winShape: .square,
                  wallpaper: "galaxy.jpg", washTop: "#0e1a33", washBottom: "#05080f",
                  bezel: "#0e2a3a", bezelGlow: "#46e6ff", rim: "#46e6ff", tick: "#c8f6ff",
                  bigNum: "#eafcff", unit: "#6fd8f0", needle: "#7ff0ff", battery: "#46e6ff",
                  cardBg: "#0e2434", accent: "#46e6ff", fxProfile: .lively, neonFx: true),
        SkinPreset(key: "set_funny", name: "套系·搞笑日漫", shape: .squircle, winShape: .square,
                  wallpaper: "ip_funny.jpg", washTop: "#2c2438", washBottom: "#120e1c",
                  bezel: "#3a2440", bezelGlow: "#ff7ab8", rim: "#ff7ab8", tick: "#ffe9a8",
                  bigNum: "#fff6fb", unit: "#ffb0d4", needle: "#ffd23a", battery: "#ff7ab8",
                  cardBg: "#3a1c34", accent: "#ff7ab8", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "set_pirate", name: "套系·热血航海", shape: .circle, winShape: .arc,
                  wallpaper: "ip_pirate.jpg", washTop: "#12243c", washBottom: "#070d1a",
                  bezel: "#18283e", bezelGlow: "#e0b25e", rim: "#e0b25e", tick: "#f0dcae",
                  bigNum: "#fbf2dc", unit: "#d8b46a", needle: "#e8503a", battery: "#e0b25e",
                  cardBg: "#241c10", accent: "#e0b25e", fxProfile: .lively, neonFx: false),
        SkinPreset(key: "set_ocean", name: "套系·海底卡通", shape: .squircle, winShape: .square,
                  wallpaper: "ip_ocean.jpg", washTop: "#0c2a38", washBottom: "#04121a",
                  bezel: "#0a2c3e", bezelGlow: "#46e6ff", rim: "#46e6ff", tick: "#c8f6ff",
                  bigNum: "#eafcff", unit: "#6fd8f0", needle: "#ff9a6a", battery: "#46e6ff",
                  cardBg: "#0e2838", accent: "#46e6ff", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "set_wuxia", name: "套系·国漫武侠", shape: .circle, winShape: .arc,
                  wallpaper: "ip_wuxia.jpg", washTop: "#16241f", washBottom: "#08100d",
                  bezel: "#1c1914", bezelGlow: "#c8a25a", rim: "#c8a25a", tick: "#e8d9b8",
                  bigNum: "#fbf3e2", unit: "#b89a62", needle: "#e0483a", battery: "#c8a25a",
                  cardBg: "#241f14", accent: "#c8a25a", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "set_xianxia", name: "套系·仙侠修真", shape: .squircle, winShape: .square,
                  wallpaper: "ip_xianxia.jpg", washTop: "#141438", washBottom: "#07071a",
                  bezel: "#1c2640", bezelGlow: "#8ab4ff", rim: "#8ab4ff", tick: "#e6eeff",
                  bigNum: "#ffffff", unit: "#a9c2ff", needle: "#cfe0ff", battery: "#8ab4ff",
                  cardBg: "#16203a", accent: "#8ab4ff", fxProfile: .soft, neonFx: false),
        SkinPreset(key: "set_darkwuxia", name: "套系·暗黑武侠", shape: .circle, winShape: .arc,
                  wallpaper: "ip_darkwuxia.jpg", washTop: "#23272f", washBottom: "#0d0f14",
                  bezel: "#1e1e24", bezelGlow: "#ff2d3f", rim: "#ff2d3f", tick: "#e8e8ec",
                  bigNum: "#ffffff", unit: "#ff8a96", needle: "#ffd23a", battery: "#ff2d3f",
                  cardBg: "#220e12", accent: "#ff2d3f", fxProfile: .lively, neonFx: false),
        SkinPreset(key: "set_jianlai", name: "套系·剑来浩然", shape: .squircle, winShape: .square,
                  wallpaper: "ip_jianlai.jpg", washTop: "#12303a", washBottom: "#07141c",
                  bezel: "#0e2c30", bezelGlow: "#7fe0d0", rim: "#7fe0d0", tick: "#d8f6ee",
                  bigNum: "#f2fffb", unit: "#8fe0d0", needle: "#e8c878", battery: "#e8c878",
                  cardBg: "#12302e", accent: "#7fe0d0", fxProfile: .lively, neonFx: false),
        SkinPreset(key: "set_xianni", name: "套系·仙逆逆天", shape: .squircle, winShape: .square,
                  wallpaper: "ip_xianni.jpg", washTop: "#1c1030", washBottom: "#0a0616",
                  bezel: "#241238", bezelGlow: "#b478ff", rim: "#b478ff", tick: "#ecdfff",
                  bigNum: "#f8f2ff", unit: "#c8a4ff", needle: "#ff5a6a", battery: "#ff5a6a",
                  cardBg: "#241238", accent: "#b478ff", fxProfile: .lively, neonFx: false),
        SkinPreset(key: "set_jianxin", name: "套系·剑心山水", shape: .squircle, winShape: .square,
                  wallpaper: "ip_jianxin.jpg", washTop: "#16302a", washBottom: "#0a1814",
                  bezel: "#143028", bezelGlow: "#8fd8a8", rim: "#8fd8a8", tick: "#e4f6e8",
                  bigNum: "#f4fcf6", unit: "#a8d8b4", needle: "#e8c878", battery: "#e8c878",
                  cardBg: "#163024", accent: "#8fd8a8", fxProfile: .soft, neonFx: false),
        // 【v2.1.9 新增 5 套】来自换肤台源码 PRESETS，含配套本地壁纸（doubao 原图已下载内置）
        SkinPreset(key: "set_cyberguofeng", name: "套系·赛博国潮", shape: .squircle, winShape: .square,
                  wallpaper: "cyberguofeng.jpg", washTop: "#0e2a33", washBottom: "#06121a",
                  bezel: "#0e2c34", bezelGlow: "#3ee6d8", rim: "#3ee6d8", tick: "#d8f6f2",
                  bigNum: "#f2fffd", unit: "#7fe0d8", needle: "#5ff0e0", battery: "#ff5ac8",
                  cardBg: "#123038", accent: "#3ee6d8", fxProfile: .lively, neonFx: true),
        SkinPreset(key: "set_steampunk", name: "套系·曜石黑金", shape: .squircle, winShape: .square,
                  wallpaper: "steampunk.jpg", washTop: "#1a1408", washBottom: "#050403",
                  bezel: "#2a2110", bezelGlow: "#d8b45a", rim: "#e8c874", tick: "#f3e6c2",
                  bigNum: "#fbf3dc", unit: "#d8b45a", needle: "#f0d28a", battery: "#8fd8a8",
                  cardBg: "#241b0c", accent: "#d8b45a", fxProfile: .lively, neonFx: false),
        SkinPreset(key: "set_memphis", name: "套系·青瓷玉润", shape: .squircle, winShape: .square,
                  wallpaper: "memphis.jpg", washTop: "#dcefed", washBottom: "#bfe0dc",
                  bezel: "#16302e", bezelGlow: "#5fb3ab", rim: "#7fd8d0", tick: "#e6f6f2",
                  bigNum: "#f2fbf9", unit: "#c9a86a", needle: "#e8d8a8", battery: "#a8e0c0",
                  cardBg: "#122a28", accent: "#5fb3ab", fxProfile: .lively, neonFx: false),
        SkinPreset(key: "set_energy", name: "套系·星环能量", shape: .circle, winShape: .square,
                  wallpaper: "energy.jpg", washTop: "#061420", washBottom: "#02070d",
                  bezel: "#10242f", bezelGlow: "#3ee6ff", rim: "#3ee6ff", tick: "#d8f6ff",
                  bigNum: "#f2fdff", unit: "#5fd8f0", needle: "#aef4ff", battery: "#5fe0c0",
                  cardBg: "#0e2a38", accent: "#3ee6ff", fx: "energy", fxProfile: .lively, neonFx: true),
        SkinPreset(key: "set_track", name: "套系·赛道红区", shape: .circle, winShape: .square,
                  wallpaper: "track.jpg", washTop: "#1c0608", washBottom: "#070203",
                  bezel: "#1c1416", bezelGlow: "#ff2a2a", rim: "#ff2a2a", tick: "#f4e9e9",
                  bigNum: "#ffffff", unit: "#ff7a82", needle: "#ff3b3b", battery: "#ffd23a",
                  cardBg: "#240c10", accent: "#ff2a2a", fx: "track", fxProfile: .lively, neonFx: false),
        // 【v2.2.2】铂金流光（来自 app_17kmsvq8d0g 换肤台）
        SkinPreset(key: "set_platinum", name: "套系·铂金流光", shape: .circle, winShape: .square,
                  wallpaper: "platinum.jpg", washTop: "#14161c", washBottom: "#05060a",
                  bezel: "#1a1f28", bezelGlow: "#e6c98a", rim: "#e6c98a", tick: "#eef2f7",
                  bigNum: "#fbfdff", unit: "#d8b878", needle: "#f2f6fb", battery: "#e6c98a",
                  cardBg: "#1c2029", accent: "#e6c98a", fx: "platinum", fxProfile: .lively, neonFx: false),
        // 【v2.2.3】极光幻彩 / 熔岩余晖（按换肤台 WALL 壁纸格式新增，开窗用贴盘丝滑）
        SkinPreset(key: "set_aurora", name: "套系·极光幻彩", shape: .circle, winShape: .fitDisc,
                  wallpaper: "aurora.jpg", washTop: "#0a0e28", washBottom: "#061e22",
                  bezel: "#0e1a2c", bezelGlow: "#50f0be", rim: "#50f0be", tick: "#d8fff0",
                  bigNum: "#f2fffb", unit: "#78c8ff", needle: "#8affe0", battery: "#50f0be",
                  cardBg: "#0c1826", accent: "#50f0be", fxProfile: .soft, neonFx: true),
        SkinPreset(key: "set_lava", name: "套系·熔岩余晖", shape: .squircle, winShape: .fitDisc,
                  wallpaper: "lava.jpg", washTop: "#1c080a", washBottom: "#0c0406",
                  bezel: "#1e0c0e", bezelGlow: "#ff6a28", rim: "#ff6a28", tick: "#ffe6d0",
                  bigNum: "#fff4ec", unit: "#ff9a4a", needle: "#ff7a34", battery: "#ffb54a",
                  cardBg: "#1e0d0e", accent: "#ff6a28", fxProfile: .lively, neonFx: false),
        // 【v2.2.5】敦煌·飞天飘带（来自 app_17knexpnuq1 换肤台），全屏贴盘开窗
        SkinPreset(key: "set_dunhuang", name: "敦煌·飞天飘带", shape: .circle, winShape: .fitDisc,
                  wallpaper: "dunhuang.jpg", washTop: "#2a1d10", washBottom: "#0e0905",
                  bezel: "#2c2010", bezelGlow: "#e3c074", rim: "#e3c074", tick: "#f2e4c2",
                  bigNum: "#fbf2dc", unit: "#d8b878", needle: "#f0d28a", battery: "#d9573a",
                  cardBg: "#2c1e0e", accent: "#e3c074", fx: "dunhuang", fxProfile: .soft, neonFx: false),
        // 【v2.2.6】许嵩·荧光星海（来自 app_17kndzdqzzp 换肤台），全屏贴盘开窗 + 荧光环绕
        SkinPreset(key: "set_xusong", name: "许嵩·荧光星海", shape: .circle, winShape: .fitDisc,
                  wallpaper: "xusong.jpg", washTop: "#180b2c", washBottom: "#070312",
                  bezel: "#1c1030", bezelGlow: "#b46bff", rim: "#b46bff", tick: "#ece4ff",
                  bigNum: "#f6f1ff", unit: "#c9a6ff", needle: "#e6dcff", battery: "#ff5cc8",
                  cardBg: "#241240", accent: "#b46bff", fx: "xusong", fxProfile: .soft, neonFx: true),
        // 【v2.7.1 黑背景修复】红蓝掌机·Joy-Con（来自 app_17kned0tj1h?skin=set_console 换肤台真实定义）
        // 左盘青蓝 #38d6f5 / 右盘音乐红 #ff3c28 / 深灰蓝背景、无壁纸。
        // 【根因】原 winShape=.arc 只开中间小窗，窗外是深色 wash(#11141d/#07080d) → 整屏看着是黑背景！
        // 【修复】改为 .fitDisc：整屏开窗、双盘咬腰，真实高德地图铺满全屏，才是参考图"地图铺满+双盘"效果。
        SkinPreset(key: "set_console", name: "红蓝掌机·Joy-Con", shape: .circle, winShape: .fitDisc,
                  wallpaper: "", washTop: "#11141d", washBottom: "#07080d",
                  bezel: "#0e2c3a", bezelGlow: "#38d6f5", rim: "#19c3e8", tick: "#e2f8ff",
                  bigNum: "#ffffff", unit: "#9fe8f5", needle: "#bfefff", battery: "#38d6f5",
                  cardBg: "#3a0e0a", accent: "#38d6f5", fx: "console", fxProfile: .soft, neonFx: false),
        // 【v2.13.3】霓虹夜跑·像素都市（set_console2）：console2 掌机皮肤第二配色。
        // 与红蓝掌机同一机制(console 游戏层 + 左右青红盘)，但背景更亮——wash #081620→#040d14、
        // 带 0.70 透明度的青蓝夜色。网页 winShape=arc 会导致整屏黑背景(旧坑)，
        // 故内置强制 fitDisc：整屏开窗、双盘咬腰、真实高德地图铺满，才是设计效果。
        SkinPreset(key: "set_console2", name: "霓虹夜跑·像素都市", shape: .circle, winShape: .fitDisc,
                  wallpaper: "", washTop: "#081620", washBottom: "#040d14",
                  bezel: "#2a3040", bezelGlow: "#38d6f5", rim: "#19c3e8", tick: "#e2f8ff",
                  bigNum: "#ffffff", unit: "#9fe8f5", needle: "#bfefff", battery: "#38d6f5",
                  cardBg: "#3a0e0a", accent: "#38d6f5", fx: "console", fxProfile: .soft, neonFx: false),
        // 【v2.9.0】江南烟雨·古诗词（来自换肤台 app_17kned0tj1h?skin=set_yanyu，三层真实定义）
        // 烟青灰绿水乡：远山/雾/春燕/斜雨丝/白墙黛瓦/红灯笼/石拱桥/乌篷船油纸伞/竖排诗。
        // wash 浅色偏灰绿（#24383c→#101c1f），imgSrc 为空——装饰全靠 SkinDecorLayer 的 motion="yanyu" 绘制。
        SkinPreset(key: "set_yanyu", name: "江南烟雨·古诗词", shape: .circle, winShape: .arc,
                  wallpaper: "", washTop: "#24383c", washBottom: "#101c1f",
                  bezel: "#1d3436", bezelGlow: "#a8d0c6", rim: "#6fae9e", tick: "#e8f2ef",
                  bigNum: "#f4faf8", unit: "#e3c074", needle: "#f0d28a", battery: "#d9573a",
                  cardBg: "#1d3436", accent: "#a8d0c6", motion: "yanyu", fxProfile: .soft, neonFx: false),
        // 【v2.9.0】白地青花·瓷韵（来自换肤台 ?skin=set_qinghua_white，三层真实定义）
        // 浅底深字：白瓷青白底 + 钴蓝青花（水波/莲花/竖排诗）。lightStyle 让盘面转浅底深字。
        SkinPreset(key: "set_qinghua_white", name: "白地青花·瓷韵", shape: .circle, winShape: .arc,
                  wallpaper: "", washTop: "#f4f9fd", washBottom: "#d8e7f3",
                  bezel: "#fbfdff", bezelGlow: "#1f5fa8", rim: "#2f6fb8", tick: "#1f5fa8",
                  bigNum: "#123a66", unit: "#1f5fa8", needle: "#123a66", battery: "#d9573a",
                  // 音乐卡用中蓝而非网页浅白：App 音乐盘文字为白色，蓝底保证可读
                  cardBg: "#2f6fb8", accent: "#1f5fa8", motion: "white", fxProfile: .soft, neonFx: false),
        // 【v2.12.0】国潮醒狮·锦鲤（来自换肤台 app_17kned0tj1h?skin=set_xingshi，三层真实定义）
        // 暗红渐变底（#3a120c→#160604）+ 中国红 #e0442a + 描金 #f0c878；无壁纸 imgSrc:null。
        // 装饰全靠 BuiltInDecor 的 xingshi decor（金粉上浮/红金彩片/水面流光/涟漪/气泡/环绕字）。
        SkinPreset(key: "set_xingshi", name: "国潮醒狮·锦鲤", shape: .circle, winShape: .arc,
                  wallpaper: "", washTop: "#3a120c", washBottom: "#160604",
                  bezel: "#3a120c", bezelGlow: "#f0c878", rim: "#f0c878", tick: "#f6e6d2",
                  bigNum: "#fdf3e0", unit: "#f0c878", needle: "#ffd98a", battery: "#e0442a",
                  cardBg: "#3a120c", accent: "#e0442a", motion: "xingshi", fxProfile: .soft, neonFx: false),
        // 【v2.14.0】许嵩·断桥残雪（冬天离别主题）：寒夜蓝 + 月白，全屏贴盘开窗。
        // 装饰层走 BuiltInDecor 的 duqiao decor（漫天飞雪/寒月呼吸/断桥拱影/湖面涟漪/
        // 书法大字「断桥残雪」+朱砂印、竖排诗句、《断桥残雪》悬浮歌词句），全部数据驱动。
        SkinPreset(key: "set_duqiao", name: "许嵩·断桥残雪", shape: .circle, winShape: .fitDisc,
                  wallpaper: "", washTop: "#0b1c2b", washBottom: "#060d14",
                  bezel: "#0e2233", bezelGlow: "#bcdcf0", rim: "#7fa8c4", tick: "#dcebf5",
                  bigNum: "#f4fbff", unit: "#a9c9dc", needle: "#eef6fb", battery: "#bcdcf0",
                  cardBg: "#0e2334", accent: "#bcdcf0", fx: "duqiao", motion: "duqiao", fxProfile: .soft, neonFx: false),
        // 【v2.14.2】许嵩《有何不可》·多巴胺：明亮暖色，壁纸自带音符/彩虹/云朵。
        // 装饰层气泡/音符/光斑/轻尘/格洛米 + 竖排诗 + 悬浮歌词，全数据驱动。
        SkinPreset(key: "set_hebuke", name: "有何不可·多巴胺", shape: .circle, winShape: .fitDisc,
                   wallpaper: "ip_hebuke", washTop: "#bfe8ff", washBottom: "#fdf3d6",
                   bezel: "#ffd8a8", bezelGlow: "#ffc93c", rim: "#ff9f43", tick: "#3a4a63",
                   bigNum: "#2b3a55", unit: "#ff6b9d", needle: "#ff5a7a", battery: "#2fb8a8",
                   cardBg: "#fff7e6", accent: "#ff8c42", fx: "hebuke", motion: "hebuke", fxProfile: .soft, neonFx: false),
        // 【v2.14.2】许嵩《宿敌》·江湖宿命：深色江湖，壁纸自带灯笼/星河/远山/水面。
        // 装饰层飘雪/斜雨/灯笼光晕/星河/暗红花瓣 + 竖排诗 + 悬浮歌词，全数据驱动。
        SkinPreset(key: "set_sudi", name: "宿敌·江湖宿命", shape: .circle, winShape: .fitDisc,
                   wallpaper: "ip_sudi", washTop: "#0d161a", washBottom: "#101d20",
                   bezel: "#16242a", bezelGlow: "#c9a86a", rim: "#c9a86a", tick: "#c9a86a",
                   bigNum: "#f0e8d8", unit: "#d94b3a", needle: "#d94b3a", battery: "#c9a86a",
                   cardBg: "#16242a", accent: "#c83a3a", fx: "sudi", motion: "sudi", fxProfile: .soft, neonFx: false),
        // 【v2.18.63】信息优先·驾驶专用：参考汽车数字仪表「信息优先」范式，
        // 无壁纸无装饰无特效，深底白字高对比，配合盘外细限速环，强日光一瞥可读。
        SkinPreset(key: "info_first", name: "信息优先·驾驶专用", shape: .circle, winShape: .arc,
                   wallpaper: "", washTop: "#0b1117", washBottom: "#05080b",
                   bezel: "#0d141a", bezelGlow: "#3ee0c8", rim: "#3ee0c8", tick: "#7a8f9e",
                   bigNum: "#ffffff", unit: "#a9c2d0", needle: "#3ee0c8", battery: "#3ee0c8",
                   cardBg: "#0d141a", accent: "#3ee0c8", fxProfile: .quiet, neonFx: false),
        // 【v2.18.66】驾驶专用补两套：正午强光白底黑字 / 夜间琥珀低眩光。
        // 无壁纸、无律动、无指针光效，强光与夜间都一眼可读，旧机也更顺。
        SkinPreset(key: "sunlight", name: "强光日间·白底黑字", shape: .circle, winShape: .arc,
                   wallpaper: "", washTop: "#dfe8ee", washBottom: "#b7c7d2",
                   bezel: "#edf3f7", bezelGlow: "#126e8a", rim: "#126e8a", tick: "#425869",
                   bigNum: "#0b1822", unit: "#36566b", needle: "#d92b3a", battery: "#126e8a",
                   cardBg: "#e8eff4", accent: "#126e8a", fxProfile: .quiet, neonFx: false),
        SkinPreset(key: "night", name: "夜间护眼·琥珀", shape: .circle, winShape: .arc,
                   wallpaper: "", washTop: "#090704", washBottom: "#030202",
                   bezel: "#0e0b06", bezelGlow: "#e5a23c", rim: "#e5a23c", tick: "#7a6242",
                   bigNum: "#ffc978", unit: "#b7905c", needle: "#ff8f3c", battery: "#e5a23c",
                   cardBg: "#120d07", accent: "#e5a23c", fxProfile: .quiet, neonFx: false),
    ]

    static func preset(forKey key: String) -> SkinPreset? { all.first { $0.key == key } }

    /// 【v2.18.69】动效全部由每套 SkinPreset 自身的 fxProfile / neonFx 决定，
    /// 不再按 key 硬编码分组；新增预设只要填对档位即可，不会漏进特判表。
    static func rhythm(forKey key: String) -> String {
        preset(forKey: key)?.fxProfile.rhythm ?? SkinFxProfile.soft.rhythm
    }

    /// 指针光效：静态档 off，轻呼吸/动感档 pulse，neonFx 预设升级 both
    static func needleFx(forKey key: String) -> String {
        guard let p = preset(forKey: key) else { return SkinFxProfile.soft.needleFx() }
        return p.fxProfile.needleFx(neon: p.neonFx)
    }

    static func customSkin(_ p: SkinPreset) -> CustomSkin {
        var s = CustomSkin()
        s.name = p.name
        s.accent = p.accent
        s.dialArc = p.rim
        s.dialTick = p.tick
        s.dialBig = p.bigNum
        s.dialUnit = p.unit
        s.needle = p.needle
        s.dialFace = [p.bezel, p.bezelGlow]
        s.wash = [p.washTop, p.washBottom]
        s.background = p.washTop
        s.musicCard = [p.cardBg]
        s.musicTitle = p.bigNum
        s.musicSub = p.unit
        s.shape = p.shape.rawValue
        s.winShape = p.winShape.rawValue
        s.wallpaper = p.wallpaper
        // 【v2.18.69】内置套系动效直接读预设自身档位，零 key 特判
        s.rhythm = p.fxProfile.rhythm
        s.needleFx = p.fxProfile.needleFx(neon: p.neonFx)
        s.bezelStyle = p.bezelGlow.lowercased() == "#38e1d6" ? "glow" : ""
        s.fx = p.fx
        s.dialStyle = p.dialStyle
        s.needleStyle = p.needleStyle
        // 【v2.9.0】优先用独立 motion；未设则回退 fx（换肤台两者常一致，保持旧皮肤行为）
        s.motion = p.motion.isEmpty ? p.fx : p.motion
        // 【v2.11.6】数据驱动装饰层：内置皮肤若配了 decor 数据，优先走 GenericDecorLayer，
        // 还原网页的完整装饰（大字诗句/印章/远山雾雨等），不再受写死的 SkinDecorLayer 限制。
        if let decor = BuiltInDecor.json(forKey: p.key) {
            s.decorJSON = decor
            s.motion = ""   // 有 decor 时清空 motion，避免 SkinDecorLayer 与 GenericDecorLayer 重复渲染
        }
        return s
    }
}
