//
//  SeasonEffectView.swift
//  GPSTracker — v2.18.0 四季场景特效
//
//  冬·落雪：雪花飘落 + 雪沿表盘装饰框/开窗的完整轮廓精细覆盖（贴框法线外扩、只堆朝上边、
//           侧边薄底边无、细碎起伏），随后缓慢融化循环；盘内底部保留少量薄雪。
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

    /// 【v2.18.26 B】把网页 particle 字段显式映射为季节特效（petal/sun/leaf/snow/rain）。
    /// 网页 SEASON_SKINS 用这些名字，以前 App 不解析只能靠关键词猜，现在精确命中。
    static func from(particle: String) -> SeasonEffect? {
        let p = particle.lowercased()
        if p.contains("snow") { return .snow }
        if p.contains("petal") || p.contains("blossom") || p.contains("flower") || p.contains("花") { return .blossom }
        if p.contains("leaf") || p.contains("autumn") || p.contains("枫") { return .leaf }
        if p.contains("rain") { return .rain }
        if p.contains("sun") { return .blossom }  // 夏日阳光粒子用飞花近似
        return nil
    }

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
    /// 【v2.18.26 D】粒子数量覆盖（0=各场景默认）
    var particleCount: Int = 0
    /// 【v2.18.26 D】粒子速度倍率（0=默认1.0）
    var particleSpeed: Double = 0
    /// 【v2.18.26 A】车速强度 0...1，高速时粒子飘落加快（低速不干扰）
    var speedIntensity: Double = 0

    /// 数量：皮肤覆盖优先，否则默认；再乘全局特效档位倍率（内置与导入皮肤统一受控），
    /// 最后叠加车速联动（最多 +40%）
    private func resolvedCount(_ base: Int) -> Int {
        let c = particleCount > 0 ? particleCount : base
        let scaled = max(4, Int(Double(c) * AppSettings.effectParticleScale))
        let boost = speedIntensity > 0 ? 1.0 + speedIntensity * 0.4 : 1.0
        return max(4, Int(Double(scaled) * boost))
    }
    /// 速度倍率：皮肤覆盖优先，否则 1.0；再叠加车速联动（最多 +35%）
    private var resolvedSpeed: Double {
        let base = particleSpeed > 0 ? particleSpeed : 1.0
        return base * (speedIntensity > 0 ? 1.0 + speedIntensity * 0.35 : 1.0)
    }

    var body: some View {
        Group {
            switch kind {
            case .snow:
                SnowScene(left: leftCenter, right: rightCenter, r: radius,
                          frameSide: frameSide, windowRect: windowRect,
                          count: resolvedCount(54), speedScale: resolvedSpeed)
            case .rain:
                RainScene(left: leftCenter, right: rightCenter, r: radius,
                          count: resolvedCount(58), speedScale: resolvedSpeed)
            case .leaf:
                FallingScene(left: leftCenter, right: rightCenter, r: radius,
                             style: .leaf, count: resolvedCount(24), speedScale: resolvedSpeed)
            case .blossom:
                FallingScene(left: leftCenter, right: rightCenter, r: radius,
                             style: .blossom, count: resolvedCount(24), speedScale: resolvedSpeed)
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
    /// 【v2.18.26】粒子数量 / 速度倍率（由 SeasonEffectView 参数化 + 车速联动解析后传入）
    var count: Int = 54
    var speedScale: Double = 1.0

    /// 确定性伪随机：同一粒子索引位置恒定，避免车速联动导致 body 重算时粒子乱跳。
    private static func rnd(_ seed: Double) -> Double {
        let x = sin(seed * 12.9898 + 78.233) * 43758.5453
        return x - x.rounded(.down)
    }
    private var flakes: [(x: Double, y: Double, r: Double, speed: Double, sway: Double, swaySpeed: Double)] {
        (0..<count).map { i in
            let k = Double(i) + 1
            return (x: Self.rnd(k * 1.7), y: Self.rnd(k * 2.3 + 5),
                    r: 1.0 + Self.rnd(k * 3.1) * 1.6,
                    speed: (0.10 + Self.rnd(k * 4.7) * 0.20) * speedScale,
                    sway: Self.rnd(k * 5.9) * 6.28,
                    swaySpeed: 0.6 + Self.rnd(k * 6.6) * 0.8)
        }
    }
    /// 雪檐毛边用的固定随机种子（每个边框一条，避免每帧抖动）
    private let seed: Double = Double.random(in: 0...100)

    var body: some View {
        GeometryReader { _ in
            TimelineView(.animation(minimumInterval: AppSettings.effectFrameInterval, paused: false)) { timeline in
                Canvas { ctx, size in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    // 飘雪（落到盘顶弧附近时淡出，视觉上"并入雪堆"，对齐桌面落雪）
                    for f in flakes {
                        let fall = (f.y + t * f.speed).truncatingRemainder(dividingBy: 1.0)
                        let x = CGFloat(f.x) * size.width + CGFloat(sin(t * f.swaySpeed + f.sway) * 14)
                        let y = CGFloat(fall) * (size.height + 20) - 10
                        var landed = false
                        if r > 6 {
                            for c in [left, right] {
                                let dx = x - c.x
                                if abs(dx) < r * 0.95 {
                                    let arcTop = c.y - sqrt(max(0, r * r - dx * dx))
                                    if y >= arcTop - 2 && y <= arcTop + r * 0.20 {
                                        landed = true
                                        break
                                    }
                                }
                            }
                        }
                        if !landed {
                            let d = CGFloat(f.r) * 2
                            ctx.fill(Path(ellipseIn: CGRect(x: x - d / 2, y: y - d / 2, width: d, height: d)),
                                     with: .color(Color.white.opacity(0.72)))
                        }
                    }

                    // 【v2.18.8】按用户反馈取消沿边框积雪：去掉装饰框雪檐 + 开窗雪檐，
                    // 那圈白边视觉上像"多了个边框"。仅保留飘雪 + 盘内底部薄雪。
                    // 如需恢复，取消下面两段的注释即可（函数定义均保留）。
                    /*
                    if frameSide > 6 {
                        let side = frameSide
                        let corner = side * 0.24
                        drawSnowFrame(&ctx, cx: left.x, cy: left.y, side: side, corner: corner,
                                      maxH: side * 0.075, t: t, seed: seed)
                        drawSnowFrame(&ctx, cx: right.x, cy: right.y, side: side, corner: corner,
                                      maxH: side * 0.075, t: t + 1.9, seed: seed + 7)
                    }
                    if let win = windowRect, win.width > 20 {
                        drawSnowWindow(&ctx, rect: win, maxH: min(win.width * 0.022, 6),
                                       t: t + 4.3, seed: seed + 13)
                    }
                    */

                    // 【v2.18.9】桌面雪式堆积：雪落在表盘上半圆弧，不增加白框、不碰读数
                    if r > 6 {
                        drawSnowOnArc(&ctx, center: left, radius: r, t: t, seed: seed)
                        drawSnowOnArc(&ctx, center: right, radius: r, t: t + 3.7, seed: seed + 7)
                    }
                }
            }
        }
    }

    /// 【v2.18.7】雪沿边框轮廓精细覆盖。
    /// 旧做法只画"中间厚两端薄"的钟形雪堆（随意堆积感）；新版把边框轮廓当作一条闭合路径，
    /// 沿整条轮廓均匀铺一层薄雪，厚度只做细碎起伏不再有钟形包络，积雪按周期整体增厚→融化。
    /// 雪层严格贴在轮廓外侧，法线方向外扩，做到"顺着边框精细覆盖"。

    /// 积雪生长系数：0→1 增厚、随后融化回 0，周期 26s。
    private func snowGrow(_ t: Double) -> CGFloat {
        let cycle = 26.0
        let ph = (t / cycle).truncatingRemainder(dividingBy: 1.0)
        let g: Double
        if ph < 0.62 { g = ph / 0.62 }
        else { g = max(0, 1.0 - (ph - 0.62) / 0.38) }
        return CGFloat(g)
    }

    /// 表盘装饰框：圆角矩形轮廓（与 DialDecorFrame 的 cornerRatio=0.24 一致）。
    private func drawSnowFrame(_ ctx: inout GraphicsContext, cx: CGFloat, cy: CGFloat,
                               side: CGFloat, corner: CGFloat, maxH: CGFloat,
                               t: Double, seed: Double) {
        let h = snowGrow(t) * maxH
        guard h > 0.5 else { return }
        let half = side / 2
        let rect = CGRect(x: cx - half, y: cy - half, width: side, height: side)
        coverRoundedRect(&ctx, rect: rect, radius: corner, h: h, seed: seed)
    }

    /// 开窗轮廓：椭圆/圆走椭圆路径，其余（圆角方/矩形/胶囊）走圆角矩形路径。
    /// 这里用包围矩形近似，视觉上雪贴合开窗边缘即可（精确异形窗由 fitDisc 家族返回 nil 不积雪）。
    private func drawSnowWindow(_ ctx: inout GraphicsContext, rect: CGRect,
                                maxH: CGFloat, t: Double, seed: Double) {
        let h = snowGrow(t) * maxH
        guard h > 0.5 else { return }
        let aspect = rect.width / max(1, rect.height)
        if aspect > 0.82 && aspect < 1.22 {
            coverEllipse(&ctx, rect: rect, h: h, seed: seed)
        } else {
            coverRoundedRect(&ctx, rect: rect, radius: min(rect.width, rect.height) * 0.12,
                             h: h, seed: seed)
        }
    }

    /// 圆角矩形轮廓铺雪：沿四条直边 + 四段圆角弧采样，法线朝外，厚度细碎起伏。
    private func coverRoundedRect(_ ctx: inout GraphicsContext, rect: CGRect,
                                  radius: CGFloat, h: CGFloat, seed: Double) {
        let cr = min(radius, rect.width / 2, rect.height / 2)
        let N = 120
        var inner: [CGPoint] = []   // 轮廓线（贴框）
        var outer: [CGPoint] = []   // 雪层外缘
        inner.reserveCapacity(N)
        outer.reserveCapacity(N)

        // 圆角矩形周长参数化：4 直边 + 4 段 90° 圆弧
        let w = rect.width, ht = rect.height
        let straightH = w - 2 * cr
        let straightV = ht - 2 * cr
        let arc = CGFloat.pi / 2 * cr
        let perim = 2 * (straightH + straightV) + 4 * arc

        // 沿周长取点：每段用独立小函数算 (点, 外法线)，避免超长嵌套表达式拖垮类型检查
        let seg = roundedRectSegments(rect: rect, cr: cr, straightH: straightH,
                                      straightV: straightV, arc: arc, perim: perim, count: N)
        for i in 0..<N {
            let pt = seg[i]
            let px = pt.x, py = pt.y, nx = pt.nx, ny = pt.ny
            inner.append(CGPoint(x: px, y: py))
            let fi = CGFloat(i)
            let sd = CGFloat(seed)
            let a1 = sin(fi * 0.29 + sd)
            let a2 = sin(fi * 0.67 - sd * 0.7)
            let wob: CGFloat = 1.0 + 0.18 * a1 + 0.11 * a2
            // 真雪堆积在朝上的边（ny=-1 最厚）、侧边薄、底边几乎无（ny=1）
            let fbase: CGFloat = max(0, (1 - ny) / 2)
            let facing: CGFloat = pow(fbase, CGFloat(1.4))
            let th: CGFloat = max(0, h * wob * facing)
            outer.append(CGPoint(x: px + nx * th, y: py + ny * th))
        }
        fillSnowRing(&ctx, inner: inner, outer: outer, seed: seed)
    }

    /// 圆角矩形轮廓分段采样：返回每段的 (x, y, 外法线 nx, ny)。
    private func roundedRectSegments(rect: CGRect, cr: CGFloat,
                                     straightH: CGFloat, straightV: CGFloat,
                                     arc: CGFloat, perim: CGFloat,
                                     count: Int) -> [(x: CGFloat, y: CGFloat, nx: CGFloat, ny: CGFloat)] {
        var out: [(x: CGFloat, y: CGFloat, nx: CGFloat, ny: CGFloat)] = []
        out.reserveCapacity(count)
        let step = perim / CGFloat(count)
        for i in 0..<count {
            var d = step * CGFloat(i)
            var x: CGFloat = 0, y: CGFloat = 0, nx: CGFloat = 0, ny: CGFloat = 0
            if d <= straightH {
                x = rect.minX + cr + d; y = rect.minY; nx = 0; ny = -1
            } else {
                d -= straightH
                if d <= arc {
                    let a = -CGFloat.pi / 2 + d / cr
                    let cx = rect.maxX - cr, cy = rect.minY + cr
                    x = cx + cr * cos(a); y = cy + cr * sin(a); nx = cos(a); ny = sin(a)
                } else {
                    d -= arc
                    if d <= straightV {
                        x = rect.maxX; y = rect.minY + cr + d; nx = 1; ny = 0
                    } else {
                        d -= straightV
                        if d <= arc {
                            let a = d / cr
                            let cx = rect.maxX - cr, cy = rect.maxY - cr
                            x = cx + cr * cos(a); y = cy + cr * sin(a); nx = cos(a); ny = sin(a)
                        } else {
                            d -= arc
                            if d <= straightH {
                                x = rect.maxX - cr - d; y = rect.maxY; nx = 0; ny = 1
                            } else {
                                d -= straightH
                                if d <= arc {
                                    let a = CGFloat.pi / 2 + d / cr
                                    let cx = rect.minX + cr, cy = rect.maxY - cr
                                    x = cx + cr * cos(a); y = cy + cr * sin(a); nx = cos(a); ny = sin(a)
                                } else {
                                    d -= arc
                                    if d <= straightV {
                                        x = rect.minX; y = rect.maxY - cr - d; nx = -1; ny = 0
                                    } else {
                                        d -= straightV
                                        let a = CGFloat.pi + d / cr
                                        let cx = rect.minX + cr, cy = rect.minY + cr
                                        x = cx + cr * cos(a); y = cy + cr * sin(a); nx = cos(a); ny = sin(a)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            out.append((x: x, y: y, nx: nx, ny: ny))
        }
        return out
    }

    /// 椭圆轮廓铺雪。
    private func coverEllipse(_ ctx: inout GraphicsContext, rect: CGRect,
                              h: CGFloat, seed: Double) {
        let N = 120
        let cx = rect.midX, cy = rect.midY
        let a = rect.width / 2, b = rect.height / 2
        var inner: [CGPoint] = []; var outer: [CGPoint] = []
        inner.reserveCapacity(N); outer.reserveCapacity(N)
        for i in 0..<N {
            let ang = 2 * CGFloat.pi * CGFloat(i) / CGFloat(N)
            let px = cx + a * cos(ang), py = cy + b * sin(ang)
            // 椭圆外法线 ∝ (cos/a, sin/b)
            var nx = cos(ang) / a, ny = sin(ang) / b
            let nl = hypot(nx, ny); nx /= nl; ny /= nl
            inner.append(CGPoint(x: px, y: py))
            let fi = CGFloat(i)
            let sd = CGFloat(seed)
            let a1 = sin(fi * 0.31 + sd)
            let a2 = sin(fi * 0.73 - sd * 0.7)
            let wob: CGFloat = 1.0 + 0.16 * a1 + 0.10 * a2
            let fbase: CGFloat = max(0, (1 - ny) / 2)
            let facing: CGFloat = pow(fbase, CGFloat(1.4))
            let th: CGFloat = max(0, h * wob * facing)
            outer.append(CGPoint(x: px + nx * th, y: py + ny * th))
        }
        fillSnowRing(&ctx, inner: inner, outer: outer, seed: seed)
    }

    /// 把内/外两条轮廓闭合成雪带填充，并加外缘高光 + 内缘冷阴影。
    private func fillSnowRing(_ ctx: inout GraphicsContext,
                              inner: [CGPoint], outer: [CGPoint], seed: Double) {
        guard inner.count > 2 else { return }
        var p = Path()
        p.move(to: outer[0])
        for pt in outer.dropFirst() { p.addLine(to: pt) }
        p.closeSubpath()
        p.move(to: inner[0])
        for pt in inner.dropFirst() { p.addLine(to: pt) }
        p.closeSubpath()
        // even-odd：外轮廓减内轮廓 = 一圈雪带
        ctx.fill(p, with: .color(Color.white.opacity(0.90)), style: .init(eoFill: true))

        var hi = Path()
        hi.move(to: outer[0])
        for pt in outer.dropFirst() { hi.addLine(to: pt) }
        hi.closeSubpath()
        ctx.stroke(hi, with: .color(Color.white.opacity(0.96)),
                   style: StrokeStyle(lineWidth: 0.9, lineCap: .round, lineJoin: .round))
    }

    /// 【v2.18.9】桌面雪式堆积：雪沿表盘上半圆弧堆积，沿半径方向往盘内生长。
    /// 只落在朝上的弧段（顶部中间厚、两端渐薄收口），不形成完整白圈、不碰侧边与底边；
    /// 雪花落到弧附近即淡出并入雪堆，停落后随时间缓慢融化，周期循环。
    private func drawSnowOnArc(_ ctx: inout GraphicsContext, center: CGPoint,
                               radius r: CGFloat, t: Double, seed: Double) {
        let cycle = 26.0
        let ph = (t / cycle).truncatingRemainder(dividingBy: 1.0)
        let grow: Double
        if ph < 0.60 { grow = ph / 0.60 }
        else { grow = max(0, 1.0 - (ph - 0.60) / 0.40) }
        let hMax = r * 0.17
        let h = CGFloat(grow) * hMax
        guard h > 0.6 else { return }

        // 上半圆弧：极角从 18° 到 162°（90° 为正上），只覆盖朝上的弧段
        let a0 = 18.0 * Double.pi / 180
        let a1 = 162.0 * Double.pi / 180
        let N = 52
        let sd = CGFloat(seed)

        var inner: [CGPoint] = []   // 雪堆内缘（半径 r-h，往盘内）
        var outer: [CGPoint] = []   // 雪堆外缘（盘沿 r）
        inner.reserveCapacity(N + 1)
        outer.reserveCapacity(N + 1)
        for i in 0...N {
            let u = CGFloat(i) / CGFloat(N)
            let ang = CGFloat(a0 + (a1 - a0) * Double(i) / Double(N))
            // 钟形包络：弧顶最厚、两端收口到 0
            let env = sin(CGFloat.pi * u)
            // 细碎起伏（seed 固定 → 每帧形状稳定，只随 h 增高）
            let w1 = sin(u * CGFloat(19) + sd)
            let w2 = sin(u * CGFloat(37) - sd * CGFloat(0.7))
            let wob: CGFloat = CGFloat(1.0) + CGFloat(0.14) * w1 + CGFloat(0.08) * w2
            let thick = max(CGFloat(0), h * env * wob)

            let co = cos(ang)
            let si = sin(ang)
            outer.append(CGPoint(x: center.x + r * co, y: center.y - r * si))
            inner.append(CGPoint(x: center.x + (r - thick) * co,
                                 y: center.y - (r - thick) * si))
        }

        // 填充雪带：外缘正序 + 内缘逆序闭合
        var p = Path()
        p.move(to: outer[0])
        for pt in outer.dropFirst() { p.addLine(to: pt) }
        for pt in inner.reversed() { p.addLine(to: pt) }
        p.closeSubpath()
        ctx.fill(p, with: .color(Color.white.opacity(0.90)))

        // 内缘高光：沿雪脊描一条更亮的细线
        var hi = Path()
        for (i, pt) in inner.enumerated() {
            if i == 0 { hi.move(to: pt) } else { hi.addLine(to: pt) }
        }
        ctx.stroke(hi, with: .color(Color.white.opacity(0.98)),
                   style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
    }
}

// MARK: - 夏·落雨（雨丝 + 顺表盘滑落的水珠水痕）

private struct RainScene: View {
    let left: CGPoint
    let right: CGPoint
    let r: CGFloat
    /// 【v2.18.26】粒子数量 / 速度倍率（参数化 + 车速联动）
    var count: Int = 58
    var speedScale: Double = 1.0

    private static func rnd(_ seed: Double) -> Double {
        let x = sin(seed * 12.9898 + 78.233) * 43758.5453
        return x - x.rounded(.down)
    }
    private var drops: [(x: Double, y: Double, len: Double, speed: Double, alpha: Double)] {
        (0..<count).map { i in
            let k = Double(i) + 1
            return (x: Self.rnd(k * 1.7), y: Self.rnd(k * 2.3 + 5),
                    len: 10 + Self.rnd(k * 3.1) * 14,
                    speed: (0.65 + Self.rnd(k * 4.7) * 0.60) * speedScale,
                    alpha: 0.10 + Self.rnd(k * 5.9) * 0.18)
        }
    }
    private let beads = (0..<12).map { i in
        (start: i % 2 == 0 ? -72.0 : -108.0,        // 起始极角：盘顶偏右 / 偏左
         end:   i % 2 == 0 ? 112.0 : 68.0,           // 结束极角：滑到盘底
         speed: Double.random(in: 0.9...1.8),
         phase: Double.random(in: 0...1))
    }

    var body: some View {
        GeometryReader { _ in
            TimelineView(.animation(minimumInterval: AppSettings.effectFrameInterval, paused: false)) { timeline in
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
    /// 【v2.18.26】粒子数量 / 速度倍率（参数化 + 车速联动）
    var count: Int = 24
    var speedScale: Double = 1.0

    private static func rnd(_ seed: Double) -> Double {
        let x = sin(seed * 12.9898 + 78.233) * 43758.5453
        return x - x.rounded(.down)
    }
    private var items: [(x: Double, y: Double, size: Double, speed: Double, sway: Double, spin: Double, warm: Double, phase: Double)] {
        (0..<count).map { i in
            let k = Double(i) + 1
            return (x: Self.rnd(k * 1.7), y: Self.rnd(k * 2.3 + 5),
                    size: 9 + Self.rnd(k * 3.1) * 6,
                    speed: (0.06 + Self.rnd(k * 4.7) * 0.10) * speedScale,
                    sway: Self.rnd(k * 5.9) * 6.28,
                    spin: 0.5 + Self.rnd(k * 6.6) * 1.1,
                    warm: Self.rnd(k * 7.3), phase: Double(i) * 0.37)
        }
    }

    var body: some View {
        GeometryReader { _ in
            TimelineView(.animation(minimumInterval: AppSettings.effectFrameInterval, paused: false)) { timeline in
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
