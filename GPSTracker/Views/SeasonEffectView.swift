//
//  SeasonEffectView.swift
//  GPSTracker — v2.18.0 四季场景特效
//
//  冬·落雪：雪花飘落 + 在表盘装饰框顶沿、开窗顶沿堆积成雪檐（中间厚两端薄、边缘毛糙），
//           随后缓慢融化，循环往复；盘内底部保留少量薄雪。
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

    // BEGIN_SEASON_CONFIG
    static let matchPriority: [SeasonEffect] = [.snow, .rain, .leaf, .blossom]
    static let matchKeywords: [SeasonEffect: [String]] = [
        .snow: ["雪", "冬", "寒", "霜", "冰", "snow", "winter", "duqiao", "duanqiao", "hulve", "yumu"],
        .rain: ["雨", "水", "rain", "yanyu", "xusong", "shuimo", "jiang", "烟雨", "雨幕"],
        .leaf: ["叶", "秋", "枫", "落", "leaf", "autumn", "maple", "feng", "huang"],
        .blossom: ["花", "春", "樱", "桃", "spring", "blossom", "sakura", "hua"]
    ]
    // END_SEASON_CONFIG

    /// 默认档按皮肤名称/壁纸/主题关键词自动匹配季节特效；无法匹配返回 nil（不渲染）。
    /// 词表与优先级来自上面的 matchKeywords / matchPriority（由配置表生成）。
    static func autoMatch(name: String, wallpaper: String = "", motion: String = "") -> SeasonEffect? {
        let p = (name + " " + wallpaper + " " + motion).lowercased()
        for kind in matchPriority {
            if let words = matchKeywords[kind], words.contains(where: { p.contains($0.lowercased()) }) {
                return kind
            }
        }
        return nil
    }
}

// MARK: - 主视图

struct SeasonEffectView: View {
    let kind: SeasonEffect
    var leftCenter: CGPoint
    var rightCenter: CGPoint
    var radius: CGFloat
    /// 表盘装饰框边长（≈ radius * 2.12），雪檐贴在框顶；0 表示无框
    var frameSide: CGFloat = 0
    /// 开窗矩形（屏幕坐标），雪檐贴在开窗顶边；nil 表示无开窗
    var windowRect: CGRect? = nil

