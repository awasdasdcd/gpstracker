import SwiftUI

/// 氛围遮罩皮肤：铺在地图之上、双盘之下的盘外暗区氛围层。
/// 移植自换肤预览台的三层换肤第①层（背景遮罩），只影响盘外氛围，
/// 不碰盘面刻度，也只在中间开窗以外铺设，保证地图路网始终清晰。
struct AtmospherePalette {
    var wash: [Color]          // 氛围底色渐变（对角）
    var tint: Color            // 轻压暗层
    var tintOpacity: Double
    var vignette: Double       // 四边暗角强度
    var ring: Color            // 盘后底盘阴影环色
    var glow: Color            // 盘后辉光弧
    var glowOpacity: Double
    var deco: Deco             // 盘外装饰纹理
    var decoColor: Color
    var spots: [Spot]          // 氛围光斑

    enum Deco: String { case none, grid, dots, diag }
    struct Spot {
        var x: CGFloat         // 归一化 0...1（相对画布宽）
        var y: CGFloat
        var r: CGFloat         // 归一化（相对画布宽）
        var color: Color
        var opacity: Double
    }
}

enum AtmosphereSkin: String, CaseIterable, Identifiable, Equatable {
    case none          // 关闭氛围层（保持原样，只留系统暗角）
    case cyber         // 青黑暗角
    case amber         // 暖金氛围
    case mecha         // 机甲夜景
    case sakura        // 萌系云朵
    case pixel         // 像素夜景
    case ice           // 极地冰蓝
    case forest        // 墨林深绿
    case ember         // 熔岩暗红
    case midnight      // 月夜靛蓝
    case noir          // 黑金奢雅
    case aurora        // 极光青绿
    case graphite      // 炭灰无彩

    var id: String { rawValue }

    var name: String {
        switch self {
        case .none:      return "原生"
        case .cyber:     return "青黑暗角"
        case .amber:     return "暖金氛围"
        case .mecha:     return "机甲夜景"
        case .sakura:    return "萌系云朵"
        case .pixel:     return "像素夜景"
        case .ice:       return "极地冰蓝"
        case .forest:    return "墨林深绿"
        case .ember:     return "熔岩暗红"
        case .midnight:  return "月夜靛蓝"
        case .noir:      return "黑金奢雅"
        case .aurora:    return "极光青绿"
        case .graphite:  return "炭灰无彩"
        }
    }

    var icon: String {
        switch self {
        case .none:      return "circle.slash"
        case .cyber:     return "waveform.path.ecg"
        case .amber:     return "sun.max.fill"
        case .mecha:     return "gearshape.2.fill"
        case .sakura:    return "cloud.fill"
        case .pixel:     return "square.grid.3x3.fill"
        case .ice:       return "snowflake"
        case .forest:    return "leaf.fill"
        case .ember:     return "flame.fill"
        case .midnight:  return "moon.stars.fill"
        case .noir:      return "diamond.fill"
        case .aurora:    return "sparkles"
        case .graphite:  return "circle.lefthalf.filled"
        }
    }

