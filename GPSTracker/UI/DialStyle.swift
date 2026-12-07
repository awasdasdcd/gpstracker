import SwiftUI

/// 表盘**形态**（与皮肤配色正交）：同一套配色可以套在刻度盘 / 雷达 / 数字屏 / 环形灯上。
enum DialStyle: String, CaseIterable, Identifiable, Equatable {
    case classic   // 经典刻度盘
    case radar     // 雷达扫描
    case hud       // 数字 HUD + LED 条
    case ring      // 环形 LED

    var id: String { rawValue }

    var name: String {
        switch self {
        case .classic: return "经典盘"
        case .radar:   return "雷达"
        case .hud:     return "数字屏"
        case .ring:    return "光环"
        }
    }

    var icon: String {
        switch self {
        case .classic: return "speedometer"
        case .radar:   return "dot.radiowaves.left.and.right"
        case .hud:     return "rectangle.grid.1x2.fill"
        case .ring:    return "circle.dashed"
        }
    }

    var desc: String {
        switch self {
        case .classic: return "原版刻度 + 指针"
        case .radar:   return "同心圆 + 扫描扇形"
        case .hud:     return "网格 + 分段灯带"
        case .ring:    return "环形灯珠随速度点亮"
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

    /// 速度点在雷达上的角度：从正上方开始顺时针扫 300°
    private var blipAngle: Double { -90 + 300 * fraction }

    var body: some View {
        ZStack {
            DialBackdrop(size: size, palette: palette, face: skin.faceColor)

            // 同心距离环
            ForEach(1..<4, id: \.self) { i in
                Circle()
                    .stroke(palette.tick.opacity(0.13), lineWidth: 0.8)
                    .frame(width: size * 0.92 * CGFloat(i) / 3.0,
                           height: size * 0.92 * CGFloat(i) / 3.0)
            }

            // 十字 + 斜十字
            Group {
                Rectangle().fill(palette.tick.opacity(0.10))
                    .frame(width: 0.7, height: size * 0.88)
                Rectangle().fill(palette.tick.opacity(0.10))
                    .frame(width: size * 0.88, height: 0.7)
                Rectangle().fill(palette.tick.opacity(0.06))
                    .frame(width: 0.6, height: size * 0.82)
                    .rotationEffect(.degrees(45))
                Rectangle().fill(palette.tick.opacity(0.06))
                    .frame(width: 0.6, height: size * 0.82)
                    .rotationEffect(.degrees(-45))
            }

            // 扫描扇形
            RadarSweep(size: size * 0.86, color: palette.accent)

            // 速度光点
            Circle()
                .fill(palette.accent)
                .frame(width: max(3, r * 0.05), height: max(3, r * 0.05))
                .shadow(color: palette.accent.opacity(0.9), radius: r * 0.05)
                .offset(x: r * 0.42 * CGFloat(cos(blipAngle * .pi / 180)),
                        y: r * 0.42 * CGFloat(sin(blipAngle * .pi / 180)))
                .animation(.easeOut(duration: 0.35), value: fraction)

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
        }
        .frame(width: size, height: size)
    }
}

/// 雷达扫描扇形：绕圆心匀速旋转
private struct RadarSweep: View {

    var size: CGFloat
    var color: Color

    @State private var angle: Double = 0

    var body: some View {
        SectorShape(start: -24, end: 0)
            .fill(
                AngularGradient(
                    gradient: Gradient(stops: [
                        .init(color: color.opacity(0.0), location: 0.0),
                        .init(color: color.opacity(0.32), location: 0.85),
                        .init(color: color.opacity(0.55), location: 1.0)
                    ]),
                    center: .center,
                    startAngle: .degrees(-24),
                    endAngle: .degrees(0)
                )
            )
            .frame(width: size, height: size)
            .rotationEffect(.degrees(angle))
            .onAppear {
                angle = 0
                withAnimation(.linear(duration: 3.4).repeatForever(autoreverses: false)) {
                    angle = 360
                }
            }
    }
}

private struct SectorShape: Shape {
    var start: Double
    var end: Double

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: rect.midX, y: rect.midY)
        p.move(to: c)
        p.addArc(center: c,
                 radius: min(rect.width, rect.height) / 2,
                 startAngle: .degrees(start),
                 endAngle: .degrees(end),
                 clockwise: false)
        p.closeSubpath()
        return p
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
            DialBackdrop(size: size, palette: palette, face: skin.faceColor)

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
            DialBackdrop(size: size, palette: palette, face: skin.faceColor)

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
