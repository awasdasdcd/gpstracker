import SwiftUI
import UIKit

/// 【v2.18.31】苹果车机风状态栏叠加层（纯视觉，不改测速逻辑）。
/// 参考坦克车机仪表：顶部时间/温度/GPS，底部里程/挡位/警告/驻车/油量/四驱，
/// 右侧音乐盘外圈加一圈"氛围光环"，颜色取自当前播放封面主色（取不到则回退冰蓝）。
struct CarMachineChrome: View {
    @ObservedObject private var nowPlaying = NowPlayingService.shared
    @State private var ambientColor: Color

    var speed: Double          // km/h
    var distanceKm: Double     // 累计里程
    var ambientFallback: Color = Color(red: 0.18, green: 0.48, blue: 0.86)

    // 音乐盘相对于全屏的中心与半径（由 SpeedometerView 传入）
    var musicCenter: CGPoint
    var musicRadius: CGFloat

    init(speed: Double,
         distanceKm: Double,
         ambientFallback: Color = Color(red: 0.18, green: 0.48, blue: 0.86),
         musicCenter: CGPoint,
         musicRadius: CGFloat) {
        self.speed = speed
        self.distanceKm = distanceKm
        self.ambientFallback = ambientFallback
        self.musicCenter = musicCenter
        self.musicRadius = musicRadius
        _ambientColor = State(initialValue: ambientFallback)
    }

    private var isMoving: Bool { speed >= 1 }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                // ===== 顶部状态栏：GPS · 时间 · 温度 =====
                VStack(spacing: 2) {
                    HStack(spacing: 5) {
                        Image(systemName: "location.fill")
                        Text("GPS 就绪")
                    }
                    .font(.system(size: 10, weight: .medium))
                    Text(Self.timeText())
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    HStack(spacing: 3) {
                        Image(systemName: "thermometer")
                        Text("环境温度 --°C")
                    }
                    .font(.system(size: 10, weight: .medium))
                }
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.7), radius: 4, y: 1)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .padding(.top, 6)

                // ===== 底部状态栏：油温 / 里程 / 挡位 / 警告 / 驻车 / 油量 / 四驱 =====
                HStack(spacing: 0) {
                    HStack(spacing: 3) {
                        Text("H").font(.system(size: 8))
                        Capsule().fill(LinearGradient(gradient: Gradient(colors: [.blue, .gray, .red]),
                                                      startPoint: .leading, endPoint: .trailing))
                            .frame(width: w * 0.055, height: 3)
                        Text("C").font(.system(size: 8))
                    }
                    Spacer(minLength: 5)

                    Text(String(format: "%.0f km", distanceKm))
                        .font(.system(size: 12, weight: .medium)).monospacedDigit()

                    Spacer(minLength: 5)

                    Text(gearText)
                        .font(.system(size: 22, weight: .semibold, design: .rounded))
                        .foregroundColor(isMoving ? .green : .white)

                    Spacer(minLength: 5)

                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11)).foregroundColor(.red)

                    Spacer(minLength: 5)

                    Text("A").font(.system(size: 13, weight: .bold)) // 自动驻车

                    Spacer(minLength: 5)

                    HStack(spacing: 3) {
                        Text("E").font(.system(size: 8))
                        Capsule().fill(Color.white.opacity(0.65))
                            .frame(width: w * 0.05, height: 3)
                        Text("F").font(.system(size: 8))
                    }

                    Spacer(minLength: 5)

                    Text("2H").font(.system(size: 12, weight: .bold)).foregroundColor(.green)
                }
                .foregroundColor(.white.opacity(0.92))
                .shadow(color: .black.opacity(0.8), radius: 3, y: 1)
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 5)

                // ===== 音乐盘外圈氛围光环：随封面主色 =====
                if nowPlaying.available {
                    Circle()
                        .stroke(
                            AngularGradient(gradient: Gradient(colors: [
                                ambientColor,
                                ambientColor.opacity(0.2),
                                ambientColor
                            ]), center: .center),
                            lineWidth: max(3, musicRadius * 0.055)
                        )
                        .frame(width: musicRadius * 2.16, height: musicRadius * 2.16)
                        .shadow(color: ambientColor.opacity(0.8), radius: 12)
                        .position(x: musicCenter.x, y: musicCenter.y)
                }
            }
            .frame(width: w, height: h)
        }
        .allowsHitTesting(false) // 纯视觉，完全穿透触摸
        .onAppear { refreshAmbient() }
        .onReceive(nowPlaying.$artwork) { _ in refreshAmbient() }
    }

    // MARK: - 氛围取色（封面平均色，缓存到 @State 避免逐帧重算）
    private func refreshAmbient() {
        var c = ambientFallback
        if let img = nowPlaying.artwork {
            c = Self.averageColor(img) ?? ambientFallback
        }
        withAnimation(.easeInOut(duration: 0.5)) { ambientColor = c }
    }

    private static func averageColor(_ image: UIImage) -> Color? {
        let size = CGSize(width: 8, height: 8)
        let renderer = UIGraphicsImageRenderer(size: size)
        let img = renderer.image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        guard let cg = img.cgImage,
              let data = cg.dataProvider?.data,
              let ptr = CFDataGetBytePtr(data) else { return nil }
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
        let count = 64
        for i in 0..<count {
            let off = i * 4
            r += CGFloat(ptr[off]) / 255
            g += CGFloat(ptr[off + 1]) / 255
            b += CGFloat(ptr[off + 2]) / 255
        }
        r /= CGFloat(count); g /= CGFloat(count); b /= CGFloat(count)
        func lift(_ v: CGFloat) -> CGFloat { min(1, v * 1.15 + 0.12) }
        return Color(red: lift(r), green: lift(g), blue: lift(b))
    }

    private var gearText: String {
        if speed < 1 { return "P" }
        if speed < 20 { return "D1" }
        if speed < 40 { return "D2" }
        if speed < 70 { return "D3" }
        return "D"
    }

    private static func timeText() -> String {
        let d = Date()
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: d)
    }
}
