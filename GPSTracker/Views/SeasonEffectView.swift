//
//  SeasonEffectView.swift
//  GPSTracker — v2.18.0 四季场景特效
//
//  冬·落雪：雪花飘落 + 在两块表盘上堆积成雪帽，随后缓慢融化，循环往复。
//  夏·落雨：雨丝斜落 + 水珠沿表盘弧面滑落并留下渐隐水痕。
//  秋·落叶：枯叶旋转飘落，左右摇曳。
//  春·飞花：花瓣旋转飘落（补齐四季）。
//
//  全部用 TimelineView + Canvas 绘制，allowsHitTesting(false) 不拦截地图/表盘手势。
//  坐标系与 SpeedometerView 的 GeometryReader 一致：传入的两盘圆心/半径即屏幕坐标。
//

import SwiftUI

// MARK: - 特效档位

enum SeasonEffect: String, CaseIterable, Identifiable, Codable {
    case auto      = "auto"       // 默认：按当前皮肤名自动匹配
    case snow      = "snow"       // 冬·落雪（堆积 + 融化）
    case rain      = "rain"       // 夏·落雨（顺盘滑落）
    case leaf      = "leaf"       // 秋·落叶（飘落旋转）
    case blossom   = "blossom"    // 春·飞花（花瓣飘落）
    case off       = "off"        // 关闭

    var id: String { rawValue }

    var label: String {
        switch self {
        case .auto: return "默认"
        case .snow: return "落雪"
        case .rain: return "落雨"
        case .leaf: return "落叶"
        case .blossom: return "飞花"
        case .off: return "关闭"
        }
    }

    var icon: String {
        switch self {
        case .auto: return "sparkles"
        case .snow: return "snowflake"
        case .rain: return "cloud.rain"
        case .leaf: return "leaf"
        case .blossom: return "flower"
        case .off: return "circle.slash"
        }
    }

    /// 设置页分段开关的四个季节特效档（默认与关闭单独放在总开关里）
    static let seasonCases: [SeasonEffect] = [.auto, .blossom, .rain, .leaf, .snow, .off]

    /// 默认档按皮肤名称/壁纸/主题关键词自动匹配季节特效；无法匹配返回 nil（不渲染）
    static func autoMatch(name: String, wallpaper: String = "", motion: String = "") -> SeasonEffect? {
        let p = (name + " " + wallpaper + " " + motion).lowercased()
        let snowWords = ["雪", "冬", "寒", "霜", "冰", "snow", "winter", "duqiao", "duanqiao", "hulve", "yumu"]
        let rainWords = ["雨", "水", "rain", "yanyu", "xusong", "shuimo", "jiang", "烟雨", "雨幕"]
        let leafWords = ["叶", "秋", "枫", "落", "leaf", "autumn", "maple", "feng", "huang"]
        let flowerWords = ["花", "春", "樱", "桃", "spring", "blossom", "sakura", "hua"]
        if snowWords.contains(where: { p.contains($0) }) { return .snow }
        if rainWords.contains(where: { p.contains($0) }) { return .rain }
        if leafWords.contains(where: { p.contains($0) }) { return .leaf }
        if flowerWords.contains(where: { p.contains($0) }) { return .blossom }
        return nil
    }
}

// MARK: - 主视图

struct SeasonEffectView: View {
    let kind: SeasonEffect
    var leftCenter: CGPoint
    var rightCenter: CGPoint
    var radius: CGFloat

