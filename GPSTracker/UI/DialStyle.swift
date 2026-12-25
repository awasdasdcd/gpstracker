import SwiftUI

/// 表盘**形态**（与皮肤配色正交）：同一套配色可以套在刻度盘 / 雷达 / 数字屏 / 环形灯上。
enum DialStyle: String, CaseIterable, Identifiable, Equatable {
    case classic   // 经典刻度盘
    case radar     // 雷达扫描
    case hud       // 数字 HUD + LED 条
    case ring      // 环形 LED
    case arc       // 弧带仪表
    case wave      // 环形声波
    case polar     // 极坐标点阵
    case seg       // 数码管（分段点亮）
    case dual      // 运动双弧（外弧进度 + 内弧指针尾迹）

    var id: String { rawValue }

    var name: String {
        switch self {
        case .classic: return "经典盘"
        case .radar:   return "雷达"
        case .hud:     return "数字屏"
        case .ring:    return "光环"
        case .arc:     return "弧带"
        case .wave:    return "声波"
        case .polar:   return "点阵"
        case .seg:     return "数码管"
        case .dual:    return "双弧"
        }
    }

    var icon: String {
        switch self {
        case .classic: return "speedometer"
        case .radar:   return "dot.radiowaves.left.and.right"
        case .hud:     return "rectangle.grid.1x2.fill"
        case .ring:    return "circle.dashed"
        case .arc:     return "circle.lefthalf.filled"
        case .wave:    return "waveform.path"
        case .polar:   return "circle.grid.3x3.fill"
        case .seg:     return "number"
        case .dual:    return "circle.circle"
        }
    }

    var desc: String {
        switch self {
        case .classic: return "原版刻度 + 指针"
        case .radar:   return "同心圆 + 扫描扇形"
        case .hud:     return "网格 + 分段灯带"
        case .ring:    return "环形灯珠随速度点亮"
        case .arc:     return "270° 弧带 + 弧头光点"
        case .wave:    return "环形声波随速度起伏"
        case .polar:   return "极坐标点阵扫描"
        case .seg:     return "分段数码管逐格点亮"
        case .dual:    return "双弧进度 + 内弧指针尾迹"
        }
    }
}

// MARK: - 雷达盘

struct RadarDial: View {

    var speed: Double
    var maxScale: Double
    var unit: String
    var roadName: String
    var size: CGFloat
    var palette: SkinPalette
    var skin: DialSkin

    private var r: CGFloat { size / 2 }
    private var fraction: Double { max(0, min(1, speed / max(1, maxScale))) }

    /// 【v2.16.5】要被扫描揭示的盘面图：当前皮肤的自定义图优先，其次皮肤自带纹理
    private var revealImage: UIImage? {
        DialFaceImage.image(for: .speed) ?? UIImage(named: skin.faceImage ?? "")
    }

