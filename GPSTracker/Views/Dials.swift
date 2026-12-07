import SwiftUI
import UIKit

/// 表盘几何：全部数值由原版截图反算，并经在线调试器（tuner）定稿。
/// 所有比例都以 **盘面半径 R** 为单位。
enum DialG {
    static let tickStart: Double = 45.5       // 0 刻度角
    static let tickSweep: Double = 269.0      // 量程扫角（0→180）
    static let tickCount = 10
    static let tickR: CGFloat = 0.990         // 刻度点半径
    static let tickDotW: CGFloat = 0.018      // 刻度点直径

    static let numR: CGFloat = 0.888
    static let numSize: CGFloat = 0.107

    static let bigDy: CGFloat = -0.050
    static let bigSize: CGFloat = 0.585
    static let unitDy: CGFloat = 0.330
    static let unitSize: CGFloat = 0.100
    static let altDy: CGFloat = 0.520
    static let altSize: CGFloat = 0.095

    static let needleIn: CGFloat = 0.540
    static let needleOut: CGFloat = 1.065
    static let needleW: CGFloat = 0.012

    static let bezelR: CGFloat = 1.094
    static let bezelW: CGFloat = 0.085
    static let rimR: CGFloat = 1.012
    static let rimW: CGFloat = 0.009
    static let rimOpacity: Double = 0.18

    static let batArcR: CGFloat = 1.094
    static let batArcW: CGFloat = 0.085
    static let batStart: Double = 137.0       // 电量弧起点（从正下方逆时针）

    static let batIconDx: CGFloat = -0.723
    static let batIconDy: CGFloat = -0.044
    static let batRingR: CGFloat = 0.080
    static let batPctSize: CGFloat = 0.115

    static let dotR: CGFloat = 0.982
    static let dotN = 12
    static let dotW: CGFloat = 0.020
    static let dotStart: Double = 15.0

    static let cardW: CGFloat = 0.647
    static let cardH: CGFloat = 0.735
    static let cardCorner: CGFloat = 0.076
}

private let D2R = Double.pi / 180.0

private func polar(_ center: CGPoint, _ radius: CGFloat, _ deg: Double) -> CGPoint {
    CGPoint(x: center.x + radius * CGFloat(cos(deg * D2R)),
            y: center.y + radius * CGFloat(sin(deg * D2R)))
}

/// 任意圆弧（SwiftUI 是翻转坐标系：clockwise 参数语义与屏幕上看到的相反）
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
                 clockwise: endDeg < startDeg)
        return p
    }
}

/// 刻度点
private struct TickDots: View {
    var radius: CGFloat
    var count: Int

    var body: some View {
        ZStack {
            ForEach(0..<count, id: \.self) { i in
                let deg = DialG.tickStart + DialG.tickSweep * Double(i) / Double(max(1, count - 1))
                Circle()
                    .fill(Color.white.opacity(0.80))
                    .frame(width: max(1.4, radius * DialG.tickDotW * 2),
                           height: max(1.4, radius * DialG.tickDotW * 2))
                    .offset(x: radius * DialG.tickR * CGFloat(cos(deg * D2R)),
                            y: radius * DialG.tickR * CGFloat(sin(deg * D2R)))
            }
        }
    }
}

/// 表盘底座：黑盘面 + 亮边 + 灰色外圈（外圈带一圈投影，边缘融进地图）
struct DialBackdrop: View {
    var size: CGFloat          // 盘面直径

    private var r: CGFloat { size / 2 }

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.black)
                .frame(width: size, height: size)
                .shadow(color: .black.opacity(0.95), radius: r * 0.24)

            Circle()
                .stroke(Color.white.opacity(DialG.rimOpacity),
                        lineWidth: max(0.6, r * DialG.rimW))
                .frame(width: size * DialG.rimR, height: size * DialG.rimR)

            Circle()
                .stroke(Theme.dialBezel, lineWidth: r * DialG.bezelW)
                .frame(width: size * DialG.bezelR, height: size * DialG.bezelR)
                .shadow(color: .black.opacity(0.9), radius: r * 0.18)
        }
    }
}

// MARK: - 左盘：车速

struct SpeedDialView: View {

    var speed: Double            // 显示单位下的读数
    var maxScale: Double
    var unit: String
    var altitude: Double
    var hasFix: Bool
    var size: CGFloat            // 盘面直径

    private var r: CGFloat { size / 2 }

    private var labels: [Double] {
        let count = DialG.tickCount
        return (0..<count).map { maxScale * Double($0) / Double(count - 1) }
    }

    private var fraction: Double {
        max(0, min(1, speed / max(1, maxScale)))
    }

