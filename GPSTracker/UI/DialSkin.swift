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

    /// 【v2.7.2】红蓝掌机·Joy-Con：右盘（音乐盘）专用红色主题。
    /// 网页原版左盘青 #38d6f5 / 右盘红 #ff3c28，App 原本两盘共用一套 palette 导致右盘外圈也是青色，
    /// 丢失"红蓝"对比。这里只替换辉光/内圈/强调/电量为主红，盘面/刻度/大字沿用青盘设计，
    /// 从而做到左青右红而不动左盘。
    func joyConRed() -> SkinPalette {
        var p = self
        p.bezelGlow = SafeColor.make("#ff3c28", fallback: p.bezelGlow)
        p.rim = SafeColor.make("#ff3c28", fallback: p.rim)
        p.accent = SafeColor.make("#ff3c28", fallback: p.accent)
        p.battery = SafeColor.make("#ffd23a", fallback: p.battery) // 网页原版电量黄 #ffd23a
        p.cardBg = SafeColor.make("#3a0e0a", fallback: p.cardBg)   // 暗红音乐卡
        return p
    }
}

enum DialSkin: String, CaseIterable, Identifiable, Equatable {
    case classic    // 原版经典：黑银 + 红针
    case sport      // 赛道红：黑 + 激情红
    case ocean      // 深海蓝：黑 + 冰蓝
    case neon       // 霓虹绿：黑 + 荧光绿
    case amber      // 琥珀黄：黑 + 暖黄
    case ivory      // 象牙白：浅盘 + 深灰
    case cyber      // 科技风：深空蓝 + 电光青紫
    case aurora     // 极光：墨绿 + 青绿渐变
    case anime      // 动漫风：樱粉 + 梦幻紫
    case carbon     // 碳纤：纯黑 + 金属银
    case sunset     // 落日：暗紫 + 橙粉
    case mint       // 薄荷：深灰绿 + 清新青
    case neonGrid   // 赛博网格：AI 盘面 + 电光青
    case mechaCore  // 机甲核心：AI 盘面 + 熔金橙
    case sakuraMist // 樱花薄雾：AI 盘面 + 樱粉
    case carMachine // 【v2.18.31】苹果车机风：浅灰盘 / 深字 / 蓝色氛围环（参考坦克车机仪表）

    var id: String { rawValue }

