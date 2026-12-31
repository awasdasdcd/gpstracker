import SwiftUI

/// 【v2.9.0】数据驱动通用装饰层。
/// 从换肤台 `MASK_SKINS[].motion` / `PRESETS.motion` 读取标识（`currentSkinMotion`），
/// 按标识分发到对应装饰，新增皮肤只要在 SkinLibrary 里带一个已知 motion 即可自动出效果，
/// 无需为每套皮肤写死一个新 View —— 这就是"热换肤"的原生实现基础。
///
/// 复刻自换肤台画布 852×393 的 drawXxxDecor()：
///   - "yanyu" 江南烟雨：远山/雾/春燕/斜雨丝(下落)/白墙黛瓦/红灯笼/石拱桥/乌篷船油纸伞/竖排诗
///   - "white" 白地青花：淡蓝顶晕/水波纹/左右莲花/竖排诗
///
/// 全部用 Canvas/SwiftUI 绘制，无图片依赖；TimelineView 驱动雨丝/雾/水波持续动效；
/// allowsHitTesting(false) 不挡地图与双盘交互。
struct SkinDecorLayer: View {
    var motion: String
    var size: CGSize
    /// 动效档位（跟随"掌机角色·金币"选项，0=禁用动效 1=静态 2=动态）
    var animated: Bool = true

    private var w: CGFloat { size.width }
    private var h: CGFloat { size.height }

    var body: some View {
        Group {
            switch motion {
            case "yanyu":  yanyuBody
            case "white":  whiteBody
            default:       EmptyView()
            }
        }
        .frame(width: w, height: h)
        .allowsHitTesting(false)
    }

    // MARK: - 是否为此层支持的 motion
    static func supports(_ motion: String) -> Bool {
        motion == "yanyu" || motion == "white"
    }

    // MARK: ===== 江南烟雨 =====
    private var yanyuBody: some View {
        TimelineView(.animation(minimumInterval: AppSettings.effectFrameInterval)) { timeline in
            let t = animated ? timeline.date.timeIntervalSinceReferenceDate : 0
            Canvas { ctx, s in
                let K = fit(s)
                // 1) 三层远山水波（静态）
                drawYanyuHills(ctx, s, K)
                // 2) 雾气（左右缓慢飘移）
                drawYanyuFog(ctx, s, K, t)
                // 3) 春燕（静态，剪刀尾）
                drawYanyuSwallows(ctx, s, K)
                // 4) 斜雨丝（循环下落）
                drawYanyuRain(ctx, s, K, t)
                // 5) 白墙黛瓦民居 + 红灯笼 + 垂柳
                drawYanyuHouses(ctx, s, K)
                // 6) 石拱桥 + 乌篷船 + 油纸伞
                drawYanyuBridgeBoat(ctx, s, K)
            }
            // 7) 两侧竖排诗（SwiftUI 文字，依据画布缩放）
            poemView(chars: "春水碧于天画船听雨眠", seal: "烟", side: .left, K: fit(size))
            poemView(chars: "随风潜入夜润物细无声", seal: "雨", side: .right, K: fit(size))
        }
    }

    private func drawYanyuHills(_ ctx: GraphicsContext, _ s: CGSize, _ K: CGFloat) {
        let layers: [(String, Double)] = [
            ("M0 274 C60 252 110 264 170 240 C230 216 280 252 340 234 C400 216 450 250 510 232 C570 214 620 250 680 228 C740 206 790 244 852 222 L852 393 L0 393 Z", 0.42),
            ("M0 306 C70 284 130 302 200 276 C270 250 320 292 390 272 C460 252 520 294 590 270 C660 246 720 290 790 268 L852 260 L852 393 L0 393 Z", 0.55),
            ("M0 342 C80 322 150 340 230 316 C310 292 370 334 450 316 C530 298 600 336 680 314 C760 292 810 326 852 310 L852 393 L0 393 Z", 0.95)
        ]
        let cols = ["#3a5250", "#2c4240", "#162626"]
        for (i, item) in layers.enumerated() {
            var p = Path()
            p.addPath(svgPath(item.0, K))
            ctx.fill(p, with: .color(C(cols[i]).opacity(item.1)))
        }
    }