    var body: some View {
        // 【v2.18.7】统一时钟：揭示蒙版 / 光带 / 前缘亮线三层共用同一帧算出的 scanAngle，
        // 彻底消除旧版 @State + withAnimation 在「mask 内渐变」与「形状 transform」之间插值不同步的问题。
        TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let scanAngle = (t.truncatingRemainder(dividingBy: 5.6) / 5.6) * 360
            ZStack {
                // 底层纯暗盘面（未扫区域保持暗，让揭示效果可见）
                DialBackdrop(size: size, palette: palette, face: skin.faceColor,
                             faceImage: nil, faceSlot: nil)

            // 同心距离环（4 圈，对齐网页 [24,46,68,90]）
            ForEach([0.26, 0.49, 0.72, 0.96], id: \.self) { f in
                Circle()
                    .stroke(palette.tick.opacity(f > 0.9 ? 0.18 : 0.12), lineWidth: 0.8)
                    .frame(width: size * 0.92 * f, height: size * 0.92 * f)
            }
            // 方位十字 + 斜十字（极淡）
            Group {
                Rectangle().fill(palette.tick.opacity(0.10)).frame(width: 0.7, height: size * 0.88)
                Rectangle().fill(palette.tick.opacity(0.10)).frame(width: size * 0.88, height: 0.7)
                Rectangle().fill(palette.tick.opacity(0.06)).frame(width: 0.6, height: size * 0.82).rotationEffect(.degrees(45))
                Rectangle().fill(palette.tick.opacity(0.06)).frame(width: 0.6, height: size * 0.82).rotationEffect(.degrees(-45))
            }

            // 【v2.16.5】扫描揭示自定义盘面图：190°锥形拖尾 + 18%余辉 + 同步青色光带 + 前缘亮线
            if let face = revealImage {
                RadarRevealFace(size: size * 0.92, image: face, angle: scanAngle, accent: palette.accent)
            }

            // 【v2.16.5】车速进度弧 + 端点锁定脉冲环（网页 drawRadarProgress）
            RadarProgressArc(size: size, fraction: fraction, palette: palette)

            // 中心暗净空：4 段径向暗衬，保证车速读数清晰（对齐网页 drawRadarNumberBack）
            Circle()
                .fill(RadialGradient(gradient: Gradient(stops: [
                    .init(color: Color.black.opacity(0.94), location: 0.0),
                    .init(color: Color.black.opacity(0.76), location: 0.52),
                    .init(color: Color.black.opacity(0.36), location: 0.80),
                    .init(color: Color.black.opacity(0.0), location: 1.0)
                ]), center: .center, startRadius: 0, endRadius: r * 0.56))
                .frame(width: size * 0.92, height: size * 0.92)
                .allowsHitTesting(false)

            // 中央读数
            VStack(spacing: r * 0.006) {
                Text(String(format: "%.0f", speed))
                    .font(.system(size: max(18, r * 0.48), weight: .bold))
                    .monospacedDigit()
                    .foregroundColor(palette.bigNum)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Text(unit)
                    .font(.system(size: max(7, r * 0.082), weight: .semibold))
                    .foregroundColor(palette.unit)
                Text(roadName.isEmpty ? "扫描中…" : roadName)
                    .font(.system(size: max(7, r * 0.076), weight: .medium))
                    .foregroundColor(roadName.isEmpty ? palette.unit.opacity(0.5) : palette.accent.opacity(0.9))
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .frame(maxWidth: r * 0.66)
                    .padding(.top, r * 0.010)
            }
            .offset(y: r * 0.02)

            // 盘心扫描轴（极淡）
            Circle().stroke(palette.accent.opacity(0.40), lineWidth: 1)
                .frame(width: r * 0.06, height: r * 0.06)
                Circle().fill(palette.accent.opacity(0.75))
                    .frame(width: r * 0.022, height: r * 0.022)
            }
            .frame(width: size, height: size)
        }
    }
}

/// 【v2.16.5】雷达揭示层（对齐网页 drawRadarWallpaper）：
/// 圆形盘面图 + 旋转锥形揭示蒙版（前缘最亮 → 拖尾保留 18% 余辉，形成“一点点扫出”）；
/// 叠加同步旋转的青色短锥光带 + 前缘亮线 + 端点，全部同相位。
private struct RadarRevealFace: View {
    var size: CGFloat
    var image: UIImage
    var angle: Double
    var accent: Color

    // 【v2.18.8】揭示扇形 / 光带 / 前缘亮线全部用同一套极坐标三角函数绘制，
    // 共用一个前缘角度 front=angle，从根上消除 AngularGradient 与 rotationEffect
    // 两套角度约定不一致导致的「指针落在揭示区后面」错位。
    private let trailDeg: CGFloat = 190   // 揭示拖尾 190°
    private let beamDeg: CGFloat = 100    // 光带拖尾 100°

    /// 统一极坐标：0°=正上方，顺时针为正。所有层共用此函数，保证严格锁相。
    /// 静态函数：避免 Canvas 逃逸闭包里捕获 self 的编译限制。
    private static func pt(_ center: CGPoint, _ radius: CGFloat, _ deg: CGFloat) -> CGPoint {
        let rad = deg * CGFloat.pi / 180
        return CGPoint(x: center.x + radius * sin(rad),
                       y: center.y - radius * cos(rad))
    }

