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
    var color: Color = Color.white.opacity(0.80)

    var body: some View {
        ZStack {
            ForEach(0..<count, id: \.self) { i in
                let deg = DialG.tickStart + DialG.tickSweep * Double(i) / Double(max(1, count - 1))
                Circle()
                    .fill(color)
                    .frame(width: max(1.4, radius * DialG.tickDotW * 2),
                           height: max(1.4, radius * DialG.tickDotW * 2))
                    .offset(x: radius * DialG.tickR * CGFloat(cos(deg * D2R)),
                            y: radius * DialG.tickR * CGFloat(sin(deg * D2R)))
            }
        }
    }
}

/// 表盘底座：盘面 + 亮边 + 外圈（外圈带一圈投影，边缘融进地图）
struct DialBackdrop: View {
    var size: CGFloat          // 盘面直径
    var palette: SkinPalette = DialSkin.classic.palette
    var face: Color = .black

    private var r: CGFloat { size / 2 }

    var body: some View {
        ZStack {
            Circle()
                .fill(face)
                .frame(width: size, height: size)
                .shadow(color: palette.bezelGlow.opacity(0.95), radius: r * 0.24)

            Circle()
                .stroke(palette.rim,
                        lineWidth: max(0.6, r * DialG.rimW))
                .frame(width: size * DialG.rimR, height: size * DialG.rimR)

            Circle()
                .stroke(palette.bezel, lineWidth: r * DialG.bezelW)
                .frame(width: size * DialG.bezelR, height: size * DialG.bezelR)
                .shadow(color: palette.bezelGlow.opacity(0.9), radius: r * 0.18)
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
    var palette: SkinPalette
    var skin: DialSkin = .classic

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
            DialBackdrop(size: size, palette: palette, face: skin.faceColor)

            TickDots(radius: r, count: DialG.tickCount, color: palette.tick)

            // 刻度数字（原版不随盘旋转）
            ForEach(0..<DialG.tickCount, id: \.self) { i in
                let deg = DialG.tickStart + DialG.tickSweep * Double(i) / Double(DialG.tickCount - 1)
                Text(String(format: "%.0f", labels[i]))
                    .font(.system(size: max(8, r * DialG.numSize), weight: .medium))
                    .foregroundColor(palette.tick)
                    .position(polar(CGPoint(x: r, y: r), r * DialG.numR, deg))
            }

            // 中心大数字
            Text(String(format: "%.0f", speed))
                .font(.system(size: max(18, r * DialG.bigSize), weight: .bold))
                .monospacedDigit()
                .foregroundColor(palette.bigNum)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .position(x: r, y: r + r * DialG.bigDy)

            Text(unit)
                .font(.system(size: max(7, r * DialG.unitSize)))
                .foregroundColor(palette.unit)
                .position(x: r, y: r + r * DialG.unitDy)

            HStack(spacing: r * 0.02) {
                Image(systemName: "triangle.fill")
                    .font(.system(size: max(6, r * DialG.altSize * 0.72)))
                Text(String(format: "%.1fm", altitude))
                    .font(.system(size: max(7, r * DialG.altSize)))
            }
            .foregroundColor(palette.unit)
            .position(x: r, y: r + r * DialG.altDy)

            // 细指针（不落在圆心，从 0.54R 伸到 1.065R）
            Needle(center: CGPoint(x: r, y: r),
                   radius: r,
                   deg: DialG.tickStart + DialG.tickSweep * fraction + 90,
                   color: palette.needle)
        }
        .frame(width: size, height: size)
    }
}

/// 指针
private struct Needle: View {
    var center: CGPoint
    var radius: CGFloat
    var deg: Double
    var color: Color

    var body: some View {
        Path { p in
            p.move(to: polar(center, radius * DialG.needleIn, deg))
            p.addLine(to: polar(center, radius * DialG.needleOut, deg))
        }
        .stroke(color,
                style: StrokeStyle(lineWidth: max(1.6, radius * DialG.needleW), lineCap: .butt))
    }
}

// MARK: - 右盘：电量 + 音乐

struct MusicDialView: View {

    var size: CGFloat
    var batteryLevel: Int
    var charging: Bool
    var palette: SkinPalette
    var skin: DialSkin = .classic
    var lyricsEnabled: Bool = true