    private func drawYanyuFog(_ ctx: GraphicsContext, _ s: CGSize, _ K: CGFloat, _ t: Double) {
        let fogs: [(CGFloat, CGFloat, CGFloat, CGFloat, Double, Double, Double)] = [
            (150, 280, 120, 13, 0.14, 70, 0),
            (700, 272, 130, 14, 0.12, 78, .pi)
        ]
        for f in fogs {
            let dx = CGFloat(sin(t * 2 * .pi / f.5 + f.6)) * 26 * K
            let cx = f.0 * K + dx, cy = f.1 * K
            ctx.fill(Path(ellipseIn: CGRect(x: cx - f.2 * K, y: cy - f.3 * K,
                                             width: f.2 * K * 2, height: f.3 * K * 2)),
                     with: .color(C("#dce8e4").opacity(f.4)))
            ctx.fill(Path(ellipseIn: CGRect(x: cx + 46 * K - f.2 * K * 0.58,
                                             y: cy - 6 * K - f.3 * K * 0.72,
                                             width: f.2 * K * 1.16, height: f.3 * K * 1.44)),
                     with: .color(C("#eef5f2").opacity(f.4)))
        }
    }

    private func drawYanyuSwallows(_ ctx: GraphicsContext, _ s: CGSize, _ K: CGFloat) {
        let birds: [(CGFloat, CGFloat, CGFloat, Double)] = [
            (56, 66, 1, 0.85), (82, 56, 0.78, 0.7),
            (770, 60, 0.9, 0.8), (796, 72, 0.7, 0.65)
        ]
        for b in birds {
            let x = b.0 * K, y = b.1 * K, sc = b.2 * K
            var path = Path()
            path.move(to: CGPoint(x: x, y: y + 1 * sc))
            path.addCurve(to: CGPoint(x: x + 8 * sc, y: y + 1 * sc),
                          control1: CGPoint(x: x + 4 * sc, y: y - 4 * sc),
                          control2: CGPoint(x: x + 8 * sc, y: y - 4 * sc))
            path.addCurve(to: CGPoint(x: x + 16 * sc, y: y + 1 * sc),
                          control1: CGPoint(x: x + 12 * sc, y: y - 4 * sc),
                          control2: CGPoint(x: x + 16 * sc, y: y - 4 * sc))
            ctx.stroke(path, with: .color(C("#2c4240").opacity(b.3)), lineWidth: max(0.6, 1.5 * sc))
            var tail = Path()
            tail.move(to: CGPoint(x: x + 8 * sc, y: y + 1 * sc))
            tail.addLine(to: CGPoint(x: x + 5.5 * sc, y: y + 5 * sc))
            tail.move(to: CGPoint(x: x + 8 * sc, y: y + 1 * sc))
            tail.addLine(to: CGPoint(x: x + 10.5 * sc, y: y + 5 * sc))
            ctx.stroke(tail, with: .color(C("#2c4240").opacity(b.3)), lineWidth: max(0.5, 1.2 * sc))
        }
    }

    private func drawYanyuRain(_ ctx: GraphicsContext, _ s: CGSize, _ K: CGFloat, _ t: Double) {
        let H = 393.0 * K
        for i in 0..<38 {
            let x = CGFloat((Double(i) * 67.3).truncatingRemainder(dividingBy: 852)) * K
            let len = CGFloat(6 + Double(i % 4) * 2.2) * K
            let dur = 1.1 + Double(i % 5) * 0.28
            let begin = Double(i) * 0.37
            let travel = CGFloat(((t + begin) / dur).truncatingRemainder(dividingBy: 1)) * (H + 40 * K)
            let y = travel - 40 * K
            var p = Path()
            p.move(to: CGPoint(x: x, y: y))
            p.addLine(to: CGPoint(x: x - 2.4 * K, y: y + len))
            ctx.stroke(p, with: .color(C("#cfe0dc").opacity(0.28 + Double(i % 3) * 0.08)),
                       lineWidth: max(0.5, 0.8 * K))
        }
    }