    var name: String {
        switch self {
        case .classic: return "原版经典"
        case .sport:   return "赛道红"
        case .ocean:   return "深海蓝"
        case .neon:    return "霓虹绿"
        case .amber:   return "琥珀黄"
        case .ivory:   return "象牙白"
        case .cyber:   return "科技风"
        case .aurora:  return "极光"
        case .anime:   return "动漫风"
        case .carbon:  return "碳纤"
        case .sunset:  return "落日"
        case .mint:    return "薄荷"
        case .neonGrid:   return "赛博网格"
        case .mechaCore:  return "机甲核心"
        case .sakuraMist: return "樱花薄雾"
        case .carMachine: return "苹果车机风"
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
        case .cyber:   return "cpu.fill"
        case .aurora:  return "sparkles"
        case .anime:   return "heart.fill"
        case .carbon:  return "square.grid.3x3.fill"
        case .sunset:  return "sunrise.fill"
        case .mint:    return "leaf.fill"
        case .neonGrid:   return "circle.hexagongrid.fill"
        case .mechaCore:  return "gearshape.2.fill"
        case .sakuraMist: return "heart.circle.fill"
        case .carMachine: return "car.fill"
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
        case .cyber:
            return SkinPalette(
                bezel: Color(red: 0.04, green: 0.08, blue: 0.18), bezelGlow: Theme.cyan.opacity(0.45),
                rim: Theme.cyan.opacity(0.55),
                tick: Color(red: 0.55, green: 0.92, blue: 1.0), bigNum: .white,
                unit: Color(red: 0.55, green: 0.75, blue: 1.0).opacity(0.9),
                needle: Color(red: 0.20, green: 0.95, blue: 1.0),
                battery: Theme.purple,
                cardBg: Color(red: 0.03, green: 0.06, blue: 0.15), accent: Theme.cyan)
        case .aurora:
            return SkinPalette(
                bezel: Color(red: 0.03, green: 0.12, blue: 0.11), bezelGlow: Theme.green.opacity(0.35),
                rim: Color(red: 0.20, green: 0.95, blue: 0.72).opacity(0.5),
                tick: Color(red: 0.72, green: 1.0, blue: 0.88), bigNum: .white,
                unit: Color(red: 0.45, green: 0.90, blue: 0.78).opacity(0.9),
                needle: Color(red: 0.25, green: 1.0, blue: 0.70),
                battery: Color(red: 0.20, green: 0.85, blue: 0.95),
                cardBg: Color(red: 0.02, green: 0.10, blue: 0.09), accent: Color(red: 0.30, green: 1.0, blue: 0.80))
        case .anime:
            return SkinPalette(
                bezel: Color(red: 0.16, green: 0.07, blue: 0.16), bezelGlow: Color(red: 1, green: 0.45, blue: 0.75).opacity(0.4),
                rim: Color(red: 1, green: 0.55, blue: 0.80).opacity(0.5),
                tick: Color(red: 1, green: 0.88, blue: 0.95), bigNum: .white,
                unit: Color(red: 1, green: 0.72, blue: 0.88).opacity(0.95),
                needle: Color(red: 1, green: 0.35, blue: 0.65),
                battery: Color(red: 0.75, green: 0.45, blue: 1.0),
                cardBg: Color(red: 0.12, green: 0.05, blue: 0.12), accent: Color(red: 1, green: 0.45, blue: 0.75))
        case .carbon:
            return SkinPalette(
                bezel: Color(white: 0.10), bezelGlow: .black,
                rim: Color.white.opacity(0.28),
                tick: Color(white: 0.92), bigNum: .white, unit: Color(white: 0.58),
                needle: Color(white: 0.95),
                battery: Color(white: 0.85),
                cardBg: Color(white: 0.07), accent: Color(white: 0.80))
        case .sunset:
            return SkinPalette(
                bezel: Color(red: 0.16, green: 0.07, blue: 0.14), bezelGlow: Theme.orange.opacity(0.35),
                rim: Theme.orange.opacity(0.45),
                tick: Color(red: 1, green: 0.90, blue: 0.82), bigNum: .white,
                unit: Color(red: 1, green: 0.70, blue: 0.55).opacity(0.9),
                needle: Color(red: 1, green: 0.45, blue: 0.35),
                battery: Color(red: 1, green: 0.55, blue: 0.30),
                cardBg: Color(red: 0.12, green: 0.05, blue: 0.10), accent: Theme.orange)
        case .mint:
            return SkinPalette(
                bezel: Color(red: 0.06, green: 0.12, blue: 0.11), bezelGlow: .black,
                rim: Color(red: 0.40, green: 0.95, blue: 0.85).opacity(0.4),
                tick: Color(red: 0.85, green: 1.0, blue: 0.95), bigNum: .white,
                unit: Color(red: 0.60, green: 0.90, blue: 0.82).opacity(0.9),
                needle: Color(red: 0.30, green: 0.90, blue: 0.78),
                battery: Color(red: 0.35, green: 0.85, blue: 0.72),
                cardBg: Color(red: 0.04, green: 0.10, blue: 0.09), accent: Color(red: 0.40, green: 0.95, blue: 0.82))
        case .neonGrid:
            return SkinPalette(
                bezel: Color(red: 0.03, green: 0.07, blue: 0.16), bezelGlow: Theme.cyan.opacity(0.55),
                rim: Theme.cyan.opacity(0.62),
                tick: Color(red: 0.62, green: 0.95, blue: 1.0), bigNum: .white,
                unit: Color(red: 0.58, green: 0.80, blue: 1.0).opacity(0.92),
                needle: Color(red: 0.30, green: 1.0, blue: 0.95),
                battery: Theme.purple,
                cardBg: Color(red: 0.02, green: 0.05, blue: 0.13), accent: Theme.cyan)
        case .mechaCore:
            return SkinPalette(
                bezel: Color(red: 0.11, green: 0.09, blue: 0.07), bezelGlow: Theme.orange.opacity(0.45),
                rim: Color(red: 1.0, green: 0.66, blue: 0.25).opacity(0.55),
                tick: Color(red: 1.0, green: 0.92, blue: 0.80), bigNum: .white,
                unit: Color(red: 1.0, green: 0.76, blue: 0.45).opacity(0.92),
                needle: Color(red: 1.0, green: 0.56, blue: 0.16),
                battery: Color(red: 1.0, green: 0.72, blue: 0.22),
                cardBg: Color(red: 0.10, green: 0.08, blue: 0.06), accent: Theme.orange)
        case .sakuraMist:
            return SkinPalette(
                bezel: Color(red: 0.13, green: 0.07, blue: 0.14), bezelGlow: Color(red: 1, green: 0.45, blue: 0.72).opacity(0.45),
                rim: Color(red: 1, green: 0.62, blue: 0.82).opacity(0.55),
                tick: Color(red: 1, green: 0.90, blue: 0.96), bigNum: .white,
                unit: Color(red: 1, green: 0.74, blue: 0.88).opacity(0.95),
                needle: Color(red: 1, green: 0.42, blue: 0.68),
                battery: Color(red: 0.82, green: 0.52, blue: 1.0),
                cardBg: Color(red: 0.10, green: 0.05, blue: 0.11), accent: Color(red: 1, green: 0.50, blue: 0.76))
        case .carMachine:
            // 苹果车机风：浅灰白盘面 + 深灰字 + 冰蓝氛围环，接近坦克车机仪表实拍
            return SkinPalette(
                bezel: Color(red: 0.93, green: 0.94, blue: 0.95), bezelGlow: Color(red: 0.29, green: 0.56, blue: 0.90).opacity(0.30),
                rim: Color.white.opacity(0.85),
                tick: Color(red: 0.17, green: 0.19, blue: 0.22), bigNum: Color(red: 0.11, green: 0.13, blue: 0.16),
                unit: Color(red: 0.42, green: 0.46, blue: 0.52),
                needle: Color(red: 0.18, green: 0.48, blue: 0.82),
                battery: Color(red: 0.18, green: 0.48, blue: 0.82),
                cardBg: Color(white: 0.16), accent: Color(red: 0.18, green: 0.48, blue: 0.86))
        }
    }