    var body: some View {
        ZStack {
            DialBackdrop(size: size)

            TickDots(radius: r, count: DialG.tickCount)

            // 刻度数字（原版不随盘旋转）
            ForEach(0..<DialG.tickCount, id: \.self) { i in
                let deg = DialG.tickStart + DialG.tickSweep * Double(i) / Double(DialG.tickCount - 1)
                Text(String(format: "%.0f", labels[i]))
                    .font(.system(size: max(8, r * DialG.numSize), weight: .medium))
                    .foregroundColor(Theme.dialNum)
                    .position(polar(CGPoint(x: r, y: r), r * DialG.numR, deg))
            }

            // 中心大数字
            Text(String(format: "%.0f", speed))
                .font(.system(size: max(18, r * DialG.bigSize), weight: .bold))
                .monospacedDigit()
                .foregroundColor(.white)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .position(x: r, y: r + r * DialG.bigDy)

            Text(unit)
                .font(.system(size: max(7, r * DialG.unitSize)))
                .foregroundColor(Color(white: 0.62))
                .position(x: r, y: r + r * DialG.unitDy)

            HStack(spacing: r * 0.02) {
                Image(systemName: "triangle.fill")
                    .font(.system(size: max(6, r * DialG.altSize * 0.72)))
                Text(String(format: "%.1fm", altitude))
                    .font(.system(size: max(7, r * DialG.altSize)))
            }
            .foregroundColor(Color(white: 0.88))
            .position(x: r, y: r + r * DialG.altDy)

            // 红色细指针（不落在圆心，从 0.54R 伸到 1.065R）
            Needle(center: CGPoint(x: r, y: r),
                   radius: r,
                   deg: DialG.tickStart + DialG.tickSweep * fraction + 90)
        }
        .frame(width: size, height: size)
    }
}

/// 指针
private struct Needle: View {
    var center: CGPoint
    var radius: CGFloat
    var deg: Double

    var body: some View {
        Path { p in
            p.move(to: polar(center, radius * DialG.needleIn, deg))
            p.addLine(to: polar(center, radius * DialG.needleOut, deg))
        }
        .stroke(Theme.dialHand,
                style: StrokeStyle(lineWidth: max(1.6, radius * DialG.needleW), lineCap: .butt))
    }
}

// MARK: - 右盘：电量 + 音乐

struct MusicDialView: View {

    var size: CGFloat
    var batteryLevel: Int
    var charging: Bool

    @ObservedObject private var music = NowPlayingService.shared

    private var r: CGFloat { size / 2 }
    private var level: Int { batteryLevel < 0 ? 100 : max(0, min(100, batteryLevel)) }

    var body: some View {
        ZStack {
            DialBackdrop(size: size)

            // 外圈小点
            ForEach(0..<DialG.dotN, id: \.self) { i in
                let deg = DialG.dotStart + Double(i) * 360.0 / Double(DialG.dotN)
                Circle()
                    .fill(Color.white.opacity(0.85))
                    .frame(width: max(1.4, r * DialG.dotW), height: max(1.4, r * DialG.dotW))
                    .offset(x: r * DialG.dotR * CGFloat(cos(deg * D2R)),
                            y: r * DialG.dotR * CGFloat(sin(deg * D2R)))
            }

            // 电量弧：从 137° 逆时针，扫过 level%
            if batteryLevel >= 0 {
                RingArc(startDeg: DialG.batStart,
                        endDeg: DialG.batStart - 360.0 * Double(level) / 100.0,
                        radius: r * DialG.batArcR)
                    .stroke(Theme.batteryArc,
                            style: StrokeStyle(lineWidth: max(2, r * DialG.batArcW), lineCap: .round))
                    .frame(width: size * 1.30, height: size * 1.30)
            }

            // 电量图标（左）
            batteryBadge

            // 音乐卡 + 曲目信息
            musicColumn
        }
        .frame(width: size, height: size)
    }