    private func drawYanyuHouses(_ ctx: GraphicsContext, _ s: CGSize, _ K: CGFloat) {
        house(ctx, x: 4 * K, y: 300 * K, ww: 64 * K, hh: 54 * K, K: K)
        house(ctx, x: 70 * K, y: 312 * K, ww: 46 * K, hh: 44 * K, K: K)
        // 红灯笼
        let lx = 58 * K, ly = 331 * K
        var pole = Path()
        pole.move(to: CGPoint(x: lx, y: ly - 13 * K))
        pole.addLine(to: CGPoint(x: lx, y: ly - 7 * K))
        ctx.stroke(pole, with: .color(C("#3a2a22")), lineWidth: max(0.5, K))
        ctx.fill(Path(ellipseIn: CGRect(x: lx - 5.2 * K, y: ly - 6.2 * K,
                                         width: 10.4 * K, height: 12.4 * K)),
                 with: .color(C("#c0503a")))
        // 垂柳
        for i in 0..<4 {
            let x = (14 + CGFloat(i) * 9) * K
            var p = Path()
            p.move(to: CGPoint(x: x, y: 300 * K))
            p.addQuadCurve(to: CGPoint(x: x + 2 * K, y: 344 * K),
                           control: CGPoint(x: x - 4 * K, y: 322 * K))
            ctx.stroke(p, with: .color(C("#6fae9e").opacity(0.7)), lineWidth: max(0.5, 1.1 * K))
        }
    }

    private func house(_ ctx: GraphicsContext, x: CGFloat, y: CGFloat, ww: CGFloat, hh: CGFloat, K: CGFloat) {
        ctx.fill(Path(CGRect(x: x, y: y + hh * 0.42, width: ww, height: hh * 0.58)),
                 with: .color(C("#dfe6e2").opacity(0.88)))
        var roof = Path()
        roof.move(to: CGPoint(x: x - 4 * K, y: y + hh * 0.46))
        roof.addLine(to: CGPoint(x: x + ww * 0.5, y: y + hh * 0.12))
        roof.addLine(to: CGPoint(x: x + ww + 4 * K, y: y + hh * 0.46))
        roof.closeSubpath()
        ctx.fill(roof, with: .color(C("#162226")))
        var win = Path()
        win.move(to: CGPoint(x: x + ww * 0.18, y: y + hh * 0.42))
        win.addLine(to: CGPoint(x: x + ww * 0.18, y: y + hh * 0.24))
        win.addLine(to: CGPoint(x: x + ww * 0.30, y: y + hh * 0.24))
        win.addLine(to: CGPoint(x: x + ww * 0.30, y: y + hh * 0.16))
        win.addLine(to: CGPoint(x: x + ww * 0.42, y: y + hh * 0.16))
        win.addLine(to: CGPoint(x: x + ww * 0.42, y: y + hh * 0.24))
        win.addLine(to: CGPoint(x: x + ww * 0.50, y: y + hh * 0.24))
        win.addLine(to: CGPoint(x: x + ww * 0.50, y: y + hh * 0.42))
        win.closeSubpath()
        ctx.fill(win, with: .color(C("#1c2a2e").opacity(0.95)))
        ctx.fill(Path(CGRect(x: x + ww * 0.36, y: y + hh * 0.58,
                             width: ww * 0.16, height: hh * 0.18)),
                 with: .color(C("#24383c").opacity(0.8)))
    }

    private func drawYanyuBridgeBoat(_ ctx: GraphicsContext, _ s: CGSize, _ K: CGFloat) {
        // 石拱桥
        var bridge = Path()
        bridge.move(to: CGPoint(x: 688 * K, y: 348 * K))
        bridge.addQuadCurve(to: CGPoint(x: 762 * K, y: 348 * K),
                            control: CGPoint(x: 725 * K, y: 318 * K))
        bridge.addLine(to: CGPoint(x: 762 * K, y: 356 * K))
        bridge.addLine(to: CGPoint(x: 688 * K, y: 356 * K))
        bridge.closeSubpath()
        ctx.fill(bridge, with: .color(C("#33494a").opacity(0.92)))
        var arch = Path()
        arch.move(to: CGPoint(x: 706 * K, y: 356 * K))
        arch.addQuadCurve(to: CGPoint(x: 744 * K, y: 356 * K),
                          control: CGPoint(x: 725 * K, y: 338 * K))
        arch.closeSubpath()
        ctx.fill(arch, with: .color(C("#101c1f").opacity(0.95)))
        // 乌篷船
        var boat = Path()
        boat.move(to: CGPoint(x: 742 * K, y: 344 * K))
        boat.addQuadCurve(to: CGPoint(x: 832 * K, y: 344 * K),
                          control: CGPoint(x: 787 * K, y: 360 * K))
        boat.addQuadCurve(to: CGPoint(x: 742 * K, y: 344 * K),
                          control: CGPoint(x: 787 * K, y: 354 * K))
        ctx.fill(boat, with: .color(C("#0e181a")))
        var cover = Path()
        cover.move(to: CGPoint(x: 772 * K, y: 344 * K))
        cover.addQuadCurve(to: CGPoint(x: 802 * K, y: 344 * K),
                           control: CGPoint(x: 787 * K, y: 326 * K))
        cover.closeSubpath()
        ctx.fill(cover, with: .color(C("#162626")))
        // 油纸伞（红）
        var umbrella = Path()
        umbrella.move(to: CGPoint(x: 798 * K, y: 318 * K))
        umbrella.addQuadCurve(to: CGPoint(x: 826 * K, y: 318 * K),
                              control: CGPoint(x: 812 * K, y: 300 * K))
        umbrella.closeSubpath()
        ctx.fill(umbrella, with: .color(C("#c0503a")))
        var pole = Path()
        pole.move(to: CGPoint(x: 812 * K, y: 318 * K))
        pole.addLine(to: CGPoint(x: 812 * K, y: 344 * K))
        ctx.stroke(pole, with: .color(C("#3a2a22")), lineWidth: max(0.6, 1.2 * K))
    }

