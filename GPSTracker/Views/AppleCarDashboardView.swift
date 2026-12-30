//
//  AppleCarDashboardView.swift
//  GPSTracker
//
//  【v2.18.35】苹果车机风·全面复刻视图（纯视觉层，不碰测速/静止判定）。
//  参考坦克车机实拍：胶囊超宽屏 / 左侧简洁速度卡 / 中间大面积浅色苹果地图 /
//  原生音乐盘 / 顶部时间温度 / 底部黑色状态栏 / 屏幕边缘警告灯。
//  地图由 RootView 的 MapSurface 铺在底层，本视图透明浮在其上。
//
//  v2.18.35 改动（按用户反馈）：
//   ① 音乐盘：换回 App 原生 MusicDialView，支持拖拽 + 双指缩放 + 位置/缩放记忆。
//   ② 地图指向：换回原生 LocalHeadingPuck（随 heading 转），点击回中。
//   ③ 顶部时间：毛玻璃胶囊底衬 + 加大细体字，浅色地图上也清晰。
//   ④ 左侧速度卡：支持拖拽 + 位置记忆。
//   ⑤ 删除宠物：彻底移除宠物渲染与相关服务引用。
//

import SwiftUI
import UIKit

struct AppleCarDashboardView: View {
    @EnvironmentObject var loc: LocationService
    @EnvironmentObject var stats: MotionStats
    @EnvironmentObject var settings: AppSettings

    @ObservedObject private var battery = BatteryMonitor.shared
    @ObservedObject private var weather = WeatherService.shared
    @ObservedObject private var cruise = CruiseService.shared
    /// 地图控制：方向按钮点击回中
    @ObservedObject private var mapCtl = MapController.shared
    /// 【v2.18.43】六时段山水天空主题
    @ObservedObject private var sky = SkyThemeService.shared

    @State private var showClockTick = false
    private let clockTimer = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    /// 【v2.18.40】超速警告灯闪烁节拍
    @State private var alertBlink = false
    private let alertTimer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    /// 方向按钮点击脉冲
    @State private var puckPulse = false

    /// 【v2.18.56】速度数字滞回稳定值：只在真正越过 ±0.55km/h 时翻转整数，
    /// 消除 59↔60 临界抖动，不影响底层精确速度/统计/超速判定。
    @State private var stableSpeedInt: Int = 0

    /// 【v2.18.44】俯角控件：空闲自动淡出，触摸唤回，避免长期遮挡地图
    @State private var tiltOpacity: Double = 1.0
    @State private var tiltFadeWork: DispatchWorkItem?

    // MARK: 可拖动/缩放的布局状态（归一化坐标，-1 = 用默认位置）
    @State private var musicPX: Double = -1
    @State private var musicPY: Double = -1
    @State private var musicScale: CGFloat = 1.0
    @State private var magBase: CGFloat = 1.0
    @State private var speedPX: Double = -1
    @State private var speedPY: Double = -1
    @State private var speedScale: CGFloat = 1.0
    @State private var speedMagBase: CGFloat = 1.0

    // UserDefaults 键
    private let kMusicX = "carv2.music.x"
    private let kMusicY = "carv2.music.y"
    private let kMusicS = "carv2.music.scale"
    private let kSpeedX = "carv2.speed.x"
    private let kSpeedY = "carv2.speed.y"
    private let kSpeedS = "carv2.speed.scale"

