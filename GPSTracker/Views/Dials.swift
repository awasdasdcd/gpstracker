import SwiftUI
import UIKit

/// 表盘几何：与原版抓图一致 —— 0 在 43°，满量程在 310°（约 267° 扫过）
enum DialGeom {
    static let startDeg: Double = 43
    static let sweepDeg: Double = 267
}

private func polar(_ center: CGPoint, _ radius: CGFloat, _ deg: Double) -> CGPoint {
    let rad = deg * Double.pi / 180.0
    return CGPoint(x: center.x + radius * CGFloat(cos(rad)),
                   y: center.y + radius * CGFloat(sin(rad)))
}

/// 圆弧（用于外圈上的电量/进度弧）
struct RingArc: Shape {
    var startDeg: Double
    var endDeg: Double
    var radius: CGFloat

    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard abs(endDeg - startDeg) > 0.01 else { return p }
        p.addArc(center: CGPoint(x: rect.midX, y: rect.midY),
                 radius: radius,
                 startAngle: .degrees(startDeg),
                 endAngle: .degrees(endDeg),
                 clockwise: false)
        return p
    }
}

/// 表盘底座：纯黑盘面 + 亮边 + 灰色外圈，边缘做柔化，让地图从雾化的边里透出来
struct DialBackdrop: View {
    var size: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.black)
                .frame(width: size, height: size)
                .blur(radius: size * 0.018)
                .shadow(color: .black.opacity(0.96), radius: size * 0.10)

            Circle()
                .stroke(Color.white.opacity(0.15), lineWidth: max(0.7, size * 0.004))
                .frame(width: size * 1.045, height: size * 1.045)
                .blur(radius: size * 0.003)

            Circle()
                .stroke(Theme.dialBezel, lineWidth: size * 0.055)
                .frame(width: size * 1.155, height: size * 1.155)
                .shadow(color: .black.opacity(0.92), radius: size * 0.09)
        }
    }
}

/// 左侧车速表盘
struct SpeedDialView: View {

    var speed: Double            // 显示单位下的读数
    var maxScale: Double
    var unit: String
    var altitude: Double
    var gpsAccuracy: Double
    var hasFix: Bool
    var size: CGFloat            // 盘面直径

    private var radius: CGFloat { size / 2 }

    private var labels: [Double] {
        let count = unit == "km/h" ? 10 : 9
        return (0..<count).map { maxScale * Double($0) / Double(count - 1) }
    }

    private var fraction: Double {
        max(0, min(1, speed / max(1, maxScale)))
    }

    var body: some View {
        ZStack {
            DialBackdrop(size: size)

            // 刻度点 + 数字
            GeometryReader { geo in
                let c = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
                ZStack {
                    ForEach(0..<labels.count, id: \.self) { i in
                        let deg = DialGeom.startDeg + DialGeom.sweepDeg * Double(i) / Double(labels.count - 1)
                        let p = polar(c, radius * 0.968, deg)
                        Rectangle()
                            .fill(Color.white.opacity(0.55))
                            .frame(width: max(1, radius * 0.012), height: max(2, radius * 0.033))
                            .rotationEffect(.degrees(deg + 90))
                            .position(x: p.x, y: p.y)
                    }

                    ForEach(0..<labels.count, id: \.self) { i in
                        let deg = DialGeom.startDeg + DialGeom.sweepDeg * Double(i) / Double(labels.count - 1)
                        let p = polar(c, radius * 0.855, deg)
                        Text(labelText(labels[i]))
                            .font(.system(size: radius * 0.125, weight: .medium))
                            .foregroundColor(Theme.dialNum)
                            .position(x: p.x, y: p.y)
                    }
                }
            }
            .frame(width: size, height: size)

            // 中心读数
            VStack(spacing: -radius * 0.02) {
                Text(String(format: "%.0f", speed))
                    .font(.system(size: radius * 0.60, weight: .bold))
                    .monospacedDigit()
                    .foregroundColor(.white)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .frame(height: radius * 0.72)
                Text(unit)
                    .font(.system(size: radius * 0.155, weight: .regular))
                    .foregroundColor(Theme.dialTop)

                HStack(spacing: radius * 0.03) {
                    Image(systemName: "mountain.2.fill")
                        .font(.system(size: radius * 0.105, weight: .semibold))
                    Text(String(format: "%.1fm", altitude))
                        .font(.system(size: radius * 0.115, weight: .regular))
                }
                .foregroundColor(Color(white: 0.88))
                .padding(.top, radius * 0.05)
            }
            .frame(width: size * 0.72)
            .offset(y: -radius * 0.06)

            // 红色指针
            Rectangle()
                .fill(Theme.dialHand)
                .frame(width: max(1.6, radius * 0.016), height: radius * 0.40)
                .offset(y: -radius * 0.80)
                .rotationEffect(.degrees(DialGeom.startDeg + DialGeom.sweepDeg * fraction + 90))

            // 寻星环（黄弧 + 绿点）
            gpsRing
        }
        .frame(width: size * 1.32, height: size * 1.32)
    }

    private var gpsRing: some View {
        let ringR = radius * 0.17
        let arcStart: Double = -55
        let arcSweep: Double = hasFix ? 300 : 190

        return ZStack {
            RingArc(startDeg: arcStart, endDeg: arcStart + arcSweep, radius: ringR)
                .stroke(Theme.arcYellow, style: StrokeStyle(lineWidth: max(2, radius * 0.035), lineCap: .butt))
                .frame(width: ringR * 2, height: ringR * 2)

            Circle()
                .fill(Theme.arcGreen)
                .frame(width: max(3, radius * 0.055), height: max(3, radius * 0.055))
                .offset(x: ringR * CGFloat(cos((arcStart + arcSweep) * Double.pi / 180)),
                        y: ringR * CGFloat(sin((arcStart + arcSweep) * Double.pi / 180)))
        }
        .offset(x: radius * 0.44, y: 0)
        .opacity(0.95)
    }