    // MARK: ===== 白地青花（浅色） =====
    private var whiteBody: some View {
        TimelineView(.animation(minimumInterval: AppSettings.effectFrameInterval)) { timeline in
            let t = animated ? timeline.date.timeIntervalSinceReferenceDate : 0
            Canvas { ctx, s in
                let K = fit(s)
                // 1) 顶部淡蓝晕
                ctx.fill(Path(ellipseIn: CGRect(x: -94 * K, y: -160 * K,
                                                 width: 1040 * K, height: 260 * K)),
                         with: .color(C("#bcd4ea").opacity(0.28)))
                // 2) 三道水波（轻微上下荡漾）
                wave(ctx, y: 330 * K + CGFloat(sin(t * 0.8)) * 1.5 * K,
                     color: C("#2f6fb8"), op: 0.6, lw: 1.4 * K, K: K)
                wave(ctx, y: 344 * K + CGFloat(sin(t * 0.8 + 0.7)) * 1.5 * K,
                     color: C("#5b93d0"), op: 0.5, lw: 1.1 * K, K: K)
                wave(ctx, y: 358 * K + CGFloat(sin(t * 0.8 + 1.4)) * 1.5 * K,
                     color: C("#2f6fb8"), op: 0.42, lw: 1.0 * K, K: K)
                // 3) 左右莲花
                lotus(ctx, cx: 44 * K, cy: 338 * K, s: 1.05 * K, flip: false, K: K)
                lotus(ctx, cx: 808 * K, cy: 338 * K, s: 1.05 * K, flip: true, K: K)
            }
            poemView(chars: "江碧鸟逾白山青花欲燃", seal: "青", side: .left, K: fit(size), light: true)
            poemView(chars: "野旷天低树江清月近人", seal: "花", side: .right, K: fit(size), light: true)
        }
    }

    private func wave(_ ctx: GraphicsContext, y: CGFloat, color: Color, op: Double, lw: CGFloat, K: CGFloat) {
        var p = Path()
        p.move(to: CGPoint(x: -10 * K, y: y))
        var x: CGFloat = -10 * K
        var up = true
        while x <= 862 * K {
            let nx = x + 42 * K
            p.addQuadCurve(to: CGPoint(x: nx, y: y),
                           control: CGPoint(x: x + 21 * K, y: y + (up ? -7 : 7) * K))
            up.toggle()
            x = nx
        }
        ctx.stroke(p, with: .color(color.opacity(op)), lineWidth: max(0.5, lw))
    }

    private func lotus(_ ctx: GraphicsContext, cx: CGFloat, cy: CGFloat, s: CGFloat, flip: Bool, K: CGFloat) {
        let dir: CGFloat = flip ? -1 : 1
        // 荷叶梗
        var stem = Path()
        stem.move(to: CGPoint(x: cx - 46 * s * dir, y: cy + 18 * s))
        stem.addQuadCurve(to: CGPoint(x: cx + 4 * s * dir, y: cy + 6 * s),
                          control: CGPoint(x: cx - 20 * s * dir, y: cy - 6 * s))
        ctx.stroke(stem, with: .color(C("#5b93d0").opacity(0.9)), lineWidth: max(0.6, 1.3 * s))
        // 花瓣
        let petals: [(CGFloat, CGFloat, String)] = [
            (0.0, 1.0, "#2f6fb8"), (-0.32, 0.8, "#5b93d0"), (0.32, 0.8, "#5b93d0")
        ]
        for (dx, sc, col) in petals {
            let px = cx + dx * 28 * s * dir
            var petal = Path()
            petal.move(to: CGPoint(x: px, y: cy - 14 * s * sc))
            petal.addQuadCurve(to: CGPoint(x: px, y: cy + 6 * s),
                               control: CGPoint(x: px + 7 * s * dir, y: cy - 4 * s))
            petal.addQuadCurve(to: CGPoint(x: px, y: cy - 14 * s * sc),
                               control: CGPoint(x: px - 7 * s * dir, y: cy - 4 * s))
            ctx.fill(petal, with: .color(C(col)))
        }
        ctx.fill(Path(ellipseIn: CGRect(x: cx - 2.2 * s, y: cy, width: 4.4 * s, height: 4.4 * s)),
                 with: .color(C("#c9a86a")))
    }

