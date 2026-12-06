import SwiftUI

/// 圆形速度表盘：背景轨道 + 渐变进度弧 + 刻度 + 中心大数字
struct SpeedGauge: View {

    var speed: Double          // 当前读数（已是显示单位）
    var maxScale: Double       // 表盘满量程（同一单位）
    var unitText: String

    private let startDeg: Double = 135
    private let sweepDeg: Double = 270

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let lineWidth = max(13, size * 0.052)
            let radius = (size - lineWidth) / 2 - 8
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let frac = max(0, min(1, speed / max(1, maxScale)))

            ZStack {
                // 背景轨道
                Canvas { ctx, _ in
                    var p = Path()
                    p.addArc(center: center, radius: radius,
                             startAngle: .degrees(startDeg),
                             endAngle: .degrees(startDeg + sweepDeg),
                             clockwise: false)
                    ctx.stroke(p, with: .color(Color.white.opacity(0.06)),
                               style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                }

                // 渐变进度弧
                Canvas { ctx, _ in
                    guard frac > 0.001 else { return }
                    var p = Path()
                    p.addArc(center: center, radius: radius,
                             startAngle: .degrees(startDeg),
                             endAngle: .degrees(startDeg + sweepDeg * frac),
                             clockwise: false)
                    ctx.stroke(p, with: .linearGradient(
                        Gradient(colors: [Theme.cyan, Theme.blue, Theme.purple, Theme.red]),
                        startPoint: CGPoint(x: 0, y: geo.size.height),
                        endPoint: CGPoint(x: geo.size.width, y: 0)),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                }

                // 刻度
                Canvas { ctx, _ in
                    let total = 40
                    for i in 0...total {
                        let major = (i % 5 == 0)
                        let deg = startDeg + sweepDeg * Double(i) / Double(total)
                        let outer = radius - lineWidth * 0.85
                        let inner = outer - (major ? lineWidth * 0.85 : lineWidth * 0.42)
                        var seg = Path()
                        seg.move(to: point(center, outer, deg))
                        seg.addLine(to: point(center, inner, deg))
                        ctx.stroke(seg,
                                   with: .color(Color.white.opacity(major ? 0.55 : 0.18)),
                                   style: StrokeStyle(lineWidth: major ? 2.5 : 1.5, lineCap: .round))
                    }
                }

                // 刻度数字
                ForEach(0...8, id: \.self) { i in
                    let deg = startDeg + sweepDeg * Double(i) / 8
                    let labelRadius = radius - lineWidth * 2.1
                    Text("\(Int(maxScale * Double(i) / 8))")
                        .font(.system(size: max(10, size * 0.040), weight: .semibold, design: .rounded))
                        .foregroundColor(Theme.textFaint)
                        .position(point(center, labelRadius, deg))
                }

                // 中心读数
                VStack(spacing: 0) {
                    Text(String(format: "%.0f", speed))
                        .font(.system(size: size * 0.235, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(Theme.text)
                        .minimumScaleFactor(0.4)
                        .lineLimit(1)
                    Text(unitText)
                        .font(.system(size: size * 0.055, weight: .semibold, design: .rounded))
                        .foregroundColor(Theme.cyan.opacity(0.85))
                        .padding(.top, -size * 0.01)
                }
                .frame(width: size * 0.62)
            }
        }
    }

    private func point(_ center: CGPoint, _ radius: CGFloat, _ deg: Double) -> CGPoint {
        let rad: Double = deg * Double.pi / 180.0
        let dx: CGFloat = radius * CGFloat(cos(rad))
        let dy: CGFloat = radius * CGFloat(sin(rad))
        return CGPoint(x: center.x + dx, y: center.y + dy)
    }
}

/// 小统计卡
struct StatCard: View {
    var icon: String
    var title: String
    var value: String
    var unit: String = ""
    var tint: Color = Theme.cyan

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(tint)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(Theme.textFaint)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(value)
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(Theme.text)
                    Text(unit)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(Theme.textDim)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(radius: 14)
    }
}