    var body: some View {
        Group {
            switch kind {
            case .snow:
                SnowScene(left: leftCenter, right: rightCenter, r: radius)
            case .rain:
                RainScene(left: leftCenter, right: rightCenter, r: radius)
            case .leaf:
                FallingScene(left: leftCenter, right: rightCenter, r: radius, style: .leaf)
            case .blossom:
                FallingScene(left: leftCenter, right: rightCenter, r: radius, style: .blossom)
            case .auto, .off:
                EmptyView()
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - 冬·落雪（飘落 + 盘面积雪 + 融化）

private struct SnowScene: View {
    let left: CGPoint
    let right: CGPoint
    let r: CGFloat

    private let flakes = (0..<54).map { _ in
        (x: Double.random(in: 0...1), y: Double.random(in: 0...1),
         r: Double.random(in: 1.0...2.6), speed: Double.random(in: 0.10...0.30),
         sway: Double.random(in: 0...6.28), swaySpeed: Double.random(in: 0.6...1.4))
    }

    var body: some View {
        GeometryReader { _ in
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: false)) { timeline in
                Canvas { ctx, size in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    // 飘雪
                    for f in flakes {
                        let fall = (f.y + t * f.speed).truncatingRemainder(dividingBy: 1.0)
                        let x = CGFloat(f.x) * size.width + CGFloat(sin(t * f.swaySpeed + f.sway) * 14)
                        let y = CGFloat(fall) * (size.height + 20) - 10
                        let d = CGFloat(f.r) * 2
                        ctx.fill(Path(ellipseIn: CGRect(x: x - d / 2, y: y - d / 2, width: d, height: d)),
                                 with: .color(Color.white.opacity(0.72)))
                    }
                    // 两盘积雪与融化（错开相位，避免两盘完全同步）
                    if r > 6 {
                        drawSnowCap(&ctx, center: left, radius: r, t: t)
                        drawSnowCap(&ctx, center: right, radius: r, t: t + 3.7)
                    }
                }
            }
        }
    }

    /// 圆盘底部积雪的弓形区域：高度 0→max 堆积，然后回落融化，周期循环
    private func drawSnowCap(_ ctx: inout GraphicsContext, center: CGPoint, radius r: CGFloat, t: Double) {
        let cycle = 26.0
        let ph = (t / cycle).truncatingRemainder(dividingBy: 1.0)
        let maxH = r * 0.44
        let h: CGFloat
        if ph < 0.60 {
            h = CGFloat(ph / 0.60) * maxH
        } else {
            h = CGFloat(max(0, 1.0 - (ph - 0.60) / 0.40)) * maxH
        }
        guard h > 0.6 else { return }

        let dy = r - h                         // 雪面相对圆心的 y（向下为正）
        let half = sqrt(max(0, r * r - dy * dy)) // 雪面与圆的交点半宽
        guard half > 1 else { return }
        let a = atan2(dy, half)                 // 右交点极角

        var p = Path()
        p.move(to: CGPoint(x: center.x - half, y: center.y + dy))
        p.addLine(to: CGPoint(x: center.x + half, y: center.y + dy))
        // 沿下半圆弧采样，从左交点经底部回到右交点，构成弓形积雪
        let N = 28
        for i in 0...N {
            let phi = a + (Double.pi - 2 * a) * Double(i) / Double(N)
            p.addLine(to: CGPoint(x: center.x + r * CGFloat(cos(phi)),
                                  y: center.y + r * CGFloat(sin(phi))))
        }
        p.closeSubpath()
        ctx.fill(p, with: .color(Color.white.opacity(0.70)))

        // 雪面高光线
        var line = Path()
        line.move(to: CGPoint(x: center.x - half, y: center.y + dy))
        line.addLine(to: CGPoint(x: center.x + half, y: center.y + dy))
        ctx.stroke(line, with: .color(Color.white.opacity(0.9)), lineWidth: 1.5)
    }
}

// MARK: - 夏·落雨（雨丝 + 顺表盘滑落的水珠水痕）

private struct RainScene: View {
    let left: CGPoint
    let right: CGPoint
    let r: CGFloat

    private let drops = (0..<58).map { _ in
        (x: Double.random(in: 0...1), y: Double.random(in: 0...1),
         len: Double.random(in: 10...24), speed: Double.random(in: 0.65...1.25),
         alpha: Double.random(in: 0.10...0.28))
    }
    private let beads = (0..<12).map { i in
        (start: i % 2 == 0 ? -72.0 : -108.0,        // 起始极角：盘顶偏右 / 偏左
         end:   i % 2 == 0 ? 112.0 : 68.0,           // 结束极角：滑到盘底
         speed: Double.random(in: 0.9...1.8),
         phase: Double.random(in: 0...1))
    }

    var body: some View {
        GeometryReader { _ in
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: false)) { timeline in
                Canvas { ctx, size in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    // 全屏雨丝
                    for d in drops {
                        let travel = (d.y + t * d.speed * 0.9).truncatingRemainder(dividingBy: 1.0)
                        let x = CGFloat(d.x) * size.width + CGFloat(travel) * 16
                        let y = CGFloat(travel) * (size.height + 40) - 20
                        var p = Path()
                        p.move(to: CGPoint(x: x, y: y))
                        p.addLine(to: CGPoint(x: x - 5, y: y + CGFloat(d.len)))
                        ctx.stroke(p, with: .color(Color(red: 0.78, green: 0.88, blue: 1.0).opacity(d.alpha)),
                                   style: StrokeStyle(lineWidth: 0.9, lineCap: .round))
                    }
                    // 水珠沿两盘弧面滑落
                    if r > 6 {
                        drawBeads(&ctx, center: left, t: t)
                        drawBeads(&ctx, center: right, t: t + 1.1)
                    }
                }
            }
        }
    }