    /// AI 绘制的盘面纹理资源名（nil 表示纯色盘面）
    var faceImage: String? {
        switch self {
        case .neonGrid:   return "dial_neongrid"
        case .mechaCore:  return "dial_mecha"
        case .sakuraMist: return "dial_sakura"
        default:          return nil
        }
    }

    /// 【v2.18.46】原创卡通可爱皮肤配色：奶油橘 + 薄荷绿（叠在车机风上的开关）
    static var cutePalette: SkinPalette {
        SkinPalette(
            bezel: Color(red: 1.0, green: 0.94, blue: 0.85),          // 奶油底
            bezelGlow: Color(red: 1.0, green: 0.66, blue: 0.32).opacity(0.45),
            rim: Color.white.opacity(0.9),
            tick: Color(red: 0.55, green: 0.36, blue: 0.22),          // 暖棕刻度
            bigNum: Color(red: 0.42, green: 0.26, blue: 0.16),        // 深棕大数字
            unit: Color(red: 0.62, green: 0.46, blue: 0.32),
            needle: Color(red: 1.0, green: 0.55, blue: 0.25),         // 橘色指针
            battery: Color(red: 0.35, green: 0.82, blue: 0.60),       // 薄荷绿电量
            cardBg: Color(red: 0.98, green: 0.90, blue: 0.78),
            accent: Color(red: 1.0, green: 0.58, blue: 0.30)          // 橘色强调
        )
    }

    /// 浅色皮肤（盘面为浅色，需切换部分文字/蒙层策略）
    var isLight: Bool { self == .ivory || self == .carMachine }

    /// 盘面底色
    var faceColor: Color { isLight ? Color(white: 0.90) : .black }
}
