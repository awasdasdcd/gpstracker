//
//  AppleCarDashboardView.swift
//  GPSTracker
//
//  【v2.18.33】苹果车机风·全面复刻视图（纯视觉层，不碰测速/静止判定）。
//  参考坦克车机实拍：胶囊超宽屏 / 左侧简洁速度卡 / 中间大面积浅色苹果地图 /
//  右侧氛围环音乐盘 / 顶部时间温度 / 底部黑色状态栏 / 屏幕边缘警告灯 / 卡通宠物。
//  地图由 RootView 的 MapSurface 铺在底层，本视图透明浮在其上，只为非交互卡片做点击屏蔽，
//  中间地图区域留空让触摸透传给高德底图。
//

import SwiftUI
import UIKit

struct AppleCarDashboardView: View {
    @EnvironmentObject var loc: LocationService
    @EnvironmentObject var stats: MotionStats
    @EnvironmentObject var settings: AppSettings

    @ObservedObject private var nowPlaying = NowPlayingService.shared
    @ObservedObject private var weather = WeatherService.shared
    @ObservedObject private var dynFx = DynamicFxService.shared
    @ObservedObject private var petBehavior = PetBehaviorService.shared
    @ObservedObject private var cruise = CruiseService.shared
    @ObservedObject private var trips = TripHistoryService.shared

    @State private var ambient: Color = Color(red: 1.0, green: 0.42, blue: 0.20)
    @State private var showClockTick = false
    private let clockTimer = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    var body: some View {
        GeometryReader { geo in
            let W = geo.size.width
            let H = geo.size.height
            let base = min(W, H * 1.7)          // 横屏以高为基准，竖屏收敛到宽
            let discR = base * 0.295            // 音乐盘半径
            let topY = H * 0.075                 // 顶部时间基线
            let botH = H * 0.105                 // 底部状态条高

            ZStack {
                // ===== 顶部：时间（居中）+ 环境温度（右上）+ GPS（左上）=====
                topBar(W: W, H: H, base: base, y: topY)
                    .allowsHitTesting(false)

                // ===== 左侧简洁速度卡 =====
                speedCard(W: W, H: H, base: base)
                    .allowsHitTesting(false)

                // ===== 中间蓝色导航箭头（透在地图上）=====
                LocalHeadingPuck(heading: loc.heading, size: base * 0.10)
                    .position(x: W * 0.505, y: H * 0.505)
                    .shadow(color: .black.opacity(0.45), radius: 5, y: 2)
                    .allowsHitTesting(false)

                // ===== 右侧氛围环音乐盘 =====
                musicDisc(W: W, H: H, radius: discR)
                    .allowsHitTesting(false)

                // ===== 底部黑色状态栏 =====
                bottomBar(W: W, H: H, height: botH)
                    .allowsHitTesting(false)

                // ===== 屏幕左右边缘警告灯 =====
                edgeWarnings(W: W, H: H)
                    .allowsHitTesting(false)

                // ===== 卡通宠物（可拖动，其余层穿透）=====
                petView(W: W, H: H, base: base)
            }
            .coordinateSpace(name: "carSpace")
            .onAppear {
                syncPet()
                refreshAmbient()
            }
            .onReceive(nowPlaying.$artwork) { _ in refreshAmbient() }
            .onReceive(clockTimer) { _ in showClockTick.toggle() }
            .onChange(of: settings.skinVersion) { _ in syncPet() }
            .onReceive(dynFx.$speedIntensity) { _ in petBehavior.update(speed: loc.speedKmh) }
        }
    }

    // MARK: - 顶部状态条