    private var batteryBadge: some View {
        VStack(spacing: r * 0.012) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.24), lineWidth: max(1.2, r * 0.018))
                    .frame(width: r * DialG.batRingR * 2, height: r * DialG.batRingR * 2)
                Image(systemName: charging ? "bolt.fill" : "bolt")
                    .font(.system(size: max(7, r * 0.090), weight: .bold))
                    .foregroundColor(Color.white.opacity(0.45))
            }
            Text("\(level)%")
                .font(.system(size: max(8, r * DialG.batPctSize), weight: .bold))
                .foregroundColor(.white)
                .monospacedDigit()
        }
        .offset(x: r * DialG.batIconDx,
                y: r * DialG.batIconDy - r * 0.02)
    }

    // MARK: 音乐卡（照原版：封面占满卡面，底部曲名 + 控制 + 进度）

    private var cardW: CGFloat { r * 1.24 }
    private var cardH: CGFloat { r * 1.28 }
    private var cardRadius: CGFloat { max(10, r * 0.124) }
    /// 卡内左右留白
    private var cardPad: CGFloat { r * 0.082 }

    private var musicColumn: some View {
        cover.offset(x: r * 0.06)
    }

    private var cover: some View {
        ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
                .fill(Theme.cardBg)

            if let art = music.artwork {
                Image(uiImage: art)
                    .resizable()
                    .scaledToFill()
                    .frame(width: cardW, height: cardH)
                    .clipped()
            } else {
                ZStack {
                    LinearGradient(colors: [Color(white: 0.14), Color(white: 0.06)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "music.note")
                        .font(.system(size: max(20, r * 0.30), weight: .medium))
                        .foregroundColor(Color.white.opacity(0.85))
                }
                .frame(width: cardW, height: cardH)
            }

            // 压暗，保证文字可读
            LinearGradient(stops: [.init(color: .black.opacity(0.0), location: 0),
                                   .init(color: .black.opacity(0.30), location: 0.42),
                                   .init(color: .black.opacity(0.82), location: 1)],
                           startPoint: .top, endPoint: .bottom)

            if music.available {
                infoOverlay
            } else {
                Text("暂无播放")
                    .font(.system(size: max(11, r * 0.112), weight: .semibold))
                    .foregroundColor(.white.opacity(0.75))
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.bottom, r * 0.12)
            }
        }
        .frame(width: cardW, height: cardH)
        .clipShape(RoundedRectangle(cornerRadius: cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.5), radius: r * 0.10, y: r * 0.03)
    }

    private var infoOverlay: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(music.title.isEmpty ? "正在播放" : music.title)
                .font(.system(size: max(13, r * 0.132), weight: .heavy))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .shadow(color: .black.opacity(0.75), radius: 3, y: 1)

            Text(music.artist.isEmpty ? "未知艺术家" : music.artist)
                .font(.system(size: max(10, r * 0.104), weight: .medium))
                .foregroundColor(Color.white.opacity(0.82))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.top, r * 0.014)

            Spacer(minLength: r * 0.03)

            HStack(spacing: r * 0.125) {
                iconButton("backward.fill", icon: r * 0.148) { music.previous() }
                iconButton(music.playing ? "pause.fill" : "play.fill", icon: r * 0.198, big: true) { music.playPause() }
                iconButton("forward.fill", icon: r * 0.148) { music.next() }
            }
            .frame(maxWidth: .infinity, alignment: .center)

            progressLine
                .padding(.top, r * 0.040)
        }
        .padding(.horizontal, cardPad)
        .padding(.top, r * 0.075)
        .padding(.bottom, r * 0.070)
        .frame(width: cardW, height: cardH, alignment: .bottomLeading)
    }

    private var progressLine: some View {
        VStack(spacing: r * 0.016) {
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.26))
                    .frame(height: max(1.6, r * 0.018))
                Capsule().fill(Color.white.opacity(0.96))
                    .frame(width: max(0, cardW - cardPad * 2) * CGFloat(progressFraction),
                           height: max(1.6, r * 0.018))
            }
            HStack {
                Text(timeText(music.elapsed))
                Spacer(minLength: 0)
                Text(timeText(music.duration))
            }
            .font(.system(size: max(8, r * 0.086), weight: .semibold))
            .foregroundColor(Color.white.opacity(0.66))
            .monospacedDigit()
        }
    }

    private func iconButton(_ name: String, icon: CGFloat, big: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                // 三个键都给柔底，保证任意封面颜色上都清晰可点
                Circle().fill(Color.black.opacity(big ? 0.30 : 0.22))
                    .frame(width: icon * (big ? 1.95 : 1.70),
                           height: icon * (big ? 1.95 : 1.70))
                if big {
                    Circle().stroke(Color.white.opacity(0.55), lineWidth: max(1, r * 0.012))
                        .frame(width: icon * 1.95, height: icon * 1.95)
                }
                Image(systemName: name)
                    .font(.system(size: icon, weight: .semibold))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.6), radius: 2, y: 1)
            }
            .frame(width: max(34, icon * 2.1), height: max(34, icon * 2.1))  // 保证触摸热区
        }
        .buttonStyle(.plain)
    }

    private var progressFraction: Double {
        guard music.duration > 0 else { return 0 }
        return max(0, min(1, music.elapsed / music.duration))
    }

    private func timeText(_ t: TimeInterval) -> String {
        let total = Int(max(0, t))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