    var body: some View {
        let front = CGFloat(angle)
        ZStack {
            // ① 盘面壁纸 + Canvas 扇形揭示蒙版（拖尾末端 0.18 余辉 → 前缘 1.0）
            Image(uiImage: image).resizable().scaledToFill()
                .frame(width: size, height: size)
                .clipShape(Circle())
                .mask(
                    Canvas { ctx, s in
                        let c = CGPoint(x: s.width / 2, y: s.height / 2)
                        let R = min(s.width, s.height) / 2
                        let N = 60
                        let seg = trailDeg / CGFloat(N)
                        for i in 0..<N {
                            let u = CGFloat(i) / CGFloat(N)
                            let a0 = front - trailDeg + seg * CGFloat(i)
                            let a1 = a0 + seg + 0.6
                            var p = Path()
                            p.move(to: c)
                            p.addLine(to: RadarRevealFace.pt(c, R, a0))
                            p.addLine(to: RadarRevealFace.pt(c, R, a1))
                            p.closeSubpath()
                            let alpha: CGFloat = 0.18 + 0.82 * u * u
                            ctx.fill(p, with: .color(Color.white.opacity(alpha)))
                        }
                    }
                    .frame(width: size, height: size)
                )

            // ② 光带 + ③ 前缘亮线：同一 Canvas、同一 front，严格同步
            Canvas { ctx, s in
                let c = CGPoint(x: s.width / 2, y: s.height / 2)
                let R = min(s.width, s.height) / 2
                // 青色光带（前缘最亮，向后渐隐）
                let N = 40
                let seg = beamDeg / CGFloat(N)
                for i in 0..<N {
                    let u = CGFloat(i) / CGFloat(N)
                    let a0 = front - beamDeg + seg * CGFloat(i)
                    let a1 = a0 + seg + 0.6
                    var p = Path()
                    p.move(to: c)
                    p.addLine(to: RadarRevealFace.pt(c, R, a0))
                    p.addLine(to: RadarRevealFace.pt(c, R, a1))
                    p.closeSubpath()
                    let alpha: CGFloat = 0.30 * u * u
                    ctx.fill(p, with: .color(accent.opacity(alpha)))
                }
                // 前缘亮线（中心透明 → 端点亮），精确落在揭示扇形前缘
                let startP = RadarRevealFace.pt(c, R * 0.04, front)
                let tip = RadarRevealFace.pt(c, R * 0.98, front)
                var line = Path()
                line.move(to: startP)
                line.addLine(to: tip)
                let grad = Gradient(colors: [
                    Color.white.opacity(0.0), Color.white.opacity(0.85), accent.opacity(0.95)
                ])
                ctx.stroke(line, with: .linearGradient(grad, startPoint: startP, endPoint: tip),
                           style: StrokeStyle(lineWidth: max(1.6, size * 0.008), lineCap: .round))
                // 端点亮点
                let d = max(3, size * 0.014)
                let dot = CGRect(x: tip.x - d / 2, y: tip.y - d / 2, width: d, height: d)
                ctx.fill(Path(ellipseIn: dot), with: .color(Color.white.opacity(0.95)))
            }
            .frame(width: size, height: size)
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
    }
}

/// 【v2.16.5】车速进度弧 + 端点锁定脉冲环（网页 drawRadarProgress）
private struct RadarProgressArc: View {
    var size: CGFloat
    var fraction: Double
    var palette: SkinPalette

    @State private var pulse = false

    private var r: CGFloat { size / 2 }
    private var arcR: CGFloat { size * 0.492 }
    /// 端点坐标：角度 0°=正上方，顺时针；起点 120°、扫 240°
    private var endPoint: CGPoint {
        let a = (120.0 + 240.0 * fraction) * .pi / 180
        return CGPoint(x: r + arcR * CGFloat(sin(a)), y: r - arcR * CGFloat(cos(a)))
    }