    private func labelText(_ v: Double) -> String {
        String(format: "%.0f", v)
    }
}

/// 右侧表盘：电量 + 音乐
struct MusicDialView: View {

    var size: CGFloat
    var batteryLevel: Int
    var charging: Bool

    @ObservedObject private var music = NowPlayingService.shared

    private var radius: CGFloat { size / 2 }
    private var level: Int { batteryLevel < 0 ? 100 : max(0, min(100, batteryLevel)) }

    var body: some View {
        ZStack {
            DialBackdrop(size: size)

            // 环上的小点
            GeometryReader { geo in
                let c = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
                ZStack {
                    ForEach(0..<12, id: \.self) { i in
                        let deg = 13.0 + Double(i) * 30.0
                        let p = polar(c, radius * 0.955, deg)
                        Circle()
                            .fill(Color.white.opacity(0.85))
                            .frame(width: max(1.6, radius * 0.022), height: max(1.6, radius * 0.022))
                            .position(x: p.x, y: p.y)
                    }
                }
            }
            .frame(width: size, height: size)

            // 电量弧（从正下方顺时针）
            if batteryLevel >= 0 {
                RingArc(startDeg: 90, endDeg: 90 + 360.0 * Double(level) / 100.0, radius: radius * 1.10)
                    .stroke(Theme.batteryArc, style: StrokeStyle(lineWidth: size * 0.055, lineCap: .round))
                    .frame(width: size * 1.30, height: size * 1.30)
            }

            // 音乐进度弧（从正上方顺时针）
            if music.available, music.duration > 0 {
                RingArc(startDeg: -90,
                        endDeg: -90 + 360.0 * min(1, music.elapsed / music.duration),
                        radius: radius * 1.10)
                    .stroke(Color.white, style: StrokeStyle(lineWidth: size * 0.055, lineCap: .round))
                    .frame(width: size * 1.30, height: size * 1.30)
            }

            // 电量信息
            VStack(spacing: radius * 0.035) {
                ZStack {
                    Circle()
                        .stroke(Color(white: 0.22), lineWidth: max(1.5, radius * 0.018))
                        .frame(width: radius * 0.24, height: radius * 0.24)
                    Image(systemName: charging ? "bolt.fill" : "bolt")
                        .font(.system(size: radius * 0.10, weight: .bold))
                        .foregroundColor(Color(white: 0.25))
                }
                Text("\(level)%")
                    .font(.system(size: radius * 0.115, weight: .bold))
                    .foregroundColor(.white)
                    .monospacedDigit()
            }
            .offset(x: -radius * 0.78, y: -radius * 0.10)

            musicCard
        }
        .frame(width: size * 1.32, height: size * 1.32)
    }

    // MARK: - 音乐卡

    @ViewBuilder
    private var musicCard: some View {
        let cardW = radius * 1.34
        let cardH = radius * 1.30

        if music.available, let art = music.artwork {
            ZStack(alignment: .topLeading) {
                Image(uiImage: art)
                    .resizable()
                    .scaledToFill()
                    .frame(width: cardW, height: cardH)
                    .clipped()

                LinearGradient(colors: [.black.opacity(0.72), .black.opacity(0.18), .black.opacity(0.62)],
                               startPoint: .top, endPoint: .bottom)

                VStack(alignment: .leading, spacing: 1) {
                    Text(music.title)
                        .font(.system(size: radius * 0.105, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(music.artist.isEmpty ? "正在播放" : music.artist)
                        .font(.system(size: radius * 0.085))
                        .foregroundColor(Color.white.opacity(0.8))
                        .lineLimit(1)

                    Spacer(minLength: 0)

                    HStack(spacing: radius * 0.10) {
                        controlButton("backward.fill", size: radius * 0.14) { music.previous() }
                        controlButton(music.playing ? "pause.fill" : "play.fill", size: radius * 0.19) { music.playPause() }
                        controlButton("forward.fill", size: radius * 0.14) { music.next() }
                    }

                    Text(timeText(music.elapsed))
                        .font(.system(size: radius * 0.085, weight: .medium))
                        .foregroundColor(Color.white.opacity(0.85))
                        .padding(.top, radius * 0.02)
                }
                .padding(radius * 0.09)
                .frame(width: cardW, height: cardH, alignment: .topLeading)
            }
            .frame(width: cardW, height: cardH)
            .clipShape(RoundedRectangle(cornerRadius: radius * 0.11, style: .continuous))
        } else {
            RoundedRectangle(cornerRadius: radius * 0.11, style: .continuous)
                .fill(Color(white: 0.09))
                .frame(width: cardW * 0.86, height: cardH * 0.86)
                .overlay(
                    Image(systemName: "music.note")
                        .font(.system(size: radius * 0.34, weight: .medium))
                        .foregroundColor(.white)
                )
        }
    }

    private func controlButton(_ icon: String, size s: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                Circle().fill(Color.white.opacity(0.16))
                    .frame(width: s * 1.9, height: s * 1.9)
                Image(systemName: icon)
                    .font(.system(size: s, weight: .semibold))
                    .foregroundColor(.white)
            }
        }
        .buttonStyle(.plain)
    }

    private func timeText(_ t: TimeInterval) -> String {
        let total = Int(max(0, t))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