    @ObservedObject private var music = NowPlayingService.shared
    @ObservedObject private var lyrics = LyricsService.shared

    private var r: CGFloat { size / 2 }
    private var level: Int { batteryLevel < 0 ? 100 : max(0, min(100, batteryLevel)) }

    var body: some View {
        ZStack {
            DialBackdrop(size: size, palette: palette, face: skin.faceColor)

            // 外圈小点
            ForEach(0..<DialG.dotN, id: \.self) { i in
                let deg = DialG.dotStart + Double(i) * 360.0 / Double(DialG.dotN)
                Circle()
                    .fill(palette.tick.opacity(0.85))
                    .frame(width: max(1.4, r * DialG.dotW), height: max(1.4, r * DialG.dotW))
                    .offset(x: r * DialG.dotR * CGFloat(cos(deg * D2R)),
                            y: r * DialG.dotR * CGFloat(sin(deg * D2R)))
            }

            // 音乐卡 + 曲目信息（居中，贴合圆盘）
            musicColumn

            // 电量弧 + 电量图标放到最上层，确保永远不被音乐卡遮挡
            if batteryLevel >= 0 {
                RingArc(startDeg: DialG.batStart,
                        endDeg: DialG.batStart - 360.0 * Double(level) / 100.0,
                        radius: r * DialG.batArcR)
                    .stroke(palette.battery,
                            style: StrokeStyle(lineWidth: max(2, r * DialG.batArcW), lineCap: .round))
                    .frame(width: size * 1.30, height: size * 1.30)
            }

            batteryBadge
        }
        .frame(width: size, height: size)
        .onChange(of: music.title) { newTitle in
            if lyricsEnabled { lyrics.request(title: newTitle, artist: music.artist) }
        }
        .onChange(of: music.artist) { newArtist in
            if lyricsEnabled { lyrics.request(title: music.title, artist: newArtist) }
        }
        .onAppear {
            if lyricsEnabled && music.available { lyrics.request(title: music.title, artist: music.artist) }
        }
    }

    private var batteryBadge: some View {
        VStack(spacing: r * 0.012) {
            ZStack {
                Circle()
                    .stroke(palette.battery.opacity(0.55), lineWidth: max(1.2, r * 0.018))
                    .frame(width: r * DialG.batRingR * 2, height: r * DialG.batRingR * 2)
                Image(systemName: charging ? "bolt.fill" : "bolt")
                    .font(.system(size: max(7, r * 0.090), weight: .bold))
                    .foregroundColor(palette.battery.opacity(0.85))
            }
            Text("\(level)%")
                .font(.system(size: max(8, r * DialG.batPctSize), weight: .bold))
                .foregroundColor(palette.bigNum)
                .monospacedDigit()
                .shadow(color: .black.opacity(0.7), radius: 2)
        }
        .offset(x: r * DialG.batIconDx,
                y: r * DialG.batIconDy - r * 0.02)
    }

    // MARK: 音乐卡（封面铺满 + 歌词 + 控制 + 进度，居中贴合圆盘）

    /// 卡片略收窄、增大圆角，让矩形更像盘中的一枚"玻璃嵌片"
    private var cardW: CGFloat { r * 1.16 }
    private var cardH: CGFloat { r * 1.30 }
    private var cardRadius: CGFloat { max(12, r * 0.20) }
    /// 卡内左右留白
    private var cardPad: CGFloat { r * 0.088 }

    private var musicColumn: some View {
        cover.offset(x: r * 0.02, y: -r * 0.02)
    }