    var body: some View {
        GeometryReader { geo in
            let W = geo.size.width
            let H = geo.size.height
            // 自适应基准：横屏以短边(高)为基准、竖屏以短边(宽)为基准，封顶 620。
            let shortSide = min(W, H)
            let base = min(shortSide, 620)
            let discR = base * 0.255              // 音乐盘半径
            let topY = base * 0.075                // 顶部时间基线
            let botH = base * 0.105                 // 底部状态条高

            // 默认锚点
            let defMusicX = W - discR * 1.16
            let defMusicY = (H - discR * 0.105) * 0.47
            let defSpeedX = W * 0.098
            let defSpeedY = (H - base * 0.105) * 0.47

            // 实际位置（用户自定义优先）
            let mcx = musicPX >= 0 ? W * CGFloat(musicPX) : defMusicX
            let mcy = musicPY >= 0 ? H * CGFloat(musicPY) : defMusicY
            let scx = speedPX >= 0 ? W * CGFloat(speedPX) : defSpeedX
            let scy = speedPY >= 0 ? H * CGFloat(speedPY) : defSpeedY

            // 【v2.18.38】方向车标高德蓝点共用同一锚点，严格重合（此前一个按像素算、一个用高德默认锚点，分成两个标记）
            let puckAnchor = CarPuckAnchor.point(width: W, height: H)
            let puckX = puckAnchor.x * W
            let puckY = puckAnchor.y * H
            // 【v2.18.40】真实告警状态：超速（巡航限速）与 GPS 信号弱
            let overSpeed = cruise.isOverSpeed
            let gpsWeak: Bool = loc.signalLevel == .weak || loc.signalLevel == .none || loc.signalLevel == .denied

            ZStack {
                // ===== 【v2.18.45】六时段山水天空叠加层（强度档位内部读取，默认淡雅不挡地图）=====
                if settings.skyThemeEnabled {
                    SkyThemeOverlay(topInset: 0)
                }

                // ===== 顶部：时间（居中）+ 环境温度（右上）+ GPS（左上）=====
                topBar(W: W, base: base, y: topY)
                    .allowsHitTesting(false)

                // ===== 左侧简洁速度卡（可拖拽 + 双指缩放）=====
                speedCard(base: base, limit: cruise.effectiveSpeedLimit, overSpeed: overSpeed, displayInt: stableSpeedInt)
                    .scaleEffect(speedScale)
                    .position(x: scx, y: scy)
                    .simultaneousGesture(
                        DragGesture(coordinateSpace: .named("carSpace"))
                            .onChanged { g in
                                speedPX = Double(max(0.07, min(0.93, g.location.x / W)))
                                speedPY = Double(max(0.14, min(0.86, g.location.y / H)))
                            }
                            .onEnded { _ in saveSpeedPos() }
                    )
                    .simultaneousGesture(
                        MagnificationGesture()
                            .onChanged { v in
                                speedScale = min(1.5, max(0.6, speedMagBase * v))
                            }
                            .onEnded { _ in
                                speedMagBase = speedScale
                                UserDefaults.standard.set(Double(speedScale), forKey: kSpeedS)
                            }
                    )

                // ===== 中间地图方向车标（原生 LocalHeadingPuck，点击回中）=====
                directionPuck(x: puckX, y: puckY, size: base * 0.125)
                    .allowsHitTesting(true)

                // ===== 【v2.18.44】地图俯角调节：横排紧凑 + 空闲淡出，不挡地图 =====
                tiltControls(base: base, W: W, puckY: puckY)
                    .allowsHitTesting(true)

                // ===== 右侧原生音乐盘（可拖拽 + 双指缩放）=====
                musicDisc(base: base, radius: discR)
                    .scaleEffect(musicScale)
                    .position(x: mcx, y: mcy)
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 6, coordinateSpace: .named("carSpace"))
                            .onChanged { g in
                                musicPX = Double(max(0.10, min(0.92, g.location.x / W)))
                                musicPY = Double(max(0.14, min(0.86, g.location.y / H)))
                            }
                            .onEnded { _ in saveMusicPos() }
                    )
                    .simultaneousGesture(
                        MagnificationGesture()
                            .onChanged { v in
                                musicScale = min(1.35, max(0.62, magBase * v))
                            }
                            .onEnded { _ in
                                magBase = musicScale
                                UserDefaults.standard.set(Double(musicScale), forKey: kMusicS)
                            }
                    )

                // ===== 底部黑色状态栏 =====
                bottomBar(W: W, H: H, height: botH)
                    .allowsHitTesting(false)

                // ===== 屏幕左右边缘警告灯（接真实超速/GPS信号）=====
                edgeWarnings(W: W, H: H, overSpeed: overSpeed, gpsWeak: gpsWeak)
                    .allowsHitTesting(false)

            }
            .coordinateSpace(name: "carSpace")
            .onAppear { restoreLayout(); wakeTiltControls(); stableSpeedInt = Int(settings.unit.value(fromKmh: loc.speedKmh).rounded()) }
            .onChange(of: loc.speedKmh) { updateStableSpeed($0) }
            .onReceive(clockTimer) { _ in showClockTick.toggle() }
            // 【v2.18.52 旧系统流畅】仅在超速/GPS弱时才翻转闪烁状态，
            // 避免正常行驶时每 0.5s 触发整棵视图树重算
            .onReceive(alertTimer) { _ in
                if overSpeed || gpsWeak {
                    alertBlink.toggle()
                } else if alertBlink {
                    alertBlink = false
                }
            }
        }
    }

    // MARK: - 布局记忆

    /// 【v2.18.56】整数速度滞回更新：避免临界值反复跳 59↔60
    private func updateStableSpeed(_ kmh: Double) {
        let v = settings.unit.value(fromKmh: kmh)
        let cur = Int(v.rounded())
        if cur > stableSpeedInt, v >= Double(stableSpeedInt) + 0.55 {
            stableSpeedInt = cur
        } else if cur < stableSpeedInt, v <= Double(stableSpeedInt) - 0.55 {
            stableSpeedInt = cur
        }
    }

    private func restoreLayout() {
        let ud = UserDefaults.standard
        if ud.object(forKey: kMusicX) != nil { musicPX = ud.double(forKey: kMusicX) }
        if ud.object(forKey: kMusicY) != nil { musicPY = ud.double(forKey: kMusicY) }
        if ud.object(forKey: kMusicS) != nil {
            let s = ud.double(forKey: kMusicS)
            musicScale = CGFloat(min(1.35, max(0.62, s)))
            magBase = musicScale
        }
        if ud.object(forKey: kSpeedX) != nil { speedPX = ud.double(forKey: kSpeedX) }
        if ud.object(forKey: kSpeedY) != nil { speedPY = ud.double(forKey: kSpeedY) }
        if ud.object(forKey: kSpeedS) != nil {
            let s = ud.double(forKey: kSpeedS)
            speedScale = CGFloat(min(1.5, max(0.6, s)))
            speedMagBase = speedScale
        }
    }
    private func saveMusicPos() {
        let ud = UserDefaults.standard
        ud.set(musicPX, forKey: kMusicX)
        ud.set(musicPY, forKey: kMusicY)
    }
    private func saveSpeedPos() {
        let ud = UserDefaults.standard
        ud.set(speedPX, forKey: kSpeedX)
        ud.set(speedPY, forKey: kSpeedY)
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
            .shadow(color: .black.opacity(0.75), radius: 3, y: 1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, W * 0.03)

            // 居中：时间（毛玻璃胶囊底衬 + 加大细体，浅底也清晰）
            Text(Self.timeText())
                .font(.system(size: max(20, base * 0.090), weight: .light, design: .rounded))
                .monospacedDigit()
                .foregroundColor(.white)
                .padding(.horizontal, base * 0.030)
                .padding(.vertical, base * 0.006)
                // 【v2.18.52 旧系统流畅】纯色半透明替代毛玻璃，旧系统合成开销大幅降低
                .background(Capsule().fill(Color.black.opacity(0.45)))
                .overlay(Capsule().stroke(Color.white.opacity(0.35), lineWidth: 0.8))
                .shadow(color: .black.opacity(0.40), radius: 6, y: 2)

            // 右上：环境温度
            HStack(spacing: 3) {
                Image(systemName: "thermometer")
                Text(tempText)
            }
            .font(.system(size: max(10, base * 0.036), weight: .semibold))
            .foregroundColor(.white.opacity(0.95))
            .shadow(color: .black.opacity(0.75), radius: 3, y: 1)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, W * 0.03)
        }
        .frame(width: W, height: base * 0.13)
        .position(x: W * 0.5, y: y)
    }

    // MARK: - 左侧简洁速度卡（内容；位置由外部 position 控制以便拖拽）

    private func speedCard(base: CGFloat, limit: Int?, overSpeed: Bool, displayInt: Int) -> some View {
        let rpm = Self.rpmText(speedKmh: loc.speedKmh)
        // 【v2.18.50】卡通皮肤独立生效（不再依赖苹果车机风）：文字/图标随主题配色
        let cute = settings.cuteSkinEnabled
        let theme = settings.cuteSkinStyle.palette
        let inkMain: Color  = cute ? theme.bigNum : Color(red: 0.12, green: 0.14, blue: 0.17)
        let inkSub: Color   = cute ? theme.unit : Color(red: 0.36, green: 0.40, blue: 0.46)
        let inkIcon: Color  = cute ? theme.accent : Color(red: 0.25, green: 0.29, blue: 0.35)
        let cardFill: Color = cute ? theme.cardBg.opacity(0.85) : Color.white.opacity(0.62)
        // 【v2.18.40】超速时数字/描边转红并随节拍脉冲
        let alertColor = Color(red: 0.92, green: 0.20, blue: 0.24)
        let speedColor = overSpeed ? alertColor : inkMain
        return ZStack(alignment: .top) {
            VStack(spacing: base * 0.012) {
                // 顶部圆角方框图标
                ZStack {
                    RoundedRectangle(cornerRadius: base * 0.022, style: .continuous)
                        .stroke(inkSub.opacity(0.75),
                                lineWidth: max(1.5, base * 0.006))
                    Image(systemName: "car.fill")
                        .font(.system(size: base * 0.033, weight: .semibold))
                        .foregroundColor(inkIcon)
                }
                .frame(width: base * 0.080, height: base * 0.065)

                // 车速大数字（细体深灰）
                Text(String(format: "%d", displayInt))
                    .font(.system(size: base * 0.145, weight: .regular, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(speedColor)
                    .opacity(overSpeed ? (alertBlink ? 1.0 : 0.55) : 1.0)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Text(settings.unit.short)
                    .font(.system(size: base * 0.038, weight: .medium))
                    .foregroundColor(inkSub)

                Rectangle()
                    .fill(inkSub.opacity(0.55))
                    .frame(width: base * 0.105, height: 0.8)

                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(rpm)
                        .font(.system(size: base * 0.052, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    Text("rpm×1000")
                        .font(.system(size: base * 0.025, weight: .medium))
                }
                .foregroundColor(inkSub)
            }
            .padding(.vertical, base * 0.02)
            .padding(.horizontal, base * 0.024)
            .background(
                RoundedRectangle(cornerRadius: base * 0.05, style: .continuous)
                    .fill(cardFill)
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
    }

    // MARK: - 中间地图方向车标（原生 LocalHeadingPuck + 点击回中）

    private func directionPuck(x: CGFloat, y: CGFloat, size: CGFloat) -> some View {
        Button {
            mapCtl.recenter()
            withAnimation(.easeOut(duration: 0.30)) { puckPulse = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) {
                withAnimation(.easeInOut(duration: 0.25)) { puckPulse = false }
            }
        } label: {
            ZStack {
                // 点击回中脉冲
                Circle()
                    .stroke(Color(red: 0.13, green: 0.52, blue: 0.95).opacity(puckPulse ? 0.6 : 0),
                            lineWidth: max(1.5, size * 0.04))
                    .frame(width: size * (puckPulse ? 1.7 : 1.0),
                           height: size * (puckPulse ? 1.7 : 1.0))
                // 【v2.18.37 车机方向根治】车头朝上模式下，高德底图已按航向把车头转到屏幕正上方，
                // 车标必须固定朝上（heading 传 0）。若这里再按 loc.heading 自转一次，
                // 地图转一遍+车标转一遍=方向歪θ度、与路网对不上（用户反馈的"方向歪+地图偏移"）。
                LocalHeadingPuck(heading: 0, size: size * 0.84)
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .position(x: x, y: y)
        .accessibilityLabel("地图回中，当前朝向 \(Int(Self.normAngle(loc.heading))) 度")
    }

    // MARK: - 【v2.18.44】地图俯角调节：横排紧凑 + 空闲淡出，减少遮挡

    private func tiltControls(base: CGFloat, W: CGFloat, puckY: CGFloat) -> some View {
        // 从竖排三行改为横排一行，紧贴车标下方；占地高度缩小约 70%，不再压住大片路网
        let btn = max(24, base * 0.042)
        let cy = puckY + base * 0.095
        return ZStack {
            // 透明热区：淡出后触摸这一带即可唤回（Color.clear 仍可响应点击）
            Color.clear
                .frame(width: btn * 3.8, height: btn * 1.6)
                .contentShape(Rectangle())
                .onTapGesture { wakeTiltControls() }

            HStack(spacing: max(4, base * 0.012)) {
                tiltButton(system: "minus", size: btn) {
                    mapCtl.adjustTilt(-5)
                    wakeTiltControls()
                }
                Text("俯角 \(Int(mapCtl.cameraTilt))°")
                    .font(.system(size: max(9, base * 0.024), weight: .semibold))
                    .monospacedDigit()
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.85), radius: 3, y: 1)
                    .frame(minWidth: btn * 1.3)
                tiltButton(system: "plus", size: btn) {
                    mapCtl.adjustTilt(5)
                    wakeTiltControls()
                }
            }
            .padding(.horizontal, btn * 0.3)
            .padding(.vertical, btn * 0.14)
            .background(Capsule().fill(Color.black.opacity(0.3)))
        }
        .opacity(tiltOpacity)
        .animation(.easeInOut(duration: 0.35), value: tiltOpacity)
        .position(x: W * 0.5, y: cy)
    }

    /// 唤回俯角控件，空闲 3 秒后自动淡到近乎透明（不挡地图），再触摸即恢复
    private func wakeTiltControls() {
        tiltFadeWork?.cancel()
        tiltOpacity = 1.0
        let work = DispatchWorkItem {
            self.tiltOpacity = 0.16
        }
        tiltFadeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0, execute: work)
    }

    private func tiltButton(system: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                Circle().fill(Color.black.opacity(0.5))
                Circle().stroke(Color.white.opacity(0.22), lineWidth: 0.8)
                Image(systemName: system)
                    .font(.system(size: size * 0.42, weight: .bold))
                    .foregroundColor(.white)
            }
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.4), radius: 4, y: 2)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 右侧原生音乐盘（可拖拽 + 双指缩放，位置由外部控制）

    private func musicDisc(base: CGFloat, radius: CGFloat) -> some View {
        // 原生音乐盘用浅色车机配色，封面保持清晰（solid）
        let pal = settings.effectivePalette
        let diameter = radius * 2
        return MusicDialView(size: diameter,
                             batteryLevel: battery.level,
                             charging: battery.charging,
                             palette: pal,
                             lightFace: false,
                             skin: settings.skin,
                             lyricsEnabled: settings.lyricsEnabled,
                             face: settings.musicFace,
                             lyricSizeStep: settings.lyricSizeStep,
                             lyricRainbow: settings.lyricRainbow,
                             lyricMarquee: settings.lyricMarquee,
                             lyricDelayStep: settings.lyricDelayStep,
                             haloStyle: settings.currentSkinFx,
                             transparency: .solid)
    }

    // MARK: - 底部黑色状态栏

    private func bottomBar(W: CGFloat, H: CGFloat, height: CGFloat) -> some View {
        HStack(spacing: 0) {
            // ① 天气（替换原水温 C—H 假接口）：真实天气图标 + 温度
            HStack(spacing: 4) {
                Image(systemName: weather.kind.icon)
                    .font(.system(size: max(11, height * 0.30), weight: .semibold))
                    .foregroundColor(.white.opacity(0.92))
                Text(tempText)
                    .font(.system(size: max(10, height * 0.26), weight: .medium))
                    .monospacedDigit()
                    .foregroundColor(.white.opacity(0.92))
            }

            Spacer(minLength: 4)

            // ② 已行驶距离（真实：本次行程 stats.distanceKm）
            VStack(spacing: 0) {
                Text(String(format: "%.1f", settings.unit.distance(fromKm: stats.distanceKm)))
                    .font(.system(size: max(11, height * 0.28), weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(.white.opacity(0.94))
                Text("已行驶 \(settings.unit.short)")
                    .font(.system(size: max(6, height * 0.13)))
                    .foregroundColor(.white.opacity(0.55))
            }

            Spacer(minLength: 4)

            // 挡位（随车速）
            Text(gearText)
                .font(.system(size: max(16, height * 0.46), weight: .semibold, design: .rounded))
                .foregroundColor(speedKmh >= 1 ? .green : .white)

            Spacer(minLength: 4)

            // ③ 最高速度（替换原警告⚠假接口，真实：本次行程 stats.maxSpeed）
            VStack(spacing: 0) {
                Text(String(format: "%d", Int(settings.unit.value(fromKmh: stats.maxSpeed).rounded())))
                    .font(.system(size: max(11, height * 0.28), weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(.white.opacity(0.94))
                Text("最高 \(settings.unit.short)")
                    .font(.system(size: max(6, height * 0.13)))
                    .foregroundColor(.white.opacity(0.55))
            }

            Spacer(minLength: 4)

            // 【v2.18.40】真实电量：替换原假油量条 E—F/油滴/A/2H
            batteryIndicator(width: W * 0.10, height: height)
            Spacer(minLength: 4)

            // 真实 GPS 信号档位（替换假 "A"）
            VStack(spacing: 0) {
                Image(systemName: signalIcon)
                    .font(.system(size: max(10, height * 0.26), weight: .semibold))
                    .foregroundColor(signalColor)
                Text("GPS")
                    .font(.system(size: max(6, height * 0.13)))
                    .foregroundColor(.white.opacity(0.55))
            }
        }
        .padding(.horizontal, W * 0.03)
        .frame(width: W, height: height)
        .background(Color.black.opacity(0.92))
        .position(x: W * 0.5, y: H - height * 0.5)
    }

    // MARK: - 屏幕边缘警告灯

    private func edgeWarnings(W: CGFloat, H: CGFloat, overSpeed: Bool, gpsWeak: Bool) -> some View {
        ZStack {
            // 左侧：超速警告灯（红闪），未超速则熄灭
            VStack(spacing: H * 0.03) {
                if overSpeed {
                    Image(systemName: "exclamationmark.octagon.fill")
                        .font(.system(size: max(11, W * 0.013)))
                        .foregroundColor(.red)
                        .opacity(alertBlink ? 1.0 : 0.3)
                        .shadow(color: .red.opacity(0.7), radius: 6)
                    Text("超速")
                        .font(.system(size: max(8, W * 0.010), weight: .bold))
                        .foregroundColor(.red)
                        .opacity(alertBlink ? 1.0 : 0.4)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, W * 0.006)

            // 右侧：GPS 信号弱警告灯（橙色慢闪），信号正常则熄灭
            VStack(spacing: H * 0.03) {
                if gpsWeak {
                    Image(systemName: "location.slash.fill")
                        .font(.system(size: max(11, W * 0.013)))
                        .foregroundColor(.orange)
                        .opacity(alertBlink ? 0.9 : 0.45)
                        .shadow(color: .orange.opacity(0.6), radius: 5)
                    Text("GPS弱")
                        .font(.system(size: max(8, W * 0.010), weight: .bold))
                        .foregroundColor(.orange)
                        .opacity(alertBlink ? 0.9 : 0.45)
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, W * 0.006)
        }
    }

    // MARK: - 数据辅助

    private var speedKmh: Double { loc.speedKmh }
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

    /// 【v2.18.40】真实电量指示：未知显示 --，否则百分比 + 电量条 + 充电闪电
    private func batteryIndicator(width: CGFloat, height: CGFloat) -> some View {
        let pct = battery.level
        let known = pct >= 0
        let fill: CGFloat = known ? max(0, min(1, CGFloat(pct) / 100)) : 0
        let barColor: Color = !known ? .gray.opacity(0.6)
            : pct <= 20 ? .red
            : pct <= 45 ? .orange
            : .green
        return VStack(spacing: max(1, height * 0.06)) {
            HStack(spacing: 3) {
                if battery.charging {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: max(9, height * 0.20), weight: .semibold))
                        .foregroundColor(.yellow)
                }
                Text(known ? "\(pct)%" : "--")
                    .font(.system(size: max(10, height * 0.26), weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(.white.opacity(0.94))
            }
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.18))
                Capsule().fill(barColor)
                    .frame(width: width * fill)
            }
            .frame(width: width, height: max(3, height * 0.09))
        }
    }

    /// 【v2.18.40】真实 GPS 信号图标与颜色
    private var signalIcon: String {
        switch loc.signalLevel {
        case .good: return "location.fill"
        case .fair: return "location.fill"
        case .weak: return "location"
        default: return "location.slash"
        }
    }
    private var signalColor: Color {
        switch loc.signalLevel {
        case .good: return .green
        case .fair: return .yellow
        case .weak: return .orange
        default: return .red
        }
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
    /// 角度归一到 [0,360)
    private static func normAngle(_ h: Double) -> Double {
        guard h.isFinite else { return 0 }
        var v = h.truncatingRemainder(dividingBy: 360)
        if v < 0 { v += 360 }
        return v
    }
}