    var body: some View {
        Group {
            switch kind {
            case .snow:
                SnowScene(left: leftCenter, right: rightCenter, r: radius,
                          frameSide: frameSide, windowRect: windowRect)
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
    let frameSide: CGFloat
    let windowRect: CGRect?

    private let flakes = (0..<54).map { _ in
        (x: Double.random(in: 0...1), y: Double.random(in: 0...1),
         r: Double.random(in: 1.0...2.6), speed: Double.random(in: 0.10...0.30),
         sway: Double.random(in: 0...6.28), swaySpeed: Double.random(in: 0.6...1.4))
    }
    /// 雪檐毛边用的固定随机种子（每个边框一条，避免每帧抖动）
    private let seed: Double = Double.random(in: 0...100)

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

                    // ① 表盘装饰框顶沿的雪檐（落在朝上的框边上，真雪效果）
                    if frameSide > 6 {
                        let side = frameSide
                        let corner = side * 0.24
                        // 圆角矩形顶边：左右各内收一个圆角半径
                        let topY = left.y - side / 2
                        drawSnowRim(&ctx, x0: left.x - side / 2 + corner,
                                    x1: left.x + side / 2 - corner, baseY: topY,
                                    maxH: side * 0.115, t: t, seed: seed)
                        drawSnowRim(&ctx, x0: right.x - side / 2 + corner,
                                    x1: right.x + side / 2 - corner, baseY: right.y - side / 2,
                                    maxH: side * 0.115, t: t + 1.9, seed: seed + 7)
                    }

                    // ② 开窗顶沿的雪檐（贴盘框顶边）
                    if let win = windowRect, win.width > 20 {
                        drawSnowRim(&ctx, x0: win.minX + 6, x1: win.maxX - 6,
                                    baseY: win.minY, maxH: min(win.width * 0.035, 9),
                                    t: t + 4.3, seed: seed + 13)
                    }

                    // ③ 盘内底部少量薄雪（雪落进盘里的部分，减弱避免盖住读数）
                    if r > 6 {
                        drawSnowCap(&ctx, center: left, radius: r, t: t)
                        drawSnowCap(&ctx, center: right, radius: r, t: t + 3.7)
                    }
                }
            }
        }
    }

    /// 朝上边框的雪檐：底边贴框顶线，上缘中间厚两端薄、带细碎起伏（多正弦叠加），
    /// 周期堆积→融化。真实感来自：钟形厚度包络 + 不规则毛边 + 顶部高光。
    private func drawSnowRim(_ ctx: inout GraphicsContext, x0: CGFloat, x1: CGFloat,
                             baseY: CGFloat, maxH: CGFloat, t: Double, seed: Double) {
        guard x1 > x0, maxH > 0.5 else { return }
        let cycle = 26.0
        let ph = (t / cycle).truncatingRemainder(dividingBy: 1.0)
        let grow: Double
        if ph < 0.58 { grow = ph / 0.58 }
        else { grow = max(0, 1.0 - (ph - 0.58) / 0.42) }
        let h = CGFloat(grow) * maxH
        guard h > 0.6 else { return }

        let N = 44
        let width = x1 - x0
        // 采样上缘点：(x, y)，y 越小越高（雪越厚）
        var top: [CGPoint] = []
        top.reserveCapacity(N + 1)
        for i in 0...N {
            let u = Double(i) / Double(N)              // 0...1
            let x = x0 + width * CGFloat(u)
            // 钟形包络：中间厚、两端薄（sin^0.7），边缘更自然收口
            let envelope = pow(sin(Double.pi * u), 0.7)
            // 多频正弦叠加做毛糙雪脊，seed 固定 → 每帧形状稳定，只随 h 增高
            let wobble = 1.0
                + 0.16 * sin(u * 17 + seed)
                + 0.10 * sin(u * 33 - seed * 0.7)
                + 0.06 * sin(u * 51 + seed * 1.3)
            let thick = max(0, h * CGFloat(envelope) * CGFloat(wobble))
            top.append(CGPoint(x: x, y: baseY - thick))
        }

        // 填充雪檐主体
        var p = Path()
        p.move(to: CGPoint(x: x0, y: baseY))
        for pt in top { p.addLine(to: pt) }
        p.addLine(to: CGPoint(x: x1, y: baseY))
        p.closeSubpath()
        ctx.fill(p, with: .color(Color.white.opacity(0.92)))

        // 顶部高光：沿雪脊描一条更亮的细线
        var hi = Path()
        for (i, pt) in top.enumerated() {
            if i == 0 { hi.move(to: pt) } else { hi.addLine(to: pt) }
        }
        ctx.stroke(hi, with: .color(Color.white.opacity(0.95)),
                   style: StrokeStyle(lineWidth: 1.1, lineCap: .round, lineJoin: .round))

        // 框边接触处淡淡的冷阴影，增强"落在物体上"的立体感
        var base = Path()
        base.move(to: CGPoint(x: x0, y: baseY + 1))
        base.addLine(to: CGPoint(x: x1, y: baseY + 1))
        ctx.stroke(base, with: .color(Color(red: 0.55, green: 0.68, blue: 0.82).opacity(0.35)),
                   lineWidth: 1.4)
    }

    /// 盘内底部薄雪：高度 0→max 堆积再回落融化，周期循环（较弱，避免盖住读数）
    private func drawSnowCap(_ ctx: inout GraphicsContext, center: CGPoint, radius r: CGFloat, t: Double) {
        let cycle = 26.0
        let ph = (t / cycle).truncatingRemainder(dividingBy: 1.0)
        let maxH = r * 0.18
        let h: CGFloat
        if ph < 0.58 { h = CGFloat(ph / 0.58) * maxH }
        else { h = CGFloat(max(0, 1.0 - (ph - 0.58) / 0.42)) * maxH }
        guard h > 0.6 else { return }

        let dy = r - h
        let half = sqrt(max(0, r * r - dy * dy))
        guard half > 1 else { return }
        let a = atan2(dy, half)

        var p = Path()
        p.move(to: CGPoint(x: center.x - half, y: center.y + dy))
        p.addLine(to: CGPoint(x: center.x + half, y: center.y + dy))
        let N = 28
        for i in 0...N {
            let phi = a + (Double.pi - 2 * a) * Double(i) / Double(N)
            p.addLine(to: CGPoint(x: center.x + r * CGFloat(cos(phi)),
                                  y: center.y + r * CGFloat(sin(phi))))
        }
        p.closeSubpath()
        ctx.fill(p, with: .color(Color.white.opacity(0.55)))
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