    private func drawBeads(_ ctx: inout GraphicsContext, center: CGPoint, t: Double) {
        for b in beads {
            let cycle = 3.2 + b.speed
            let ph = ((t / cycle) + b.phase).truncatingRemainder(dividingBy: 1.0)
            // 水痕：沿弧向后拖一小段
            var trail = Path()
            let steps = 7
            for k in 0...steps {
                let q = max(0, ph - Double(k) * 0.05)
                let deg = b.start + (b.end - b.start) * q
                let rad = r * (0.74 + 0.20 * sin(q * Double.pi))
                let px = center.x + CGFloat(cos(deg * .pi / 180)) * rad
                let py = center.y + CGFloat(sin(deg * .pi / 180)) * rad
                if k == 0 { trail.move(to: CGPoint(x: px, y: py)) }
                else { trail.addLine(to: CGPoint(x: px, y: py)) }
            }
            ctx.stroke(trail, with: .color(Color(red: 0.72, green: 0.86, blue: 1.0).opacity(0.20)),
                       style: StrokeStyle(lineWidth: 1.2, lineCap: .round))

            // 水珠本体（略微拉长的椭圆）
            let deg = b.start + (b.end - b.start) * ph
            let rad = r * (0.74 + 0.20 * sin(ph * Double.pi))
            let x = center.x + CGFloat(cos(deg * .pi / 180)) * rad
            let y = center.y + CGFloat(sin(deg * .pi / 180)) * rad
            let bw: CGFloat = 1.8, bh: CGFloat = 3.2
            ctx.fill(Path(ellipseIn: CGRect(x: x - bw, y: y - bh, width: bw * 2, height: bh * 2)),
                     with: .color(Color.white.opacity(0.48)))
        }
    }
}

// MARK: - 秋·落叶 / 春·飞花（旋转飘落）

private enum FallStyle {
    case leaf, blossom
}

private struct FallingScene: View {
    let left: CGPoint
    let right: CGPoint
    let r: CGFloat
    let style: FallStyle

    private let items = (0..<24).map { i in
        (x: Double.random(in: 0...1), y: Double.random(in: 0...1),
         size: Double.random(in: 9...15), speed: Double.random(in: 0.06...0.16),
         sway: Double.random(in: 0...6.28), spin: Double.random(in: 0.5...1.6),
         warm: Double.random(in: 0...1), phase: Double(i) * 0.37)
    }

    var body: some View {
        GeometryReader { _ in
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: false)) { timeline in
                Canvas { ctx, size in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    for f in items {
                        let fall = (f.y + t * f.speed).truncatingRemainder(dividingBy: 1.0)
                        let x = CGFloat(f.x) * size.width + CGFloat(sin(t * f.spin + f.sway) * 26)
                        let y = CGFloat(fall) * (size.height + 40) - 20
                        let angle = t * f.spin + f.sway
                        let tf = CGAffineTransform(translationX: x, y: y)
                            .rotated(by: angle)
                        let k = CGFloat(f.size) / 12.0
                        switch style {
                        case .leaf:
                            ctx.fill(leafPath(scale: k).applying(tf), with: .color(leafColor(f.warm)))
                            // 叶脉
                            var vein = Path()
                            vein.move(to: CGPoint(x: 0, y: -7 * k))
                            vein.addLine(to: CGPoint(x: 0, y: 7 * k))
                            ctx.stroke(vein.applying(tf), with: .color(Color.black.opacity(0.18)), lineWidth: 0.8)
                        case .blossom:
                            ctx.fill(blossomPath(scale: k).applying(tf), with: .color(petalColor(f.warm)))
                            let d: CGFloat = 1.6 * k
                            ctx.fill(Path(ellipseIn: CGRect(x: -d, y: -d, width: d * 2, height: d * 2)).applying(tf),
                                     with: .color(Color.yellow.opacity(0.8)))
                        }
                    }
                }
            }
        }
    }

    /// 叶片：两条二次贝塞尔构成的柳叶形（局部坐标，按 scale 缩放）
    private func leafPath(scale: CGFloat) -> Path {
        let h: CGFloat = 7 * scale, w: CGFloat = 3.6 * scale
        var p = Path()
        p.move(to: CGPoint(x: 0, y: -h))
        p.addQuadCurve(to: CGPoint(x: 0, y: h), control: CGPoint(x: w, y: 0))
        p.addQuadCurve(to: CGPoint(x: 0, y: -h), control: CGPoint(x: -w, y: 0))
        return p
    }

    /// 五瓣花（局部坐标，按 scale 缩放）
    private func blossomPath(scale: CGFloat) -> Path {
        var p = Path()
        for i in 0..<5 {
            let a = Double(i) * 2 * Double.pi / 5
            let cx = cos(a) * 4.2 * scale, cy = sin(a) * 4.2 * scale
            let r = 3 * scale
            p.addEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
        }
        return p
    }

    private func leafColor(_ warm: Double) -> Color {
        if warm < 0.34 { return Color(red: 0.85, green: 0.55, blue: 0.18).opacity(0.86) }
        if warm < 0.68 { return Color(red: 0.72, green: 0.32, blue: 0.12).opacity(0.86) }
        return Color(red: 0.62, green: 0.46, blue: 0.14).opacity(0.82)
    }

    private func petalColor(_ warm: Double) -> Color {
        if warm < 0.4 { return Color(red: 1.0, green: 0.72, blue: 0.82).opacity(0.85) }
        if warm < 0.75 { return Color(red: 0.98, green: 0.58, blue: 0.72).opacity(0.85) }
        return Color(red: 1.0, green: 0.86, blue: 0.90).opacity(0.85)
    }
}