    private var cover: some View {
        ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
                .fill(palette.cardBg)

            if let art = music.artwork {
                Image(uiImage: art)
                    .resizable()
                    .scaledToFill()
                    .frame(width: cardW, height: cardH)
                    .clipped()
            } else {
                ZStack {
                    LinearGradient(colors: [palette.cardBg, palette.bezel.opacity(0.85)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "music.note")
                        .font(.system(size: max(20, r * 0.30), weight: .medium))
                        .foregroundColor(Color.white.opacity(0.85))
                }
                .frame(width: cardW, height: cardH)
            }

            // 双层压暗：顶部轻、底部重，中间留一点让歌词透出来，保证文字可读又饱满
            LinearGradient(stops: [.init(color: .black.opacity(0.12), location: 0),
                                   .init(color: .black.opacity(0.22), location: 0.30),
                                   .init(color: .black.opacity(0.55), location: 0.62),
                                   .init(color: .black.opacity(0.90), location: 1)],
                           startPoint: .top, endPoint: .bottom)

            if music.available {
                infoOverlay
            } else {
                VStack(spacing: r * 0.05) {
                    Image(systemName: "music.note")
                        .font(.system(size: r * 0.20, weight: .light))
                        .foregroundColor(.white.opacity(0.55))
                    Text("暂无播放")
                        .font(.system(size: max(11, r * 0.112), weight: .semibold))
                        .foregroundColor(.white.opacity(0.75))
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.bottom, r * 0.18)
            }
        }
        .frame(width: cardW, height: cardH)
        .clipShape(RoundedRectangle(cornerRadius: cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
                .stroke(palette.rim.opacity(0.55), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.55), radius: r * 0.10, y: r * 0.03)
    }

    private var infoOverlay: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 曲目信息
            HStack(alignment: .center, spacing: r * 0.03) {
                VStack(alignment: .leading, spacing: r * 0.012) {
                    Text(music.title.isEmpty ? "正在播放" : music.title)
                        .font(.system(size: max(13, r * 0.128), weight: .heavy))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .shadow(color: .black.opacity(0.8), radius: 3, y: 1)

                    Text(music.artist.isEmpty ? "未知艺术家" : music.artist)
                        .font(.system(size: max(9, r * 0.096), weight: .medium))
                        .foregroundColor(Color.white.opacity(0.80))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
                if !music.source.isEmpty && music.source != "—" {
                    Text(music.source)
                        .font(.system(size: max(7, r * 0.075), weight: .semibold))
                        .foregroundColor(palette.accent.opacity(0.9))
                        .padding(.horizontal, r * 0.035)
                        .padding(.vertical, r * 0.018)
                        .background(Capsule().fill(Color.black.opacity(0.35)))
                }
            }

            // 歌词区（跟随播放进度）
            if lyricsEnabled {
                lyricBlock
                    .padding(.top, r * 0.045)
            }

            Spacer(minLength: r * 0.02)

            HStack(spacing: r * 0.125) {
                iconButton("backward.fill", icon: r * 0.148) { music.previous() }
                iconButton(music.playing ? "pause.fill" : "play.fill", icon: r * 0.198, big: true) { music.playPause() }
                iconButton("forward.fill", icon: r * 0.148) { music.next() }
            }
            .frame(maxWidth: .infinity, alignment: .center)

            progressLine
                .padding(.top, r * 0.038)
        }
        .padding(.horizontal, cardPad)
        .padding(.top, r * 0.070)
        .padding(.bottom, r * 0.062)
        .frame(width: cardW, height: cardH, alignment: .bottomLeading)
    }

    /// 歌词：上一行 / 当前行(高亮) / 下一行；无歌词时显示提示
    private var lyricBlock: some View {
        let line = lyrics.line(at: music.elapsed)
        return VStack(alignment: .leading, spacing: r * 0.022) {
            if !line.prev.isEmpty {
                Text(line.prev)
                    .font(.system(size: max(8, r * 0.082), weight: .regular))
                    .foregroundColor(.white.opacity(0.38))
                    .lineLimit(1)
            }
            if !line.cur.isEmpty {
                Text(line.cur)
                    .font(.system(size: max(10, r * 0.104), weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .shadow(color: palette.accent.opacity(0.55), radius: 4, y: 0)
                    .fixedSize(horizontal: false, vertical: true)
                    .animation(.easeInOut(duration: 0.25), value: line.cur)
            } else if lyrics.lines.isEmpty {
                Text("♪  歌词加载中…")
                    .font(.system(size: max(8, r * 0.080), weight: .regular))
                    .foregroundColor(.white.opacity(0.45))
                    .lineLimit(1)
            }
            if !line.next.isEmpty {
                Text(line.next)
                    .font(.system(size: max(8, r * 0.082), weight: .regular))
                    .foregroundColor(.white.opacity(0.38))
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var progressLine: some View {
        VStack(spacing: r * 0.016) {
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.26))
                    .frame(height: max(2, r * 0.020))
                Capsule().fill(palette.accent)
                    .frame(width: max(0, cardW - cardPad * 2) * CGFloat(progressFraction),
                           height: max(2, r * 0.020))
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