    var palette: AtmospherePalette {
        switch self {
        case .none:
            return AtmospherePalette(
                wash: [Color.clear, Color.clear], tint: .clear, tintOpacity: 0,
                vignette: 0.4, ring: Color(white: 0.05), glow: .clear, glowOpacity: 0,
                deco: .none, decoColor: .clear, spots: [])
        case .cyber:
            return AtmospherePalette(
                wash: [C(0x12,0x30,0x3c), C(0x08,0x13,0x18)], tint: C(0x08,0x13,0x1a), tintOpacity: 0.16,
                vignette: 0.4, ring: C(0x1f,0x30,0x3d), glow: hex("38e1d6"), glowOpacity: 0,
                deco: .none, decoColor: hex("38e1d6"), spots: [])
        case .amber:
            return AtmospherePalette(
                wash: [C(0x2c,0x1f,0x0e), C(0x12,0x0b,0x04)], tint: C(0x18,0x0f,0x06), tintOpacity: 0.16,
                vignette: 0.38, ring: C(0x3a,0x2e,0x1a), glow: hex("e0a44a"), glowOpacity: 0.22,
                deco: .none, decoColor: hex("e0a44a"), spots: [])
        case .mecha:
            return AtmospherePalette(
                wash: [C(0x16,0x24,0x3f), C(0x0a,0x10,0x20)], tint: C(0x0a,0x13,0x22), tintOpacity: 0.18,
                vignette: 0.38, ring: C(0x26,0x38,0x5a), glow: hex("6f96e6"), glowOpacity: 0.22,
                deco: .grid, decoColor: hex("6f96e6"),
                spots: [.init(x: 0.14, y: 0.30, r: 0.30, color: C(0x2a,0x48,0x7a), opacity: 0.28)])
        case .sakura:
            return AtmospherePalette(
                wash: [C(0x2a,0x1d,0x30), C(0x12,0x0b,0x16)], tint: C(0x16,0x0d,0x1c), tintOpacity: 0.18,
                vignette: 0.38, ring: C(0x3a,0x2e,0x44), glow: hex("ffb3d9"), glowOpacity: 0.22,
                deco: .dots, decoColor: hex("ffb3d9"),
                spots: [.init(x: 0.86, y: 0.68, r: 0.28, color: C(0x5a,0x2a,0x4a), opacity: 0.26)])
        case .pixel:
            return AtmospherePalette(
                wash: [C(0x24,0x1a,0x12), C(0x0d,0x09,0x06)], tint: C(0x16,0x0d,0x06), tintOpacity: 0.18,
                vignette: 0.38, ring: C(0x3a,0x2c,0x18), glow: hex("ffb03a"), glowOpacity: 0.22,
                deco: .grid, decoColor: hex("ffb03a"),
                spots: [.init(x: 0.14, y: 0.64, r: 0.30, color: C(0x5a,0x3a,0x12), opacity: 0.26)])
        case .ice:
            return AtmospherePalette(
                wash: [C(0x16,0x28,0x3a), C(0x0a,0x14,0x1d)], tint: C(0x0a,0x16,0x20), tintOpacity: 0.16,
                vignette: 0.38, ring: C(0x27,0x42,0x5a), glow: hex("7fc9e8"), glowOpacity: 0.18,
                deco: .grid, decoColor: hex("9fd8ee"),
                spots: [.init(x: 0.14, y: 0.31, r: 0.32, color: C(0x2f,0x6f,0x96), opacity: 0.28),
                        .init(x: 0.86, y: 0.69, r: 0.32, color: C(0x24,0x54,0x6e), opacity: 0.22)])
        case .forest:
            return AtmospherePalette(
                wash: [C(0x12,0x24,0x1a), C(0x07,0x0f,0x0a)], tint: C(0x08,0x12,0x0b), tintOpacity: 0.18,
                vignette: 0.4, ring: C(0x23,0x38,0x2a), glow: hex("5fae7a"), glowOpacity: 0.18,
                deco: .none, decoColor: hex("5fae7a"),
                spots: [.init(x: 0.16, y: 0.66, r: 0.34, color: C(0x1f,0x5a,0x36), opacity: 0.30)])
        case .ember:
            return AtmospherePalette(
                wash: [C(0x2a,0x12,0x12), C(0x0d,0x06,0x06)], tint: C(0x14,0x08,0x08), tintOpacity: 0.18,
                vignette: 0.4, ring: C(0x3d,0x22,0x22), glow: hex("ff6a4d"), glowOpacity: 0.20,
                deco: .none, decoColor: hex("ff6a4d"),
                spots: [.init(x: 0.14, y: 0.64, r: 0.32, color: C(0x7a,0x24,0x18), opacity: 0.30)])
        case .midnight:
            return AtmospherePalette(
                wash: [C(0x14,0x1c,0x36), C(0x08,0x0b,0x18)], tint: C(0x0a,0x0e,0x1e), tintOpacity: 0.16,
                vignette: 0.4, ring: C(0x26,0x30,0x56), glow: hex("8fa8ff"), glowOpacity: 0.18,
                deco: .dots, decoColor: hex("c6d4ff"),
                spots: [.init(x: 0.14, y: 0.28, r: 0.30, color: C(0x2a,0x3a,0x7a), opacity: 0.28),
                        .init(x: 0.86, y: 0.30, r: 0.30, color: C(0x24,0x30,0x6a), opacity: 0.22)])
        case .noir:
            return AtmospherePalette(
                wash: [C(0x17,0x14,0x10), C(0x07,0x06,0x04)], tint: C(0x0a,0x08,0x05), tintOpacity: 0.18,
                vignette: 0.42, ring: C(0x33,0x2a,0x1a), glow: hex("d9b45e"), glowOpacity: 0.22,
                deco: .none, decoColor: hex("d9b45e"), spots: [])
        case .aurora:
            return AtmospherePalette(
                wash: [C(0x0f,0x2a,0x26), C(0x07,0x14,0x14)], tint: C(0x08,0x14,0x12), tintOpacity: 0.16,
                vignette: 0.38, ring: C(0x1f,0x44,0x3c), glow: hex("4de8c0"), glowOpacity: 0.20,
                deco: .diag, decoColor: hex("4de8c0"),
                spots: [.init(x: 0.15, y: 0.38, r: 0.34, color: C(0x1f,0x7a,0x66), opacity: 0.26),
                        .init(x: 0.85, y: 0.64, r: 0.34, color: C(0x1a,0x5a,0x7a), opacity: 0.22)])
        case .graphite:
            return AtmospherePalette(
                wash: [C(0x1c,0x1d,0x1f), C(0x0a,0x0a,0x0b)], tint: C(0x0b,0x0b,0x0c), tintOpacity: 0.18,
                vignette: 0.4, ring: C(0x2e,0x2f,0x31), glow: hex("b8bcc2"), glowOpacity: 0.12,
                deco: .none, decoColor: hex("b8bcc2"), spots: [])
        }
    }
}

/// 十六进制色快捷构造
private func hex(_ s: String) -> Color {
    let v = Int(s, radix: 16) ?? 0
    return Color(red: Double((v >> 16) & 0xff) / 255,
                 green: Double((v >> 8) & 0xff) / 255,
                 blue: Double(v & 0xff) / 255)
}
private func C(_ r: Int, _ g: Int, _ b: Int) -> Color {
    Color(red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255)
}