    private func topBar(W: CGFloat, H: CGFloat, base: CGFloat, y: CGFloat) -> some View {
        ZStack {
            // 左上：GPS 就绪
            HStack(spacing: 4) {
                Image(systemName: "location.fill")
                Text("GPS")
            }
            .font(.system(size: max(9, base * 0.030), weight: .semibold))
            .foregroundColor(.white.opacity(0.92))
            .shadow(color: .black.opacity(0.8), radius: 3, y: 1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, W * 0.03)

            // 居中：时间
            Text(Self.timeText())
                .font(.system(size: max(16, base * 0.078), weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.85), radius: 4, y: 1)

            // 右上：环境温度
            HStack(spacing: 3) {
                Image(systemName: "thermometer")
                Text(tempText)
            }
            .font(.system(size: max(10, base * 0.038), weight: .semibold))
            .foregroundColor(.white.opacity(0.95))
            .shadow(color: .black.opacity(0.8), radius: 3, y: 1)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, W * 0.03)
        }
        .frame(width: W, height: base * 0.12)
        .position(x: W * 0.5, y: y)
    }

    // MARK: - 左侧简洁速度卡

    private func speedCard(W: CGFloat, H: CGFloat, base: CGFloat) -> some View {
        let cx = W * 0.115
        let cy = H * 0.455
        let spd = settings.unit.value(fromKmh: loc.speedKmh)
        let rpm = Self.rpmText(speedKmh: loc.speedKmh)
        let limit = cruise.speedLimit
        return ZStack(alignment: .top) {
            // 半透明白色磨砂卡片，浮在地图上
            VStack(spacing: base * 0.012) {
                // 顶部圆角方框图标（辅助驾驶/车道图标）
                ZStack {
                    RoundedRectangle(cornerRadius: base * 0.022, style: .continuous)
                        .stroke(Color(red: 0.30, green: 0.34, blue: 0.40).opacity(0.75),
                                lineWidth: max(1.5, base * 0.006))
                    Image(systemName: "car.fill")
                        .font(.system(size: base * 0.035, weight: .semibold))
                        .foregroundColor(Color(red: 0.25, green: 0.29, blue: 0.35))
                }
                .frame(width: base * 0.085, height: base * 0.070)

                // 车速大数字（细体深灰）
                Text(String(format: "%d", Int(spd.rounded())))
                    .font(.system(size: base * 0.155, weight: .regular, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(Color(red: 0.12, green: 0.14, blue: 0.17))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Text(settings.unit.short)
                    .font(.system(size: base * 0.040, weight: .medium))
                    .foregroundColor(Color(red: 0.36, green: 0.40, blue: 0.46))

                Rectangle()
                    .fill(Color(red: 0.55, green: 0.60, blue: 0.66).opacity(0.55))
                    .frame(width: base * 0.11, height: 0.8)

                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(rpm)
                        .font(.system(size: base * 0.055, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    Text("rpm×1000")
                        .font(.system(size: base * 0.026, weight: .medium))
                }
                .foregroundColor(Color(red: 0.30, green: 0.34, blue: 0.40))
            }
            .padding(.vertical, base * 0.02)
            .padding(.horizontal, base * 0.025)
            .background(
                RoundedRectangle(cornerRadius: base * 0.05, style: .continuous)
                    .fill(Color.white.opacity(0.55))
            )
            .overlay(
                RoundedRectangle(cornerRadius: base * 0.05, style: .continuous)
                    .stroke(Color.white.opacity(0.65), lineWidth: 0.8)
            )
            .shadow(color: .black.opacity(0.10), radius: 8, y: 3)

            // 左上角红色限速圈
            if let l = limit, l > 0 {
                ZStack {
                    Circle().stroke(Color(red: 0.86, green: 0.20, blue: 0.22), lineWidth: max(2, base * 0.007))
                    Text("\(l)")
                        .font(.system(size: base * 0.032, weight: .bold, design: .rounded))
                        .foregroundColor(Color(red: 0.86, green: 0.20, blue: 0.22))
                }
                .frame(width: base * 0.075, height: base * 0.075)
                .background(Circle().fill(Color.white.opacity(0.8)))
                .offset(x: -base * 0.085, y: -base * 0.055)
            }
        }
        .position(x: cx, y: cy)
    }

    // MARK: - 右侧氛围环音乐盘

    private func musicDisc(W: CGFloat, H: CGFloat, radius: CGFloat) -> some View {
        let cx = W * 0.855
        let cy = H * 0.455
        let playing = nowPlaying.available && nowPlaying.playing
        return ZStack {
            // 外圈氛围光环
            Circle()
                .stroke(
                    AngularGradient(gradient: Gradient(colors: [
                        ambient,
                        ambient.opacity(0.25),
                        Color(red: 0.20, green: 0.48, blue: 0.95),
                        ambient
                    ]), center: .center),
                    lineWidth: max(3, radius * 0.075)
                )
                .frame(width: radius * 2.14, height: radius * 2.14)
                .shadow(color: ambient.opacity(playing ? 0.85 : 0.4), radius: 14)

            // 黑色盘体
            Circle()
                .fill(
                    RadialGradient(gradient: Gradient(colors: [
                        Color(white: 0.16), Color(white: 0.05)
                    ]), center: .center, startRadius: radius * 0.2, endRadius: radius)
                )
                .frame(width: radius * 2, height: radius * 2)
                .overlay(Circle().stroke(Color.white.opacity(0.10), lineWidth: 1))

            // 方形专辑封面（圆角）
            ZStack {
                if let art = nowPlaying.artwork {
                    Image(uiImage: art)
                        .resizable()
                        .scaledToFill()
                } else {
                    placeholderCover
                }
            }
            .frame(width: radius * 0.98, height: radius * 0.98)
            .clipShape(RoundedRectangle(cornerRadius: radius * 0.07, style: .continuous))
            .shadow(color: .black.opacity(0.5), radius: 6, y: 2)

            // 歌名（封面下方，盘内底部）
            if nowPlaying.available && !nowPlaying.title.isEmpty {
                Text(nowPlaying.title)
                    .font(.system(size: max(8, radius * 0.075), weight: .medium))
                    .foregroundColor(.white.opacity(0.72))
                    .lineLimit(1)
                    .frame(width: radius * 1.3)
                    .offset(y: radius * 0.79)
            }
        }
        .position(x: cx, y: cy)
    }

    /// 无封面时的黑白山水占位（参考图封面风格）
    private var placeholderCover: some View {
        GeometryReader { g in
            let w = g.size.width
            let h = g.size.height
            ZStack {
                LinearGradient(gradient: Gradient(colors: [
                    Color(white: 0.92), Color(white: 0.72)
                ]), startPoint: .top, endPoint: .bottom)
                // 远山（按实际画布尺寸绘制，避免归一化缩放失真）
                Path { p in
                    p.move(to: CGPoint(x: 0, y: h))
                    p.addLine(to: CGPoint(x: w * 0.30, y: h * 0.45))
                    p.addLine(to: CGPoint(x: w * 0.58, y: h * 0.80))
                    p.addLine(to: CGPoint(x: w * 0.82, y: h * 0.52))
                    p.addLine(to: CGPoint(x: w, y: h * 0.74))
                    p.addLine(to: CGPoint(x: w, y: h))
                    p.closeSubpath()
                }
                .fill(Color(white: 0.34).opacity(0.55))
                // 月亮
                Circle()
                    .fill(Color(white: 0.97).opacity(0.85))
                    .frame(width: w * 0.20, height: w * 0.20)
                    .position(x: w * 0.72, y: h * 0.28)
            }
        }
    }

    // MARK: - 底部黑色状态栏

    private func bottomBar(W: CGFloat, H: CGFloat, height: CGFloat) -> some View {
        HStack(spacing: 0) {
            // 水温 C—H
            HStack(spacing: 3) {
                Text("C").font(.system(size: max(7, height * 0.16))).foregroundColor(.white.opacity(0.7))
                Capsule().fill(LinearGradient(gradient: Gradient(colors: [.blue, .gray, .red]),
                                              startPoint: .leading, endPoint: .trailing))
                    .frame(width: W * 0.05, height: max(2, height * 0.055))
                Text("H").font(.system(size: max(7, height * 0.16))).foregroundColor(.white.opacity(0.7))
            }

            Spacer(minLength: 4)

            // 总里程
            Text(String(format: "%.0f km", totalKm))
                .font(.system(size: max(10, height * 0.26), weight: .medium))
                .monospacedDigit()
                .foregroundColor(.white.opacity(0.92))

            Spacer(minLength: 4)

            // 挡位
            Text(gearText)
                .font(.system(size: max(16, height * 0.46), weight: .semibold, design: .rounded))
                .foregroundColor(speedKmh >= 1 ? .green : .white)

            Spacer(minLength: 4)

            // 警告三角
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: max(9, height * 0.22)))
                .foregroundColor(.red)

            Spacer(minLength: 4)

            // 自动驻车
            Text("A").font(.system(size: max(10, height * 0.26), weight: .bold)).foregroundColor(.white.opacity(0.9))

            Spacer(minLength: 4)

            // 油量 E—F
            HStack(spacing: 3) {
                Text("E").font(.system(size: max(7, height * 0.16))).foregroundColor(.white.opacity(0.7))
                Capsule().fill(Color.white.opacity(0.6))
                    .frame(width: W * 0.045, height: max(2, height * 0.055))
                Text("F").font(.system(size: max(7, height * 0.16))).foregroundColor(.white.opacity(0.7))
                Image(systemName: "drop.fill")
                    .font(.system(size: max(9, height * 0.2)))
                    .foregroundColor(.white.opacity(0.8))
            }

            Spacer(minLength: 4)

            // 四驱
            Text("2H").font(.system(size: max(10, height * 0.25), weight: .bold)).foregroundColor(.green)
        }
        .padding(.horizontal, W * 0.03)
        .frame(width: W, height: height)
        .background(Color.black.opacity(0.92))
        .position(x: W * 0.5, y: H - height * 0.5)
    }

    // MARK: - 屏幕边缘警告灯（屏外实拍里的红/绿指示）

    private func edgeWarnings(W: CGFloat, H: CGFloat) -> some View {
        ZStack {
            // 左侧：车门/故障红灯
            VStack(spacing: H * 0.03) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: max(9, W * 0.011)))
                    .foregroundColor(.red)
                    .shadow(color: .red.opacity(0.6), radius: 5)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, W * 0.006)

            // 右侧：故障红灯 + 绿 2H
            VStack(spacing: H * 0.03) {
                Image(systemName: "exclamationmark.octagon.fill")
                    .font(.system(size: max(9, W * 0.011)))
                    .foregroundColor(.red)
                    .shadow(color: .red.opacity(0.6), radius: 5)
                Text("2H").font(.system(size: max(8, W * 0.011), weight: .bold)).foregroundColor(.green)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, W * 0.006)
        }
    }

    // MARK: - 卡通宠物（可拖动）

    private func petView(W: CGFloat, H: CGFloat, base: CGFloat) -> some View {
        Group {
            if let style = petStyle {
                let size = base * 0.135
                let px = petBehavior.hasCustomPos
                    ? W * CGFloat(petBehavior.displayPosX ?? 0.34)
                    : W * 0.34
                let py = petBehavior.hasCustomPos
                    ? H * CGFloat(petBehavior.displayPosY ?? 0.66)
                    : H * 0.66
                PetFaceView(fx: dynFx,
                            behavior: petBehavior,
                            speed: loc.speedKmh,
                            size: size,
                            accent: petAccent,
                            style: style,
                            showStats: settings.petStatsEffective,
                            showBubbles: settings.petBubblesEffective)
                    .position(x: px, y: py)
                    .gesture(
                        DragGesture(coordinateSpace: .named("carSpace"))
                            .onChanged { g in
                                petBehavior.moveTo(
                                    nx: Double(max(0.06, min(0.94, g.location.x / max(1, W)))),
                                    ny: Double(max(0.16, min(0.86, g.location.y / max(1, H)))))
                            }
                    )
            }
        }
    }

    // MARK: - 宠物配置解析（与 SpeedometerView 一致）

    private var petStyle: String? {
        let s = CustomSkinManager.shared.skin?.petFace ?? ""
        if s == "0" || s == "off" || s == "false" { return nil }
        if !s.isEmpty { return (s == "1" || s == "true") ? "robot" : s }
        return settings.petFaceEnabled ? settings.petFaceStyle : nil
    }

    private var petAccent: Color? {
        let hex = settings.petColorEffective.isEmpty
            ? (CustomSkinManager.shared.skin?.accent ?? "")
            : settings.petColorEffective
        guard !hex.isEmpty else { return nil }
        return Self.color(hex: hex)
    }

    private func syncPet() {
        petBehavior.configure(
            skinAuto: CustomSkinManager.shared.skin?.petAuto ?? "",
            skinStats: CustomSkinManager.shared.skin?.petStats ?? "",
            skinBubbles: CustomSkinManager.shared.skin?.petBubbles ?? "",
            appAuto: settings.petAutoEnabled,
            appStats: settings.petStatsEnabled,
            appBubbles: settings.petBubblesEnabled,
            lines: settings.petLinesEffective
        )
        petBehavior.update(speed: loc.speedKmh)
    }

    private static func color(hex: String) -> Color? {
        var h = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if h.hasPrefix("#") { h.removeFirst() }
        guard h.count == 6, let v = UInt32(h, radix: 16) else { return nil }
        return Color(red: Double((v >> 16) & 0xff) / 255,
                     green: Double((v >> 8) & 0xff) / 255,
                     blue: Double(v & 0xff) / 255)
    }

    // MARK: - 数据辅助

    private var speedKmh: Double { loc.speedKmh }
    private var totalKm: Double { max(0, trips.totalKm()) }
    private var tempText: String {
        if let t = weather.temperature { return "\(t)°C" }
        return "--°C"
    }
    private var gearText: String {
        if speedKmh < 1 { return "P" }
        if speedKmh < 20 { return "D1" }
        if speedKmh < 40 { return "D2" }
        if speedKmh < 70 { return "D3" }
        return "D"
    }
    private static func rpmText(speedKmh: Double) -> String {
        let r = 0.8 + min(6.2, max(0, speedKmh) / 22)
        return String(format: "%.1f", r)
    }
    private static func timeText() -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: Date())
    }

    // MARK: - 封面取色

    private func refreshAmbient() {
        guard let img = nowPlaying.artwork else { return }
        if let c = Self.averageColor(img) {
            withAnimation(.easeInOut(duration: 0.5)) { ambient = c }
        }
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
        func lift(_ v: CGFloat) -> CGFloat { min(1, v * 1.05 + 0.18) }
        return Color(red: lift(r), green: lift(g), blue: lift(b))
    }
}
