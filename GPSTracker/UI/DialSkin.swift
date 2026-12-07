import SwiftUI

/// 仪表盘皮肤：一套完整配色，作用于左右双盘。
/// 参考开源卡丁车/赛车仪表配色方案自制，全部为系统色值，无外部图片依赖。
struct SkinPalette {
    var bezel: Color        // 盘外圈
    var bezelGlow: Color    // 外圈投影
    var rim: Color          // 内细圈
    var tick: Color         // 刻度点 / 数字
    var bigNum: Color       // 中心大数字
    var unit: Color         // 单位 / 辅助文字
    var needle: Color       // 指针
    var battery: Color      // 电量弧
    var cardBg: Color       // 音乐卡底色
    var accent: Color       // 强调色（进度条 / 歌词）
}

enum DialSkin: String, CaseIterable, Identifiable, Equatable {
    case classic    // 原版经典：黑银 + 红针
    case sport      // 赛道红：黑 + 激情红
    case ocean      // 深海蓝：黑 + 冰蓝
    case neon       // 霓虹绿：黑 + 荧光绿
    case amber      // 琥珀黄：黑 + 暖黄
    case ivory      // 象牙白：浅盘 + 深灰

    var id: String { rawValue }

    var name: String {
        switch self {
        case .classic: return "原版经典"
        case .sport:   return "赛道红"
        case .ocean:   return "深海蓝"
        case .neon:    return "霓虹绿"
        case .amber:   return "琥珀黄"
        case .ivory:   return "象牙白"
        }
    }

    var icon: String {
        switch self {
        case .classic: return "circle.circle"
        case .sport:   return "flame.fill"
        case .ocean:   return "drop.fill"
        case .neon:    return "bolt.fill"
        case .amber:   return "sun.max.fill"
        case .ivory:   return "circle.fill"
        }
    }

    var palette: SkinPalette {
        switch self {
        case .classic:
            return SkinPalette(
                bezel: Color(white: 0.145), bezelGlow: .black,
                rim: Color.white.opacity(0.18),
                tick: Color(white: 0.93), bigNum: .white, unit: Color(white: 0.62),
                needle: Color(red: 0.93, green: 0.24, blue: 0.28),
                battery: Color(red: 0.93, green: 0.26, blue: 0.30),
                cardBg: Color(white: 0.10), accent: Theme.cyan)
        case .sport:
            return SkinPalette(
                bezel: Color(red: 0.20, green: 0.07, blue: 0.08), bezelGlow: .black,
                rim: Color(red: 1, green: 0.32, blue: 0.33).opacity(0.35),
                tick: Color(red: 1, green: 0.92, blue: 0.92), bigNum: .white,
                unit: Color(red: 1, green: 0.65, blue: 0.65).opacity(0.85),
                needle: Color(red: 1, green: 0.24, blue: 0.20),
                battery: Color(red: 1, green: 0.30, blue: 0.26),
                cardBg: Color(red: 0.12, green: 0.05, blue: 0.06), accent: Theme.red)
        case .ocean:
            return SkinPalette(
                bezel: Color(red: 0.08, green: 0.16, blue: 0.24), bezelGlow: .black,
                rim: Theme.cyan.opacity(0.32),
                tick: Color(red: 0.82, green: 0.96, blue: 1.0), bigNum: .white,
                unit: Color(red: 0.55, green: 0.82, blue: 1.0).opacity(0.9),
                needle: Theme.cyan,
                battery: Color(red: 0.25, green: 0.78, blue: 1.0),
                cardBg: Color(red: 0.04, green: 0.10, blue: 0.16), accent: Theme.cyan)
        case .neon:
            return SkinPalette(
                bezel: Color(red: 0.06, green: 0.14, blue: 0.09), bezelGlow: .black,
                rim: Theme.green.opacity(0.35),
                tick: Color(red: 0.80, green: 1.0, blue: 0.85), bigNum: .white,
                unit: Color(red: 0.55, green: 0.95, blue: 0.65).opacity(0.9),
                needle: Theme.green,
                battery: Color(red: 0.35, green: 1.0, blue: 0.45),
                cardBg: Color(red: 0.03, green: 0.10, blue: 0.05), accent: Theme.green)
        case .amber:
            return SkinPalette(
                bezel: Color(red: 0.20, green: 0.15, blue: 0.05), bezelGlow: .black,
                rim: Theme.orange.opacity(0.35),
                tick: Color(red: 1.0, green: 0.94, blue: 0.78), bigNum: .white,
                unit: Color(red: 1.0, green: 0.82, blue: 0.55).opacity(0.9),
                needle: Theme.orange,
                battery: Color(red: 1.0, green: 0.70, blue: 0.20),
                cardBg: Color(red: 0.14, green: 0.10, blue: 0.04), accent: Theme.orange)
        case .ivory:
            return SkinPalette(
                bezel: Color(white: 0.72), bezelGlow: Color(white: 0.35),
                rim: Color.white.opacity(0.9),
                tick: Color(white: 0.25), bigNum: Color(white: 0.12), unit: Color(white: 0.38),
                needle: Color(red: 0.80, green: 0.18, blue: 0.20),
                battery: Color(red: 0.85, green: 0.30, blue: 0.25),
                cardBg: Color(white: 0.16), accent: Theme.blue)
        }
    }

    /// 浅色皮肤（盘面为浅色，需切换部分文字/蒙层策略）
    var isLight: Bool { self == .ivory }

    /// 盘面底色
    var faceColor: Color { isLight ? Color(white: 0.90) : .black }
}