    // MARK: - 竖排诗
    private enum PoemSide { case left, right }
    private func poemView(chars: String, seal: String, side: PoemSide, K: CGFloat, light: Bool = false) -> some View {
        let fontSize = max(9, 13.5 * K)
        let lineGap = fontSize * 1.22
        let cx: CGFloat = (side == .left ? 24 : 828) * K
        let y0: CGFloat = 98 * K
        let textColor = light ? C("#123a66") : C("#e4efeb")
        let strokeColor = light ? C("#f4f9fd") : C("#0a1618")
        return VStack(spacing: 0) {
            ForEach(Array(chars.enumerated()), id: \.offset) { _, ch in
                Text(String(ch))
                    .font(.system(size: fontSize, weight: .semibold))
                    .foregroundColor(textColor)
                    .shadow(color: strokeColor, radius: 1.2)
                    .frame(height: lineGap)
            }
            // 朱砂印章
            Text(seal)
                .font(.system(size: max(7, 9.5 * K), weight: .bold))
                .foregroundColor(C("#f6e6d8"))
                .frame(width: 13 * K, height: 13 * K)
                .background(C("#b23a2e"))
                .overlay(RoundedRectangle(cornerRadius: 2 * K)
                    .stroke(C("#e8c874"), lineWidth: max(0.4, 0.7 * K)))
                .clipShape(RoundedRectangle(cornerRadius: 2 * K))
                .padding(.top, 7 * K)
        }
        .position(x: cx, y: y0 + lineGap * CGFloat(chars.count) / 2)
    }

    // MARK: - 工具
    /// 画布 852×393 到实际尺寸的等比缩放（取最小值，保持元素不变形）
    private func fit(_ s: CGSize) -> CGFloat { min(s.width / 852, s.height / 393) }

    /// 解析网页 path d（只含 M/L/C/Q/Z 与数字，足够覆盖装饰路径）
    private func svgPath(_ d: String, _ K: CGFloat) -> Path {
        var path = Path()
        let tokens = tokenize(d)
        var i = 0
        func num() -> CGFloat {
            if i < tokens.count, let v = Double(tokens[i]) { i += 1; return CGFloat(v) * K }
            return 0
        }
        var cur = CGPoint.zero
        while i < tokens.count {
            let op = tokens[i]; i += 1
            switch op {
            case "M":
                cur = CGPoint(x: num(), y: num()); path.move(to: cur)
            case "L":
                cur = CGPoint(x: num(), y: num()); path.addLine(to: cur)
            case "C":
                let c1 = CGPoint(x: num(), y: num()), c2 = CGPoint(x: num(), y: num())
                let to = CGPoint(x: num(), y: num())
                path.addCurve(to: to, control1: c1, control2: c2); cur = to
            case "Q":
                let c = CGPoint(x: num(), y: num()), to = CGPoint(x: num(), y: num())
                path.addQuadCurve(to: to, control: c); cur = to
            case "Z":
                path.closeSubpath()
            default:
                break
            }
        }
        return path
    }

    private func tokenize(_ d: String) -> [String] {
        var out: [String] = []
        var buf = ""
        for ch in d {
            if ch == "," || ch == " " {
                if !buf.isEmpty { out.append(buf); buf = "" }
            } else if "MLCQZmlcqz".contains(ch) {
                if !buf.isEmpty { out.append(buf); buf = "" }
                out.append(String(ch))
            } else {
                buf.append(ch)
            }
        }
        if !buf.isEmpty { out.append(buf) }
        return out
    }

    private func C(_ hex: String) -> Color { SafeColor.make(hex, fallback: .clear) }
}
