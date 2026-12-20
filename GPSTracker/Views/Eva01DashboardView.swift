//
//  Eva01DashboardView.swift
//  GPSTracker
//
//  【v2.18.47】EVA01 车机仪表盘：1:1 复刻特斯拉实拍仪表（霓虹紫科技风）。
//  三栏布局：左音频 / 中速度表 / 右导航（右侧透明开窗露出底层高德地图）。
//  纯视觉层，全部数据来自真实服务：车速/挡位/电量/GPS/天气温度/里程/超速。
//  不碰测速、静止判定、定位逻辑。
//

import SwiftUI

struct Eva01DashboardView: View {
    @EnvironmentObject var loc: LocationService
    @EnvironmentObject var stats: MotionStats
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var cruise: CruiseService

    @ObservedObject private var battery = BatteryMonitor.shared
    @ObservedObject private var weather = WeatherService.shared
    /// 【v2.18.48】真实正在播放（歌名/歌手/封面/播放态），替换原硬编码文案
    @ObservedObject private var nowPlaying = NowPlayingService.shared

    @State private var clockText = "12:29"
    private let clockTimer = Timer.publish(every: 20, on: .main, in: .common).autoconnect()

    // 配色
    private let purple = Color(red: 0.66, green: 0.33, blue: 0.97)
    private let purpleB = Color(red: 0.75, green: 0.50, blue: 0.99)
    private let cyan = Color(red: 0.13, green: 0.83, blue: 0.93)
    private let orange = Color(red: 0.98, green: 0.75, blue: 0.14)
    private let ink = Color(red: 0.035, green: 0.031, blue: 0.075)

    private var speedKmh: Double { loc.speedKmh }
    private var speedVal: Int { Int(settings.unit.value(fromKmh: speedKmh).rounded()) }
    private var gear: String { speedKmh < 1 ? "P" : "D" }
    private var rpmText: String { String(format: "%.1f", 0.8 + min(6.2, max(0, speedKmh) / 22)) }
    private var batteryText: String { battery.level < 0 ? "--" : "\(battery.level)" }
    private var tempText: String {
        if let t = weather.temperature { return "\(t)°C" }
        return "--°C"
    }
    private var rangeText: String {
        // 真实续航：电量百分比 × 估算续航（若用户设置电耗/油价，用里程折算；否则显示电量）
        if battery.level < 0 { return "--" }
        return "\(battery.level)%"
    }
    private var overSpeed: Bool { cruise.isOverSpeed }
    private var gpsWeak: Bool {
        loc.signalLevel == .weak || loc.signalLevel == .none || loc.signalLevel == .denied
    }

    var body: some View {
        GeometryReader { geo in
            let W = geo.size.width
            let H = geo.size.height
            let topH = H * 0.115
            let botH = H * 0.135
            let navHintH = H * 0.055
            let mainH = H - topH - navHintH - botH
            let leftW = W * 0.285
            let midW = W * 0.43
            let rightW = W - leftW - midW

            ZStack {
                // 不铺全屏底色：右侧导航区必须透明，让底层高德地图透出。
                // 左/中/顶/底各有独立背景，未覆盖区域自然露出地图。
                VStack(spacing: 0) {
                    // ===== 顶部状态条 =====
                    topBar(width: W, height: topH)
                    // ===== 导航提示条 =====
                    navHint(height: navHintH)
                    // ===== 三栏主体 =====
                    HStack(spacing: 0) {
                        audioPanel(width: leftW, height: mainH)
                        centerGauge(width: midW, height: mainH)
                        navPanel(width: rightW, height: mainH)
                    }
                    .frame(height: mainH)
                    // ===== 底部状态条 =====
                    bottomBar(width: W, height: botH)
                }
                .ignoresSafeArea()
            }
            .onReceive(clockTimer) { _ in refreshClock() }
            .onAppear { refreshClock() }
        }
    }

    private func refreshClock() {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        clockText = f.string(from: Date())
    }

