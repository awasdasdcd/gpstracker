//
//  AppleCarDashboardView.swift
//  GPSTracker
//
//  【v2.18.34】苹果车机风·全面复刻视图（纯视觉层，不碰测速/静止判定）。
//  参考坦克车机实拍：胶囊超宽屏 / 左侧简洁速度卡 / 中间大面积浅色苹果地图 /
//  右侧氛围环音乐播放器 / 顶部时间温度 / 底部黑色状态栏 / 屏幕边缘警告灯 / 卡通宠物。
//  地图由 RootView 的 MapSurface 铺在底层，本视图透明浮在其上：
//   - 卡片/播放器/方向钮各自控制命中，地图中间大片区域触摸透传给高德底图。
//   - 几何基准随屏幕短边自适应并封顶，横竖屏/不同分辨率都不变形、不挤占地图。
//  v2.18.34 优化：① 地图随屏幕自适应 ② 音乐播放器可交互 ③ 方向按钮可点击回中。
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
    /// 【v2.18.34】地图控制：方向按钮点击回中
    @ObservedObject private var mapCtl = MapController.shared

    @State private var ambient: Color = Color(red: 1.0, green: 0.42, blue: 0.20)
    @State private var showClockTick = false
    /// 【v2.18.34】方向按钮点击脉冲
    @State private var puckPulse = false
    private let clockTimer = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    var body: some View {
        GeometryReader { geo in
            let W = geo.size.width
            let H = geo.size.height
            // 【v2.18.34】自适应基准：横屏以短边(高)为基准、竖屏以短边(宽)为基准，
            // 封顶 620 防止大屏/平板元素过大挤占地图。所有元素尺寸随 base 线性缩放。
            let shortSide = min(W, H)
            let base = min(shortSide, 620)
            let discR = base * 0.255              // 音乐盘半径（较上一版收小，地图更通透）
            let topY = base * 0.072                // 顶部时间基线
            let botH = base * 0.105                 // 底部状态条高

            // 地图可视区中心（左右卡片之间）：方向按钮落这里，随屏幕动态计算
            let leftEdge = W * 0.098 + base * 0.135
            let rightEdge = W - discR * 1.18
            let puckX = (leftEdge + rightEdge) * 0.5
            let puckY = (H - botH) * 0.475

            ZStack {
                // ===== 顶部：时间（居中）+ 环境温度（右上）+ GPS（左上）=====
                topBar(W: W, base: base, y: topY)
                    .allowsHitTesting(false)

                // ===== 左侧简洁速度卡 =====
                speedCard(W: W, H: H, base: base)
                    .allowsHitTesting(false)

                // ===== 中间地图方向按钮（苹果地图风格·可点击回中）=====
                directionButton(x: puckX, y: puckY, size: base * 0.115)
                    .allowsHitTesting(true)

                // ===== 右侧氛围环音乐播放器（可交互）=====
                musicPlayer(W: W, H: H, radius: discR)
                    .allowsHitTesting(true)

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

    private func topBar(W: CGFloat, base: CGFloat, y: CGFloat) -> some View {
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
                .font(.system(size: max(16, base * 0.075), weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.85), radius: 4, y: 1)

            // 右上：环境温度
            HStack(spacing: 3) {
                Image(systemName: "thermometer")
                Text(tempText)
            }
            .font(.system(size: max(10, base * 0.036), weight: .semibold))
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
        let cx = W * 0.098
        let cy = (H - base * 0.105) * 0.47
        let spd = settings.unit.value(fromKmh: loc.speedKmh)
        let rpm = Self.rpmText(speedKmh: loc.speedKmh)
        let limit = cruise.speedLimit
        return ZStack(alignment: .top) {
            VStack(spacing: base * 0.012) {
                // 顶部圆角方框图标
                ZStack {
                    RoundedRectangle(cornerRadius: base * 0.022, style: .continuous)
                        .stroke(Color(red: 0.30, green: 0.34, blue: 0.40).opacity(0.75),
                                lineWidth: max(1.5, base * 0.006))
                    Image(systemName: "car.fill")
                        .font(.system(size: base * 0.033, weight: .semibold))
                        .foregroundColor(Color(red: 0.25, green: 0.29, blue: 0.35))
                }
                .frame(width: base * 0.080, height: base * 0.065)

                // 车速大数字（细体深灰）
                Text(String(format: "%d", Int(spd.rounded())))
                    .font(.system(size: base * 0.145, weight: .regular, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(Color(red: 0.12, green: 0.14, blue: 0.17))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Text(settings.unit.short)
                    .font(.system(size: base * 0.038, weight: .medium))
                    .foregroundColor(Color(red: 0.36, green: 0.40, blue: 0.46))

                Rectangle()
                    .fill(Color(red: 0.55, green: 0.60, blue: 0.66).opacity(0.55))
                    .frame(width: base * 0.105, height: 0.8)

                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(rpm)
                        .font(.system(size: base * 0.052, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    Text("rpm×1000")
                        .font(.system(size: base * 0.025, weight: .medium))
                }
                .foregroundColor(Color(red: 0.30, green: 0.34, blue: 0.40))
            }
            .padding(.vertical, base * 0.02)
            .padding(.horizontal, base * 0.024)
            .background(
                RoundedRectangle(cornerRadius: base * 0.05, style: .continuous)
                    .fill(Color.white.opacity(0.62))
            )
            .overlay(
                RoundedRectangle(cornerRadius: base * 0.05, style: .continuous)
                    .stroke(Color.white.opacity(0.7), lineWidth: 0.8)
            )
            .shadow(color: .black.opacity(0.10), radius: 8, y: 3)

            // 左上角红色限速圈
            if let l = limit, l > 0 {
                ZStack {
                    Circle().stroke(Color(red: 0.86, green: 0.20, blue: 0.22), lineWidth: max(2, base * 0.007))
                    Text("\(l)")
                        .font(.system(size: base * 0.030, weight: .bold, design: .rounded))
                        .foregroundColor(Color(red: 0.86, green: 0.20, blue: 0.22))
                }
                .frame(width: base * 0.072, height: base * 0.072)
                .background(Circle().fill(Color.white.opacity(0.85)))
                .offset(x: -base * 0.082, y: -base * 0.052)
            }
        }
        .position(x: cx, y: cy)
    }

    // MARK: - 中间地图方向按钮（苹果地图风格·可点击回中）

    /// 白底玻璃圆 + 蓝色导航箭头（随 heading 旋转）+ 方位读数。
    /// 点击调用 MapController.recenter() 让底图回到本车位置，并有一次脉冲反馈。
    private func directionButton(x: CGFloat, y: CGFloat, size: CGFloat) -> some View {
        let angle = Self.normAngle(loc.heading)
        let arrow = Self.cardinal(loc.heading)
        return VStack(spacing: size * 0.10) {
            Button {
                mapCtl.recenter()
                withAnimation(.easeOut(duration: 0.32)) { puckPulse = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.36) {
                    withAnimation(.easeInOut(duration: 0.25)) { puckPulse = false }
                }
            } label: {
                ZStack {
                    // 外脉冲圈
                    Circle()
                        .stroke(Color(red: 0.13, green: 0.52, blue: 0.95).opacity(puckPulse ? 0.55 : 0.0),
                                lineWidth: max(1.5, size * 0.03))
                        .frame(width: size * (puckPulse ? 1.5 : 1.0),
                               height: size * (puckPulse ? 1.5 : 1.0))
                    // 白色毛玻璃底盘
                    Circle()
                        .fill(.ultraThinMaterial)
                        .frame(width: size, height: size)
                    Circle()
                        .stroke(Color.white.opacity(0.85), lineWidth: max(1, size * 0.018))
                        .frame(width: size, height: size)
                    // 蓝色导航箭头（随车头转）
                    ArrowShape()
                        .fill(LinearGradient(colors: [Color(red: 0.32, green: 0.72, blue: 1.0),
                                                      Color(red: 0.08, green: 0.40, blue: 0.92)],
                                             startPoint: .top, endPoint: .bottom))
                        .frame(width: size * 0.44, height: size * 0.52)
                        .rotationEffect(.degrees(angle))
                        .shadow(color: .black.opacity(0.25), radius: 2)
                }
                .frame(width: size, height: size)
                .shadow(color: .black.opacity(0.35), radius: 8, y: 3)
                .scaleEffect(puckPulse ? 0.92 : 1.0)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)

            // 方位读数胶囊
            Text("\(Int(angle.rounded()))° \(arrow)")
                .font(.system(size: max(8, size * 0.17), weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(.white)
                .padding(.horizontal, size * 0.16)
                .padding(.vertical, size * 0.05)
                .background(Capsule().fill(Color.black.opacity(0.45)))
                .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
        }
        .position(x: x, y: y)
        .accessibilityLabel("地图回中，当前朝向 \(Int(angle)) 度 \(arrow)")
    }

    // MARK: - 右侧氛围环音乐播放器（可交互）

    /// 圆形氛围环 + 圆角方形封面（可点击播放/暂停）+ 歌名歌手 + 进度条 + 播放控制。
    private func musicPlayer(W: CGFloat, H: CGFloat, radius: CGFloat) -> some View {
        let cx = W - radius * 1.16
        let cy = (H - radius * 0.105) * 0.47
        let playing = nowPlaying.available && nowPlaying.playing
        let prog = nowPlaying.duration > 0
            ? max(0, min(1, nowPlaying.elapsed / nowPlaying.duration)) : 0
        let ctlSize = radius * 0.30

        return VStack(spacing: radius * 0.10) {
            // 氛围环 + 封面
            ZStack {
                // 外圈氛围光环
                Circle()
                    .stroke(
                        AngularGradient(gradient: Gradient(colors: [
                            ambient, ambient.opacity(0.25),
                            Color(red: 0.20, green: 0.48, blue: 0.95), ambient
                        ]), center: .center),
                        lineWidth: max(3, radius * 0.075)
                    )
                    .frame(width: radius * 2.02, height: radius * 2.02)
                    .shadow(color: ambient.opacity(playing ? 0.85 : 0.4), radius: 14)

                // 黑色盘体
                Circle()
                    .fill(RadialGradient(gradient: Gradient(colors: [
                        Color(white: 0.16), Color(white: 0.05)
                    ]), center: .center, startRadius: radius * 0.2, endRadius: radius))
                    .frame(width: radius * 1.82, height: radius * 1.82)
                    .overlay(Circle().stroke(Color.white.opacity(0.10), lineWidth: 1))

                // 方形专辑封面（圆角），点击播放/暂停
                Button {
                    nowPlaying.playPause()
                } label: {
                    ZStack {
                        if let art = nowPlaying.artwork {
                            Image(uiImage: art).resizable().scaledToFill()
                        } else {
                            placeholderCover
                        }
                        // 播放状态角标
                        if nowPlaying.available {
                            Image(systemName: playing ? "pause.fill" : "play.fill")
                                .font(.system(size: radius * 0.20, weight: .bold))
                                .foregroundColor(.white)
                                .shadow(color: .black.opacity(0.7), radius: 4)
                                .opacity(playing ? 0 : 0.9)
                        }
                    }
                    .frame(width: radius * 0.96, height: radius * 0.96)
                    .clipShape(RoundedRectangle(cornerRadius: radius * 0.07, style: .continuous))
                    .shadow(color: .black.opacity(0.5), radius: 6, y: 2)
                    .contentShape(RoundedRectangle(cornerRadius: radius * 0.07, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .frame(width: radius * 2.05, height: radius * 2.05)

            // 歌名 + 歌手
            VStack(spacing: radius * 0.03) {
                Text(nowPlaying.available && !nowPlaying.title.isEmpty ? nowPlaying.title : "暂无播放")
                    .font(.system(size: max(9, radius * 0.13), weight: .semibold))
                    .foregroundColor(.white.opacity(0.92))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                if nowPlaying.available && !nowPlaying.artist.isEmpty {
                    Text(nowPlaying.artist)
                        .font(.system(size: max(8, radius * 0.105), weight: .medium))
                        .foregroundColor(.white.opacity(0.6))
                        .lineLimit(1)
                }
            }
            .frame(width: radius * 1.9)

            // 进度条
            VStack(spacing: radius * 0.03) {
                GeometryReader { pg in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.22))
                        Capsule().fill(ambient)
                            .frame(width: pg.size.width * CGFloat(prog))
                    }
                    .frame(height: max(2.5, radius * 0.035))
                }
                .frame(height: max(2.5, radius * 0.035))
                HStack {
                    Text(Self.timeStr(nowPlaying.elapsed))
                    Spacer()
                    Text(Self.timeStr(nowPlaying.duration))
                }
                .font(.system(size: max(7, radius * 0.085), weight: .medium))
                .monospacedDigit()
                .foregroundColor(.white.opacity(0.55))
            }
            .frame(width: radius * 1.9)

            // 播放控制：上一首 / 播放暂停 / 下一首
            HStack(spacing: radius * 0.22) {
                Button { nowPlaying.previous() } label: {
                    Image(systemName: "backward.fill")
                        .font(.system(size: ctlSize * 0.42, weight: .bold))
                        .foregroundColor(.white.opacity(0.85))
                }
                .buttonStyle(.plain)

                Button { nowPlaying.playPause() } label: {
                    ZStack {
                        Circle().fill(ambient.opacity(0.95))
                        Image(systemName: playing ? "pause.fill" : "play.fill")
                            .font(.system(size: ctlSize * 0.40, weight: .bold))
                            .foregroundColor(.black.opacity(0.85))
                    }
                    .frame(width: ctlSize, height: ctlSize)
                    .shadow(color: ambient.opacity(0.55), radius: 7)
                }
                .buttonStyle(.plain)

                Button { nowPlaying.next() } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: ctlSize * 0.42, weight: .bold))
                        .foregroundColor(.white.opacity(0.85))
                }
                .buttonStyle(.plain)
            }
            .frame(width: radius * 1.9)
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
            HStack(spacing: 3) {
                Text("C").font(.system(size: max(7, height * 0.16))).foregroundColor(.white.opacity(0.7))
                Capsule().fill(LinearGradient(gradient: Gradient(colors: [.blue, .gray, .red]),
                                              startPoint: .leading, endPoint: .trailing))
                    .frame(width: W * 0.05, height: max(2, height * 0.055))
                Text("H").font(.system(size: max(7, height * 0.16))).foregroundColor(.white.opacity(0.7))
            }
            Spacer(minLength: 4)
            Text(String(format: "%.0f km", totalKm))
                .font(.system(size: max(10, height * 0.26), weight: .medium))
                .monospacedDigit()
                .foregroundColor(.white.opacity(0.92))
            Spacer(minLength: 4)
            Text(gearText)
                .font(.system(size: max(16, height * 0.46), weight: .semibold, design: .rounded))
                .foregroundColor(speedKmh >= 1 ? .green : .white)
            Spacer(minLength: 4)
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: max(9, height * 0.22)))
                .foregroundColor(.red)
            Spacer(minLength: 4)
            Text("A").font(.system(size: max(10, height * 0.26), weight: .bold)).foregroundColor(.white.opacity(0.9))
            Spacer(minLength: 4)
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
            Text("2H").font(.system(size: max(10, height * 0.25), weight: .bold)).foregroundColor(.green)
        }
        .padding(.horizontal, W * 0.03)
        .frame(width: W, height: height)
        .background(Color.black.opacity(0.92))
        .position(x: W * 0.5, y: H - height * 0.5)
    }

    // MARK: - 屏幕边缘警告灯

    private func edgeWarnings(W: CGFloat, H: CGFloat) -> some View {
        ZStack {
            VStack(spacing: H * 0.03) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: max(9, W * 0.011)))
                    .foregroundColor(.red)
                    .shadow(color: .red.opacity(0.6), radius: 5)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, W * 0.006)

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
                let size = base * 0.13
                let px = petBehavior.hasCustomPos
                    ? W * CGFloat(petBehavior.displayPosX ?? 0.31)
                    : W * 0.31
                let py = petBehavior.hasCustomPos
                    ? H * CGFloat(petBehavior.displayPosY ?? 0.70)
                    : H * 0.70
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
    private static func timeStr(_ t: TimeInterval) -> String {
        guard t.isFinite, t > 0 else { return "0:00" }
        let total = Int(t)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
    /// 角度归一到 [0,360)
    private static func normAngle(_ h: Double) -> Double {
        guard h.isFinite else { return 0 }
        var v = h.truncatingRemainder(dividingBy: 360)
        if v < 0 { v += 360 }
        return v
    }
    private static func cardinal(_ h: Double) -> String {
        let names = ["北", "东北", "东", "东南", "南", "西南", "西", "西北"]
        let v = normAngle(h)
        return names[Int((v / 45).rounded()) % 8]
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

/// 导航箭头形状（尖端朝上，尾部内凹）——方向按钮用
private struct ArrowShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width, h = rect.height
        p.move(to: CGPoint(x: w * 0.5, y: 0))
        p.addLine(to: CGPoint(x: w, y: h))
        p.addLine(to: CGPoint(x: w * 0.5, y: h * 0.72))
        p.addLine(to: CGPoint(x: 0, y: h))
        p.closeSubpath()
        return p
    }
}