    var body: some View {
        ZStack {
            // 暗底弧（240°）
            Path { p in
                p.addArc(center: CGPoint(x: r, y: r), radius: arcR,
                         startAngle: .degrees(120), endAngle: .degrees(360), clockwise: true)
            }
            .stroke(palette.tick.opacity(0.12), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            // 进度弧
            if fraction > 0.001 {
                Path { p in
                    p.addArc(center: CGPoint(x: r, y: r), radius: arcR,
                             startAngle: .degrees(120),
                             endAngle: .degrees(CGFloat(120) + CGFloat(240) * CGFloat(fraction)), clockwise: true)
                }
                .stroke(palette.accent, style: StrokeStyle(lineWidth: 3.4, lineCap: .round))
                .shadow(color: palette.accent.opacity(0.85), radius: 4)
            }
            // 端点锁定脉冲环
            Circle()
                .stroke(Color.white.opacity(0.85), lineWidth: 1.2)
                .frame(width: 13, height: 13)
                .scaleEffect(pulse ? 1.3 : 0.85)
                .opacity(pulse ? 0.45 : 0.95)
                .position(endPoint)
            Circle()
                .fill(Color.white)
                .frame(width: 5, height: 5)
                .position(endPoint)
                .shadow(color: palette.accent.opacity(0.9), radius: 3)
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }
}

// MARK: - 数字 HUD 盘

struct HUDDial: View {

    var speed: Double
    var maxScale: Double
    var unit: String
    var roadName: String
    var size: CGFloat
    var palette: SkinPalette
    var skin: DialSkin

    private var r: CGFloat { size / 2 }
    private var fraction: Double { max(0, min(1, speed / max(1, maxScale))) }
    private let segments = 22

    var body: some View {
        ZStack {
            DialBackdrop(size: size, palette: palette, face: skin.faceColor, faceImage: skin.faceImage, faceSlot: .speed)

            // 网格背景
            Canvas { ctx, sz in
                var p = Path()
                let step = sz.width / 9
                var x: CGFloat = 0
                while x <= sz.width {
                    p.move(to: CGPoint(x: x, y: 0))
                    p.addLine(to: CGPoint(x: x, y: sz.height))
                    x += step
                }
                var y: CGFloat = 0
                while y <= sz.height {
                    p.move(to: CGPoint(x: 0, y: y))
                    p.addLine(to: CGPoint(x: sz.width, y: y))
                    y += step
                }
                ctx.stroke(p, with: .color(palette.tick.opacity(0.07)), lineWidth: 0.6)
            }
            .frame(width: size * 0.80, height: size * 0.80)
            .clipShape(Circle())

            VStack(spacing: r * 0.018) {
                Text("SPEED")
                    .font(.system(size: max(7, r * 0.072), weight: .semibold))
                    .tracking(r * 0.02)
                    .foregroundColor(palette.unit.opacity(0.7))

                Text(String(format: "%.0f", speed))
                    .font(.system(size: max(20, r * 0.52), weight: .heavy))
                    .monospacedDigit()
                    .foregroundColor(palette.bigNum)
                    .minimumScaleFactor(0.45)
                    .lineLimit(1)
                    .shadow(color: palette.accent.opacity(0.35), radius: r * 0.08)

                Text(unit)
                    .font(.system(size: max(7, r * 0.080), weight: .semibold))
                    .foregroundColor(palette.unit)
                    .offset(y: -r * 0.01)

                // 分段灯带
                HStack(spacing: r * 0.010) {
                    ForEach(0..<segments, id: \.self) { i in
                        let on = Double(i) / Double(segments - 1) <= fraction
                        RoundedRectangle(cornerRadius: 1.2)
                            .fill(on ? palette.accent : palette.tick.opacity(0.12))
                            .frame(width: r * 0.022, height: r * 0.058)
                            .shadow(color: on ? palette.accent.opacity(0.55) : .clear, radius: r * 0.012)
                    }
                }
                .frame(width: r * 1.22)
                .animation(.easeOut(duration: 0.25), value: fraction)

                Text(roadName.isEmpty ? "定位中…" : roadName)
                    .font(.system(size: max(7, r * 0.078), weight: .medium))
                    .foregroundColor(roadName.isEmpty ? palette.unit.opacity(0.45) : palette.unit.opacity(0.85))
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .frame(maxWidth: r * 0.68)
                    .padding(.top, r * 0.014)
            }
            .offset(y: r * 0.01)
        }
        .frame(width: size, height: size)
    }
}

// MARK: - 环形 LED 盘

struct RingDial: View {

    var speed: Double
    var maxScale: Double
    var unit: String
    var roadName: String
    var size: CGFloat
    var palette: SkinPalette
    var skin: DialSkin

    private var r: CGFloat { size / 2 }
    private var fraction: Double { max(0, min(1, speed / max(1, maxScale))) }
    private let beads = 56

    var body: some View {
        ZStack {
            DialBackdrop(size: size, palette: palette, face: skin.faceColor, faceImage: skin.faceImage, faceSlot: .speed)

            // 内圈细线
            Circle()
                .stroke(palette.tick.opacity(0.10), lineWidth: 0.8)
                .frame(width: size * 0.70, height: size * 0.70)

            // 环形灯珠：从正上方顺时针点亮
            ForEach(0..<beads, id: \.self) { i in
                let pos = Double(i) / Double(beads - 1)
                let on = pos <= fraction
                let hot = pos > fraction - 0.06 && on
                RoundedRectangle(cornerRadius: r * 0.008)
                    .fill(on ? palette.accent : palette.tick.opacity(0.10))
                    .frame(width: r * 0.026, height: r * 0.105)
                    .offset(y: -r * 0.80)
                    .rotationEffect(.degrees(Double(i) * 360.0 / Double(beads)))
                    .shadow(color: hot ? palette.accent.opacity(0.9) : .clear, radius: r * 0.03)
                    .opacity(on ? 1.0 : 0.55)
            }

            VStack(spacing: r * 0.010) {
                Text(String(format: "%.0f", speed))
                    .font(.system(size: max(18, r * 0.50), weight: .bold))
                    .monospacedDigit()
                    .foregroundColor(palette.bigNum)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Text(unit)
                    .font(.system(size: max(7, r * 0.082), weight: .semibold))
                    .foregroundColor(palette.unit)
                Text(roadName.isEmpty ? "定位中…" : roadName)
                    .font(.system(size: max(7, r * 0.078), weight: .medium))
                    .foregroundColor(roadName.isEmpty ? palette.unit.opacity(0.45) : palette.accent.opacity(0.9))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: r * 0.64)
                    .padding(.top, r * 0.008)
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - 弧带盘（270° 弧 + 弧头光点）

struct ArcDial: View {

    var speed: Double
    var maxScale: Double
    var unit: String
    var roadName: String
    var size: CGFloat
    var palette: SkinPalette
    var skin: DialSkin

    private var r: CGFloat { size / 2 }
    private var fraction: Double { max(0, min(1, speed / max(1, maxScale))) }

    /// 开口朝下的 270° 弧：0 在左下 135°，满量程在 405°（= 右下 45°）
    private let startDeg: Double = 135
    private let sweep: Double = 270

    private var headDeg: Double { startDeg + sweep * fraction }
    private var arcR: CGFloat { r * 0.855 }
    private var arcW: CGFloat { max(5, r * 0.078) }

    var body: some View {
        ZStack {
            DialBackdrop(size: size, palette: palette, face: skin.faceColor, faceImage: skin.faceImage, faceSlot: .speed)

            // 底弧（全量程）
            RingArc(startDeg: startDeg, endDeg: startDeg + sweep, radius: arcR)
                .stroke(palette.tick.opacity(0.15),
                        style: StrokeStyle(lineWidth: arcW, lineCap: .round))
                .frame(width: size, height: size)

            // 速度弧
            if fraction > 0.002 {
                RingArc(startDeg: startDeg, endDeg: headDeg, radius: arcR)
                    .stroke(palette.accent,
                            style: StrokeStyle(lineWidth: arcW, lineCap: .round))
                    .frame(width: size, height: size)
                    .shadow(color: palette.accent.opacity(0.55), radius: r * 0.07)
            }

            // 刻度短线，11 根沿半径方向
            ForEach(0..<11, id: \.self) { i in
                let deg = startDeg + sweep * Double(i) / 10.0
                let major = i % 5 == 0
                Rectangle()
                    .fill(palette.tick.opacity(major ? 0.70 : 0.28))
                    .frame(width: max(1, r * 0.011), height: r * (major ? 0.072 : 0.042))
                    .offset(y: -r * 0.745)
                    .rotationEffect(.degrees(deg + 90))
            }

            // 弧头光点
            Circle()
                .fill(palette.accent)
                .frame(width: max(6, r * 0.082), height: max(6, r * 0.082))
                .offset(x: arcR * CGFloat(cos(headDeg * .pi / 180)),
                        y: arcR * CGFloat(sin(headDeg * .pi / 180)))
                .shadow(color: palette.accent.opacity(0.9), radius: r * 0.06)

            // 三点锚：0 / 半程 / 满程
            ForEach(Array([0.0, 0.5, 1.0].enumerated()), id: \.offset) { pair in
                let deg = startDeg + sweep * pair.element
                Text(String(format: "%.0f", maxScale * pair.element))
                    .font(.system(size: max(7, r * 0.090), weight: .semibold))
                    .foregroundColor(palette.tick.opacity(0.85))
                    .position(x: r + r * 0.615 * CGFloat(cos(deg * .pi / 180)),
                              y: r + r * 0.615 * CGFloat(sin(deg * .pi / 180)))
            }

            VStack(spacing: r * 0.014) {
                Text(String(format: "%.0f", speed))
                    .font(.system(size: max(20, r * 0.54), weight: .heavy))
                    .monospacedDigit()
                    .foregroundColor(palette.bigNum)
                    .minimumScaleFactor(0.45)
                    .lineLimit(1)
                Text(unit)
                    .font(.system(size: max(7, r * 0.086), weight: .semibold))
                    .foregroundColor(palette.unit)
                Text(roadName.isEmpty ? "定位中…" : roadName)
                    .font(.system(size: max(7, r * 0.080), weight: .medium))
                    .foregroundColor(roadName.isEmpty ? palette.unit.opacity(0.45) : palette.accent.opacity(0.9))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: r * 0.70)
                    .padding(.top, r * 0.006)
            }
            .offset(y: r * 0.02)
        }
        .frame(width: size, height: size)
    }
}

// MARK: - 环形声波盘

struct WaveDial: View {

    var speed: Double
    var maxScale: Double
    var unit: String
    var roadName: String
    var size: CGFloat
    var palette: SkinPalette
    var skin: DialSkin

    private var r: CGFloat { size / 2 }
    private var fraction: Double { max(0, min(1, speed / max(1, maxScale))) }
    private let bars = 72

    var body: some View {
        ZStack {
            DialBackdrop(size: size, palette: palette, face: skin.faceColor, faceImage: skin.faceImage, faceSlot: .speed)

            Circle()
                .stroke(palette.tick.opacity(0.10), lineWidth: 0.8)
                .frame(width: size * 0.60, height: size * 0.60)

            // 环绕声波：已点亮区按正弦起伏，未点亮区是一圈矮条
            ForEach(0..<bars, id: \.self) { i in
                let pos = Double(i) / Double(bars)
                let on = pos <= fraction + 0.0001
                let wave = 0.42 + 0.58 * abs(sin(pos * .pi * 9))
                let h: CGFloat = on ? r * CGFloat(0.050 + 0.105 * wave) : r * 0.028
                RoundedRectangle(cornerRadius: r * 0.012)
                    .fill(on ? palette.accent.opacity(0.55 + 0.45 * wave)
                             : palette.tick.opacity(0.13))
                    .frame(width: max(1.2, r * 0.020), height: h)
                    .offset(y: -(r * 0.695 + h / 2))
                    .rotationEffect(.degrees(pos * 360))
                    .shadow(color: on ? palette.accent.opacity(0.45) : .clear, radius: r * 0.02)
            }

            VStack(spacing: r * 0.010) {
                Text(String(format: "%.0f", speed))
                    .font(.system(size: max(18, r * 0.50), weight: .bold))
                    .monospacedDigit()
                    .foregroundColor(palette.bigNum)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Text(unit)
                    .font(.system(size: max(7, r * 0.082), weight: .semibold))
                    .foregroundColor(palette.unit)
                Text(roadName.isEmpty ? "定位中…" : roadName)
                    .font(.system(size: max(7, r * 0.078), weight: .medium))
                    .foregroundColor(roadName.isEmpty ? palette.unit.opacity(0.45) : palette.accent.opacity(0.9))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: r * 0.64)
                    .padding(.top, r * 0.008)
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - 极坐标点阵盘

struct PolarDial: View {

    var speed: Double
    var maxScale: Double
    var unit: String
    var roadName: String
    var size: CGFloat
    var palette: SkinPalette
    var skin: DialSkin

    private var r: CGFloat { size / 2 }
    private var fraction: Double { max(0, min(1, speed / max(1, maxScale))) }
    private let rings = 4
    private let perRing = 40

    var body: some View {
        ZStack {
            DialBackdrop(size: size, palette: palette, face: skin.faceColor, faceImage: skin.faceImage, faceSlot: .speed)

            // 四圈点阵：从 12 点方向顺时针铺满，已走过的角度点亮
            ForEach(0..<rings, id: \.self) { ring in
                let rr = r * (0.34 + 0.155 * CGFloat(ring))
                ForEach(0..<perRing, id: \.self) { k in
                    let pos = Double(k) / Double(perRing)
                    let on = pos <= fraction
                    let deg = pos * 360 - 90
                    Circle()
                        .fill(on ? palette.accent.opacity(0.92) : palette.tick.opacity(0.15))
                        .frame(width: max(1.4, r * (on ? 0.026 : 0.016)),
                               height: max(1.4, r * (on ? 0.026 : 0.016)))
                        .offset(x: rr * CGFloat(cos(deg * .pi / 180)),
                                y: rr * CGFloat(sin(deg * .pi / 180)))
                        .shadow(color: on ? palette.accent.opacity(0.5) : .clear, radius: r * 0.015)
                }
            }

            VStack(spacing: r * 0.010) {
                Text(String(format: "%.0f", speed))
                    .font(.system(size: max(18, r * 0.46), weight: .bold))
                    .monospacedDigit()
                    .foregroundColor(palette.bigNum)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Text(unit)
                    .font(.system(size: max(7, r * 0.078), weight: .semibold))
                    .foregroundColor(palette.unit)
                Text(roadName.isEmpty ? "定位中…" : roadName)
                    .font(.system(size: max(7, r * 0.074), weight: .medium))
                    .foregroundColor(roadName.isEmpty ? palette.unit.opacity(0.45) : palette.accent.opacity(0.9))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: r * 0.58)
                    .padding(.top, r * 0.006)
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - 数码管盘（移植自换肤预览台 seg 样式）

/// 七段数码管风格：中央大数字用分段字形呈现，外圈分段弧逐格点亮。
struct SegDial: View {
    var speed: Double
    var maxScale: Double
    var unit: String
    var roadName: String
    var size: CGFloat
    var palette: SkinPalette
    var skin: DialSkin

    private var r: CGFloat { size / 2 }
    private var fraction: Double { max(0, min(1, speed / max(1, maxScale))) }
    private let segments = 24

    /// 七段数码管的一位数字绘制
    private func sevenSeg(_ digit: Int, w: CGFloat, h: CGFloat, on: Color, off: Color) -> some View {
        let onSet: [Int] = {
            switch digit {
            case 0: return [0,1,2,3,4,5]
            case 1: return [1,2]
            case 2: return [0,1,6,4,3]
            case 3: return [0,1,6,2,3]
            case 4: return [5,6,1,2]
            case 5: return [0,5,6,2,3]
            case 6: return [0,5,6,4,2,3]
            case 7: return [0,1,2]
            case 8: return [0,1,2,3,4,5,6]
            default: return [0,1,5,6,2,3]
            }
        }()
        // 段序：0上 1右上 2右下 3下 4左下 5左上 6中
        let t = max(1.4, w * 0.13)
        return ZStack {
            // 横段
            segRect(0, w, h, t, onSet.contains(0), on, off)
            segRect(3, w, h, t, onSet.contains(3), on, off)
            segRect(6, w, h, t, onSet.contains(6), on, off)
            // 竖段
            vSegRect(1, w, h, t, onSet.contains(1), on, off)
            vSegRect(2, w, h, t, onSet.contains(2), on, off)
            vSegRect(4, w, h, t, onSet.contains(4), on, off)
            vSegRect(5, w, h, t, onSet.contains(5), on, off)
        }
        .frame(width: w, height: h)
    }

    private func segRect(_ which: Int, _ w: CGFloat, _ h: CGFloat, _ t: CGFloat,
                         _ lit: Bool, _ on: Color, _ off: Color) -> some View {
        let y: CGFloat = which == 0 ? -h/2 + t/2 : (which == 3 ? h/2 - t/2 : 0)
        return RoundedRectangle(cornerRadius: t/2)
            .fill(lit ? on : off.opacity(0.10))
            .frame(width: w - t * 1.6, height: t)
            .offset(y: y)
            .shadow(color: lit ? on.opacity(0.55) : .clear, radius: lit ? t * 0.8 : 0)
    }

    private func vSegRect(_ which: Int, _ w: CGFloat, _ h: CGFloat, _ t: CGFloat,
                          _ lit: Bool, _ on: Color, _ off: Color) -> some View {
        let x: CGFloat = (which == 1 || which == 2) ? w/2 - t/2 : -w/2 + t/2
        let y: CGFloat = (which == 1 || which == 5) ? -h/4 : h/4
        return RoundedRectangle(cornerRadius: t/2)
            .fill(lit ? on : off.opacity(0.10))
            .frame(width: t, height: h/2 - t * 1.4)
            .offset(x: x, y: y)
            .shadow(color: lit ? on.opacity(0.55) : .clear, radius: lit ? t * 0.8 : 0)
    }

    // 拆成小视图，避免 body 表达式过复杂导致编译器超时
    private var segmentRings: some View {
        ForEach(0..<segments, id: \.self) { i in
            let pos = Double(i) / Double(segments - 1)
            let lit = pos <= fraction
            RingArc(startDeg: DialG.tickStart + DialG.tickSweep * pos,
                    endDeg: DialG.tickStart + DialG.tickSweep * pos + DialG.tickSweep / Double(segments) * 0.68,
                    radius: r * 0.95)
                .stroke(lit ? palette.accent : palette.tick.opacity(0.16),
                        style: StrokeStyle(lineWidth: max(2, r * 0.045), lineCap: .butt))
                .shadow(color: lit ? palette.accent.opacity(0.5) : .clear, radius: r * 0.02)
        }
    }

    private var digitReadout: some View {
        let digits = String(format: "%03.0f", min(999, speed)).map { Int(String($0)) ?? 0 }
        let dw = r * 0.20
        let dh = r * 0.44
        return HStack(spacing: r * 0.045) {
            ForEach(Array(digits.enumerated()), id: \.offset) { _, d in
                sevenSeg(d, w: dw, h: dh, on: palette.accent, off: palette.tick)
            }
        }
        .offset(y: -r * 0.06)
    }

    private var roadReadout: some View {
        VStack(spacing: r * 0.014) {
            Text(unit)
                .font(.system(size: max(8, r * 0.10), weight: .semibold))
                .foregroundColor(palette.unit)
            Text(roadName.isEmpty ? "定位中…" : roadName)
                .font(.system(size: max(7, r * 0.080), weight: .medium))
                .foregroundColor(roadName.isEmpty ? palette.unit.opacity(0.45) : palette.unit.opacity(0.92))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: r * 0.62)
        }
        .offset(y: r * 0.36)
    }

    var body: some View {
        ZStack {
            DialBackdrop(size: size, palette: palette, face: skin.faceColor, faceImage: skin.faceImage, faceSlot: .speed)
            segmentRings
            digitReadout
            roadReadout
        }
        .frame(width: size, height: size)
    }
}

// MARK: - 运动双弧盘（移植自换肤预览台 dual 样式）

/// 外弧进度 + 内弧指针尾迹 + 中央数字，运动感更强。
struct DualDial: View {
    var speed: Double
    var maxScale: Double
    var unit: String
    var roadName: String
    var size: CGFloat
    var palette: SkinPalette
    var skin: DialSkin

    private var r: CGFloat { size / 2 }
    private var fraction: Double { max(0, min(1, speed / max(1, maxScale))) }

    var body: some View {
        ZStack {
            DialBackdrop(size: size, palette: palette, face: skin.faceColor, faceImage: skin.faceImage, faceSlot: .speed)

            // 外弧轨道 + 进度
            RingArc(startDeg: DialG.tickStart, endDeg: DialG.tickStart + DialG.tickSweep,
                    radius: r * 0.99)
                .stroke(palette.tick.opacity(0.14),
                        style: StrokeStyle(lineWidth: max(2, r * 0.038), lineCap: .round))
            if fraction > 0.001 {
                RingArc(startDeg: DialG.tickStart,
                        endDeg: DialG.tickStart + DialG.tickSweep * fraction,
                        radius: r * 0.99)
                    .stroke(palette.accent,
                            style: StrokeStyle(lineWidth: max(2, r * 0.042), lineCap: .round))
                    .shadow(color: palette.accent.opacity(0.6), radius: r * 0.05)
            }

            // 内弧尾迹（对比色，随速度生长）
            RingArc(startDeg: DialG.tickStart, endDeg: DialG.tickStart + DialG.tickSweep,
                    radius: r * 0.86)
                .stroke(palette.needle.opacity(0.14),
                        style: StrokeStyle(lineWidth: max(1.5, r * 0.018), lineCap: .round))
            if fraction > 0.001 {
                RingArc(startDeg: DialG.tickStart,
                        endDeg: DialG.tickStart + DialG.tickSweep * fraction,
                        radius: r * 0.86)
                    .stroke(palette.needle,
                            style: StrokeStyle(lineWidth: max(1.5, r * 0.020), lineCap: .round))
            }

            VStack(spacing: r * 0.012) {
                Text(String(format: "%.0f", speed))
                    .font(.system(size: max(18, r * 0.50), weight: .heavy))
                    .monospacedDigit()
                    .foregroundColor(palette.bigNum)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Text(unit)
                    .font(.system(size: max(7, r * 0.088), weight: .semibold))
                    .foregroundColor(palette.unit)
                Text(roadName.isEmpty ? "定位中…" : roadName)
                    .font(.system(size: max(7, r * 0.076), weight: .medium))
                    .foregroundColor(roadName.isEmpty ? palette.unit.opacity(0.45) : palette.accent.opacity(0.9))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: r * 0.60)
                    .padding(.top, r * 0.010)
            }
        }
        .frame(width: size, height: size)
    }
}