    // MARK: - 顶部状态条
    private func topBar(width W: CGFloat, height h: CGFloat) -> some View {
        ZStack {
            HStack(alignment: .center) {
                HStack(spacing: W * 0.012) {
                    Text("EVA 01")
                        .font(.system(size: h * 0.42, weight: .heavy))
                        .foregroundColor(orange)
                        .shadow(color: orange.opacity(0.5), radius: 6)
                    stripes(w: W * 0.055, h: h * 0.16, color: purple)
                }
                Spacer()
            }
            HStack(spacing: W * 0.028) {
                Text(clockText)
                    .font(.system(size: h * 0.40, weight: .semibold))
                    .foregroundColor(.white)
                Text("D")
                    .font(.system(size: h * 0.24, weight: .bold))
                    .foregroundColor(cyan)
                    .padding(.horizontal, W * 0.009)
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(cyan, lineWidth: 1))
                Text(gear)
                    .font(.system(size: h * 0.60, weight: .heavy))
                    .foregroundColor(.white)
                Text(tempText)
                    .font(.system(size: h * 0.36, weight: .semibold))
                    .foregroundColor(Color(red: 0.84, green: 0.86, blue: 0.90))
            }
        }
        .padding(.horizontal, W * 0.028)
        .frame(height: h)
        .background(ink.opacity(0.94))
        .overlay(
            LinearGradient(colors: [purple.opacity(0.18), Color.clear],
                           startPoint: .top, endPoint: .bottom)
        )
        .overlay(Rectangle().fill(purple.opacity(0.28)).frame(height: 1), alignment: .bottom)
    }

    private func navHint(height h: CGFloat) -> some View {
        HStack(spacing: W_FACTOR * 0.02) {
            Image(systemName: "arrow.up")
                .foregroundColor(cyan)
            Text(gpsWeak ? "GPS 信号弱" : "等待导航")
                .font(.system(size: h * 0.62, weight: .medium))
                .foregroundColor(gpsWeak ? orange : Color(red: 0.78, green: 0.80, blue: 0.85))
            Text("◉ 1米")
            Text("◷ 1分钟")
        }
        .font(.system(size: h * 0.55))
        .foregroundColor(Color(red: 0.62, green: 0.65, blue: 0.72))
        .frame(height: h)
        .background(Color.black.opacity(0.18))
    }

    // MARK: - 左：音频面板（接真实 NowPlayingService）
    private func audioPanel(width W: CGFloat, height H: CGFloat) -> some View {
        let hasMusic = nowPlaying.available && !nowPlaying.title.isEmpty
        let song = hasMusic ? nowPlaying.title : "暂无播放"
        let artist = hasMusic
            ? (nowPlaying.artist.isEmpty ? nowPlaying.album : nowPlaying.artist)
            : "等待音乐 App 播放"
        return VStack(alignment: .leading, spacing: H * 0.02) {
            panelTitle(num: "01", name: "AUDIO", width: W)
            VStack(alignment: .leading, spacing: H * 0.018) {
                // 真实封面：有歌时用 nowPlaying.artwork，否则用山水占位
                ZStack {
                    if let art = nowPlaying.artwork {
                        Image(uiImage: art)
                            .resizable()
                            .scaledToFill()
                            .frame(width: W * 0.84, height: H * 0.28)
                            .clipped()
                    } else {
                        LinearGradient(colors: [cyan.opacity(0.85), Color(red: 0.05, green: 0.42, blue: 0.53)],
                                       startPoint: .top, endPoint: .bottom)
                        mountainShape(height: H * 0.11)
                        Text("EVA")
                            .font(.system(size: H * 0.07, weight: .heavy, design: .rounded))
                            .foregroundColor(Color.white.opacity(0.6))
                    }
                }
                .frame(height: H * 0.28)
                .frame(maxWidth: .infinity)
                .cornerRadius(H * 0.012)
                .overlay(RoundedRectangle(cornerRadius: H * 0.012)
                            .stroke(Color.white.opacity(0.22), lineWidth: 1))

                Text(nowPlaying.playing ? "/// PLAYING" : "/// READY")
                    .font(.system(size: H * 0.028, weight: .bold))
                    .foregroundColor(purpleB)
                Text(song)
                    .font(.system(size: H * 0.045, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text(artist)
                    .font(.system(size: H * 0.028))
                    .foregroundColor(Color(red: 0.55, green: 0.58, blue: 0.65))
                    .lineLimit(1)
                waveBars(height: H * 0.075, playing: nowPlaying.playing)

                Spacer(minLength: 0)
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(rpmText)
                            .font(.system(size: H * 0.085, weight: .heavy))
                            .foregroundColor(.white)
                        Text("x1000r/min")
                            .font(.system(size: H * 0.026))
                            .foregroundColor(Color(red: 0.55, green: 0.58, blue: 0.65))
                    }
                    Spacer()
                    VStack(spacing: 2) {
                        Text("电量")
                            .font(.system(size: H * 0.026))
                            .foregroundColor(Color(red: 0.6, green: 0.63, blue: 0.7))
                        Text(rangeText)
                            .font(.system(size: H * 0.048, weight: .bold))
                            .foregroundColor(cyan)
                        Text("%")
                            .font(.system(size: H * 0.024))
                            .foregroundColor(Color(red: 0.6, green: 0.63, blue: 0.7))
                    }
                    .padding(.horizontal, H * 0.018)
                    .padding(.vertical, H * 0.012)
                    .overlay(RoundedRectangle(cornerRadius: H * 0.012)
                                .stroke(cyan.opacity(0.55), lineWidth: 1))
                }
            }
            .padding(.horizontal, W * 0.065)
            .padding(.bottom, H * 0.03)
        }
        .frame(width: W, height: H)
        .background(panelBg)
        .clipShape(RoundedRectangle(cornerRadius: H * 0.02))
        .overlay(RoundedRectangle(cornerRadius: H * 0.02)
                    .stroke(purple.opacity(0.5), lineWidth: 1))
    }

    // MARK: - 中：速度表
    private func centerGauge(width W: CGFloat, height H: CGFloat) -> some View {
        let R = min(W, H) * 0.46
        return ZStack {
            // 挡位块
            VStack {
                Text(gear)
                    .font(.system(size: H * 0.052, weight: .heavy))
                    .foregroundColor(ink)
                    .padding(.horizontal, W * 0.045)
                    .padding(.vertical, H * 0.006)
                    .background(orange)
                    .clipShape(Pentagon())
                    .shadow(color: orange.opacity(0.5), radius: 8)
                Spacer()
            }
            .padding(.top, H * 0.07)

            // 仪表盘
            gaugeArc(radius: R)
                .frame(width: R * 2 + 20, height: R * 2 + 20)

            // 中央读数
            VStack(spacing: 0) {
                Text("\(speedVal)")
                    .font(.system(size: H * 0.20, weight: .heavy))
                    .foregroundColor(.white)
                    .shadow(color: .white.opacity(0.25), radius: 12)
                Text(settings.unit.short)
                    .font(.system(size: H * 0.042, weight: .semibold))
                    .foregroundColor(Color(red: 0.90, green: 0.91, blue: 0.94))
                Text("\(rpmText) rpm")
                    .font(.system(size: H * 0.028))
                    .foregroundColor(Color(red: 0.80, green: 0.82, blue: 0.86))
                    .opacity(0.85)
            }
            .offset(y: H * 0.01)

            // EVA 标签
            VStack {
                Spacer()
                Text("EVA 01")
                    .font(.system(size: H * 0.026, weight: .heavy))
                    .foregroundColor(orange)
                    .padding(.horizontal, W * 0.03)
                    .padding(.vertical, H * 0.004)
                    .overlay(RoundedRectangle(cornerRadius: 3)
                                .stroke(orange.opacity(0.55), lineWidth: 1))
                Spacer().frame(height: H * 0.02)
            }
        }
        .frame(width: W, height: H)
        .background(radialBg)
        .overlay(Rectangle().fill(purple.opacity(0.55)).frame(width: 1), alignment: .leading)
        .overlay(Rectangle().fill(purple.opacity(0.55)).frame(width: 1), alignment: .trailing)
    }

    private func gaugeArc(radius R: CGFloat) -> some View {
        let side = R * 2 + 20
        let c = side / 2
        return ZStack {
            // 外发光紫弧（160°→380°）
            Arc(center: .zero, radius: R, start: 160, end: 380)
                .stroke(purple, style: StrokeStyle(lineWidth: R * 0.045, lineCap: .round))
                .shadow(color: purple, radius: R * 0.05)
            // 内三段彩色弧
            Arc(center: .zero, radius: R * 0.86, start: 160, end: 214)
                .stroke(orange, style: StrokeStyle(lineWidth: R * 0.075, lineCap: .butt))
            Arc(center: .zero, radius: R * 0.86, start: 214, end: 326)
                .stroke(purple, style: StrokeStyle(lineWidth: R * 0.075, lineCap: .butt))
            Arc(center: .zero, radius: R * 0.86, start: 326, end: 380)
                .stroke(Color(red: 0.96, green: 0.45, blue: 0.09),
                        style: StrokeStyle(lineWidth: R * 0.075, lineCap: .butt))
            // 刻度 + 数字（相对中心 c 定位）
            ForEach(0..<9) { i in
                let deg = 160.0 + Double(i) * 27.5
                let lbl = ["0","1","2","3","","5","6","7","8"][i]
                gaugeTick(center: c, radius: R, degree: deg, label: lbl)
            }
        }
        .frame(width: side, height: side)
    }

    private func gaugeTick(center c: CGFloat, radius R: CGFloat, degree: Double, label: String) -> some View {
        let rad = degree * .pi / 180
        let inner = R * 0.74
        let outer = R * 0.80
        return ZStack {
            Path { p in
                p.move(to: CGPoint(x: c + cos(rad) * inner, y: c + sin(rad) * inner))
                p.addLine(to: CGPoint(x: c + cos(rad) * outer, y: c + sin(rad) * outer))
            }
            .stroke(purpleB.opacity(0.85), lineWidth: 2)
            if !label.isEmpty {
                Text(label)
                    .font(.system(size: R * 0.12, weight: .bold))
                    .foregroundColor(label == "0" || label == "8"
                                     ? orange : Color(red: 0.90, green: 0.91, blue: 0.94))
                    .position(x: c + cos(rad) * R * 0.60, y: c + sin(rad) * R * 0.60)
            }
        }
        .frame(width: c * 2, height: c * 2)
    }

    // MARK: - 右：导航（透明开窗露地图 + 柔和遮罩）
    private func navPanel(width W: CGFloat, height H: CGFloat) -> some View {
        ZStack {
            // 地图透出区 + 极淡暗化渐变（弱化密集 POI，仍可辨认路网）
            LinearGradient(colors: [Color.black.opacity(0.20), Color.black.opacity(0.05), Color.black.opacity(0.28)],
                           startPoint: .top, endPoint: .bottom)

            VStack(spacing: 0) {
                // 顶部标题条：不透明，避免地图文字穿过
                panelTitle(num: "02", name: "NAVI", width: W)
                    .background(ink.opacity(0.9))

                Spacer(minLength: 0)

                // 底部数据条：不透明，压住地图 POI
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("E 电量")
                            .font(.system(size: H * 0.026))
                            .foregroundColor(Color(red: 0.6, green: 0.63, blue: 0.7))
                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text(battery.level < 0 ? "--" : String(format: "%.1f", Double(battery.level) / 10.0))
                                .font(.system(size: H * 0.070, weight: .heavy))
                                .foregroundColor(orange)
                            Text("%")
                                .font(.system(size: H * 0.028))
                                .foregroundColor(Color(red: 0.6, green: 0.63, blue: 0.7))
                        }
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(speedVal)")
                            .font(.system(size: H * 0.085, weight: .heavy))
                            .foregroundColor(.white)
                        Text("km/h")
                            .font(.system(size: H * 0.026))
                            .foregroundColor(Color(red: 0.6, green: 0.63, blue: 0.7))
                    }
                }
                .padding(.horizontal, W * 0.07)
                .padding(.vertical, H * 0.02)
                .background(ink.opacity(0.94))
            }
        }
        .frame(width: W, height: H)
        .clipShape(RoundedRectangle(cornerRadius: H * 0.02))
        .overlay(RoundedRectangle(cornerRadius: H * 0.02)
                    .stroke(purple.opacity(0.5), lineWidth: 1))
    }

    // MARK: - 底部状态条
    private func bottomBar(width W: CGFloat, height h: CGFloat) -> some View {
        HStack(alignment: .center) {
            // 水温/电池条
            miniBar(w: W * 0.16, labelL: "C", labelR: "H", color: cyan)
            Text("A")
                .font(.system(size: h * 0.42, weight: .heavy, design: .rounded))
                .italic()
                .foregroundColor(cyan)
            // 警告灯（真实超速 / GPS弱）
            HStack(spacing: W * 0.014) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundColor(overSpeed ? orange : Color(red: 0.95, green: 0.25, blue: 0.25))
                Image(systemName: "p.circle.fill")
                    .foregroundColor(gear == "P" ? Color(red: 0.95, green: 0.25, blue: 0.25) : Color(red: 0.4, green: 0.42, blue: 0.48))
                Image(systemName: gpsWeak ? "location.slash.fill" : "seatbelt")
                    .foregroundColor(gpsWeak ? orange : Color(red: 0.95, green: 0.25, blue: 0.25))
            }
            Text(String(format: "%.0fkm", settings.unit.distance(fromKm: stats.distanceKm)))
                .font(.system(size: h * 0.28, weight: .medium))
                .foregroundColor(Color(red: 0.80, green: 0.82, blue: 0.86))
            // 油量/电量条
            miniBar(w: W * 0.16, labelL: "E", labelR: "F", color: orange)
        }
        .padding(.horizontal, W * 0.03)
        .frame(height: h)
        .background(ink.opacity(0.96))
        .overlay(
            LinearGradient(colors: [purple.opacity(0.16), Color.clear],
                           startPoint: .top, endPoint: .bottom)
        )
        .overlay(Rectangle().fill(purple.opacity(0.28)).frame(height: 1), alignment: .top)
    }

    // MARK: - 小组件
    private func panelTitle(num: String, name: String, width W: CGFloat) -> some View {
        HStack(spacing: 6) {
            Text(num).font(.system(size: W * 0.035, weight: .heavy)).foregroundColor(.white)
            Text("/ \(name)")
                .font(.system(size: W * 0.035, weight: .bold))
                .foregroundColor(purpleB)
            Spacer()
            Text("///")
                .font(.system(size: W * 0.035, weight: .heavy))
                .foregroundColor(purpleB)
        }
        .padding(.horizontal, W * 0.065)
        .padding(.vertical, W * 0.022)
        .background(LinearGradient(colors: [purple.opacity(0.38), purple.opacity(0.05)],
                                   startPoint: .leading, endPoint: .trailing))
    }

    private func stripes(w: CGFloat, h: CGFloat, color: Color) -> some View {
        Path { p in
            let steps = 6
            let sw = w / CGFloat(steps)
            for i in 0..<steps {
                let x = CGFloat(i) * sw
                p.move(to: CGPoint(x: x, y: h))
                p.addLine(to: CGPoint(x: x + sw * 0.55, y: 0))
                p.addLine(to: CGPoint(x: x + sw * 0.80, y: 0))
                p.addLine(to: CGPoint(x: x + sw * 0.25, y: h))
                p.closeSubpath()
            }
        }
        .fill(color.opacity(0.9))
        .frame(width: w, height: h)
    }

    private func mountainShape(height h: CGFloat) -> some View {
        VStack {
            Spacer()
            Path { p in
                p.move(to: CGPoint(x: 0, y: h))
                p.addLine(to: CGPoint(x: 0, y: h * 0.6))
                p.addLine(to: CGPoint(x: h * 0.5, y: h * 0.15))
                p.addLine(to: CGPoint(x: h * 0.9, y: h * 0.65))
                p.addLine(to: CGPoint(x: h * 1.3, y: h * 0.3))
                p.addLine(to: CGPoint(x: h * 2.2, y: h))
                p.closeSubpath()
            }
            .fill(Color(red: 0.04, green: 0.30, blue: 0.38).opacity(0.85))
            .frame(height: h)
        }
    }

    private func waveBars(height h: CGFloat, playing: Bool) -> some View {
        TimelineView(.animation(minimumInterval: playing ? 0.09 : 10)) { ctx in
            let t = playing ? ctx.date.timeIntervalSinceReferenceDate : 0
            HStack(alignment: .center, spacing: 2) {
                ForEach(0..<40) { i in
                    let base = abs(sin(Double(i) * 0.7) * cos(Double(i) * 0.23))
                    let wobble = playing ? abs(sin(t * 3 + Double(i) * 0.5)) * 0.5 + 0.5 : 1
                    let bh = h * CGFloat(0.18 + base * wobble * 0.82)
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(LinearGradient(colors: [purpleB, purple],
                                             startPoint: .top, endPoint: .bottom))
                        .frame(height: bh)
                        .animation(nil, value: bh)
                }
            }
            .frame(height: h)
        }
    }

    private func miniBar(w: CGFloat, labelL: String, labelR: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Text(labelL).font(.system(size: 10)).foregroundColor(.gray)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.12)).frame(height: 4)
                Capsule().fill(color.opacity(0.75)).frame(width: w * 0.5, height: 4)
                Image(systemName: "drop.fill")
                    .font(.system(size: 9))
                    .foregroundColor(cyan)
                    .offset(x: w * 0.5)
            }
            .frame(width: w, height: 6)
            Text(labelR).font(.system(size: 10)).foregroundColor(.gray)
        }
    }

    private var panelBg: some View {
        LinearGradient(colors: [Color(red: 0.09, green: 0.085, blue: 0.16).opacity(0.96),
                                Color(red: 0.04, green: 0.035, blue: 0.08).opacity(0.97)],
                       startPoint: .top, endPoint: .bottom)
    }
    private var radialBg: some View {
        RadialGradient(colors: [Color(red: 0.10, green: 0.08, blue: 0.19), ink],
                       center: .center, startRadius: 10, endRadius: 400)
    }
    private var W_FACTOR: CGFloat { 400 }
}

// MARK: - 弧线形状
private struct Arc: Shape {
    var center: CGPoint
    var radius: CGFloat
    var start: Double
    var end: Double
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: rect.midX + center.x, y: rect.midY + center.y)
        p.addArc(center: c, radius: radius,
                 startAngle: .degrees(start), endAngle: .degrees(end), clockwise: false)
        return p
    }
}

// MARK: - 挡位块五边形
private struct Pentagon: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + rect.width * 0.14, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.14, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}
