import SwiftUI

/// 【v2.18.18】时速表 —— 占用原「指南针」tab（tab == .compass）
///
/// 按用户要求恢复「行车电脑一开始那样」的样式：
/// 米白表盘 + 红针 + 左右数据分列 + 顶部状态条（即 v2.18.11 初版外观）。
/// 地图 tab 不再叠加本视图（地图恢复原巡航 HUD，防止开车分心）。
///
/// 设计要点：
/// 1) 全屏 GeometryReader，用 safeAreaInsets.top/bottom 避开刘海与底部 Home 区；
/// 2) 横屏：表盘居中，左右数据列分列两侧，顶部留状态条、底部留电子眼与标签栏，互不遮挡；
/// 3) 竖屏：表盘在上、数据两列紧凑在下，避开顶部导航悬浮钮与底部标签栏；
/// 4) 纯 SwiftUI + Canvas 绘制，不引入 UIViewRepresentable，iOS 15 上不会触发
///    PlatformViewHost.updateEnvironment 的 swift_dynamicCast 崩溃。
struct SpeedComputerView: View {
    @EnvironmentObject var loc: LocationService
    @EnvironmentObject var stats: MotionStats
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var cruise: CruiseService
    @ObservedObject private var battery = BatteryMonitor.shared
    /// 【v2.18.71】0–100 自动计时 + 峰值 G（只读旁路）
    @ObservedObject private var perf = PerformanceService.shared
    /// 一键清零后的短暂反馈
    @State private var showCleared = false

    /// 【v2.18.61】日夜判断：与地图统一，按当前位置日出日落动态判定
    private var isNight: Bool {
        AMapMapRepresentable.isNighttime()
    }
    /// 数据卡片：实色深底 + 白字，日间浅色地图上也清晰；夜间更透、描边更收敛
    private var cardFill: Color { isNight ? Color.black.opacity(0.56) : Color.black.opacity(0.66) }
    private var cardStroke: Color { isNight ? Color.white.opacity(0.18) : Color.white.opacity(0.28) }

    var body: some View {
        GeometryReader { geo in
            let W = geo.size.width
            let H = geo.size.height
            let landscape = W > H
            let st = geo.safeAreaInsets.top
            let sb = geo.safeAreaInsets.bottom

            ZStack {
                // 顶部状态条（含一键清零）：靠左，避开 RootView 右上角的「导航」悬浮按钮
                statusBar
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.leading, landscape ? 20 : 16)
                    .padding(.top, st + 4)

                if landscape {
                    landscapeLayout(W: W, H: H, top: st, bottom: sb)
                        .allowsHitTesting(false)
                } else {
                    portraitLayout(W: W, H: H, top: st, bottom: sb)
                        .allowsHitTesting(false)
                }

                // 底部巡航提示（电子眼/超速），避开左右数据列与底部控件
                bottomInfo
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.horizontal, 16)
                    .padding(.bottom, sb + (landscape ? 10 : 52))
                    .allowsHitTesting(false)
            }
            // 注意：不在最外层统一关闭 hitTesting，否则顶部「清零」按钮也无法点击。
            // 展示层各自 .allowsHitTesting(false) 让地图手势透传，仅清零按钮可点。
        }
    }

    // MARK: - 一键清零（保留上次功能，按钮并入顶部状态条）

    private var clearButton: some View {
        Button {
            stats.reset()
            perf.clearRecords()
            showCleared = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                showCleared = false
            }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: showCleared ? "checkmark.circle.fill" : "arrow.counterclockwise.circle.fill")
                    .font(.system(size: 13, weight: .semibold))
                Text(showCleared ? "已清零" : "清零")
                    .font(.system(size: 11, weight: .bold))
            }
            .foregroundColor(showCleared ? Color(red: 0.35, green: 0.9, blue: 0.6) : .white)
        }
        .buttonStyle(.plain)
    }

    // MARK: - 数据（均来自现有服务，无新增传感器副作用）

    private var speedValue: Double { settings.unit.value(fromKmh: loc.speedKmh) }
    private var maxScale: Double { settings.unit == .kmh ? 240 : 150 }
    private var avgValue: Double { settings.unit.value(fromKmh: stats.avgSpeed) }
    private var maxValue: Double { settings.unit.value(fromKmh: stats.maxSpeed) }
    private var distValue: Double { settings.unit.distance(fromKm: stats.distanceKm) }

    private var durationText: String {
        let t = Int(max(0, stats.duration))
        return String(format: "%d:%02d", t / 60, t % 60)
    }

    private var headingText: String {
        guard loc.speedKmh > 1 else { return "--" }
        let names = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        let h = ((loc.heading.truncatingRemainder(dividingBy: 360)) + 360).truncatingRemainder(dividingBy: 360)
        return names[Int((h / 45).rounded()) % 8]
    }

    private enum GpsLevel { case weak, fair, good, strong }
    private var gpsLevel: GpsLevel {
        guard loc.hasFix else { return .weak }
        if loc.accuracy < 5 { return .strong }
        if loc.accuracy < 12 { return .good }
        if loc.accuracy < 30 { return .fair }
        return .weak
    }
    private var gpsText: String {
        switch gpsLevel {
        case .strong: return "Strong"
        case .good:   return "Good"
        case .fair:   return "Fair"
        case .weak:   return loc.hasFix ? "Weak" : "--"
        }
    }
    private var gpsBars: Int {
        switch gpsLevel {
        case .strong: return 4
        case .good:   return 3
        case .fair:   return 2
        case .weak:   return 1
        }
    }

    // MARK: - 布局

    @ViewBuilder
    private func landscapeLayout(W: CGFloat, H: CGFloat, top: CGFloat, bottom: CGFloat) -> some View {
        let dial = max(150, min(H - top - bottom - 56, W * 0.30, 380))
        let colW = max(122, (W - dial - 100) / 2)
        HStack(alignment: .center, spacing: 10) {
            leftColumn(compact: false)
                .frame(width: colW)
            SpeedDialFace(speed: speedValue, maxScale: maxScale, unit: settings.unit.short, size: dial)
                .frame(width: dial, height: dial)
            rightColumn(compact: false)
                .frame(width: colW)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    @ViewBuilder
    private func portraitLayout(W: CGFloat, H: CGFloat, top: CGFloat, bottom: CGFloat) -> some View {
        let dial = max(150, min(W * 0.70, (H - top - bottom - 210) * 0.62, 320))
        VStack(spacing: 16) {
            SpeedDialFace(speed: speedValue, maxScale: maxScale, unit: settings.unit.short, size: dial)
                .frame(width: dial, height: dial)
            HStack(alignment: .top, spacing: 12) {
                leftColumn(compact: true)
                rightColumn(compact: true)
            }
            .frame(maxWidth: min(W - 40, 460))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .padding(.top, top + 46)
        .padding(.bottom, bottom + 54)
    }

    // MARK: - 数据列

    private func leftColumn(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 10 : 14) {
            StatItem(title: "Avg 平均速度",
                     value: String(format: "%.0f", avgValue),
                     unit: settings.unit.short, compact: compact,
                     fill: cardFill, stroke: cardStroke)
            StatItem(title: "Distance 小计里程",
                     value: String(format: "%.1f", distValue),
                     unit: settings.unit.distanceUnit, compact: compact,
                     fill: cardFill, stroke: cardStroke)
            StatItem(title: "Altitude 海拔",
                     value: String(format: "%.0f", loc.altitude),
                     unit: "m", compact: compact,
                     fill: cardFill, stroke: cardStroke)
            gpsStat(compact: compact)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func rightColumn(compact: Bool) -> some View {
        VStack(alignment: compact ? .leading : .trailing, spacing: compact ? 10 : 14) {
            StatItem(title: "Max 最高速度",
                     value: String(format: "%.0f", maxValue),
                     unit: settings.unit.short, compact: compact,
                     fill: cardFill, stroke: cardStroke)
            StatItem(title: "Duration 时长",
                     value: durationText, unit: "", compact: compact,
                     fill: cardFill, stroke: cardStroke)
            gForceCard(compact: compact)
            StatItem(title: "Heading 航向",
                     value: headingText, unit: "", compact: compact,
                     fill: cardFill, stroke: cardStroke)
        }
        .frame(maxWidth: .infinity, alignment: compact ? .leading : .trailing)
    }

    /// 【v2.18.71】G 值强度条（0–2g，含本次峰值刻线）+ 0–100 自动计时摘要
    private func gForceCard(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 4 : 6) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(String(format: "%.2f", stats.gForce))
                    .font(.system(size: compact ? 22 : 30, weight: .semibold))
                    .monospacedDigit()
                    .foregroundColor(.white)
                Text("g")
                    .font(.system(size: compact ? 10 : 13, weight: .medium))
                    .foregroundColor(Color.white.opacity(0.66))
                Spacer()
                if perf.phase == .running {
                    Text(String(format: "%.2fs", perf.elapsed))
                        .font(.system(size: compact ? 10 : 12, weight: .bold))
                        .monospacedDigit()
                        .foregroundColor(Color(red: 0.25, green: 0.95, blue: 0.80))
                }
            }
            Text("G-Force 加速度")
                .font(.system(size: compact ? 10 : 11, weight: .medium))
                .foregroundColor(Color.white.opacity(0.62))
            GeometryReader { bar in
                let w = bar.size.width
                let cur = min(1.0, max(0, stats.gForce / 2.0))
                let peak = min(1.0, max(0, perf.peakG / 2.0))
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.12))
                    if cur > 0.005 {
                        Capsule()
                            .fill(LinearGradient(gradient: Gradient(colors: [
                                Color(red: 0.22, green: 0.88, blue: 0.78),
                                Color(red: 1.0, green: 0.72, blue: 0.22),
                                Color(red: 1.0, green: 0.34, blue: 0.30)
                            ]), startPoint: .leading, endPoint: .trailing))
                            .frame(width: w * cur)
                    }
                    if peak > 0.01 {
                        Rectangle()
                            .fill(Color.white.opacity(0.9))
                            .frame(width: 2, height: 10)
                            .position(x: max(1, min(w - 1, w * peak)), y: 5)
                    }
                }
            }
            .frame(height: 10)
            Text(perf.summaryText)
                .font(.system(size: compact ? 9.5 : 10.5, weight: .medium))
                .monospacedDigit()
                .foregroundColor(Color.white.opacity(0.72))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, compact ? 10 : 12)
        .padding(.vertical, compact ? 6 : 9)
        .background(DataCard(fill: cardFill, stroke: cardStroke))
    }

    private func gpsStat(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 3 : 6) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(gpsText)
                    .font(.system(size: compact ? 20 : 27, weight: .semibold))
                    .foregroundColor(.white)
                SignalBars(level: gpsBars, color: Color(red: 0.37, green: 0.82, blue: 0.65))
            }
            Text("GPS 信号")
                .font(.system(size: compact ? 10 : 12, weight: .medium))
                .foregroundColor(Color.white.opacity(0.5))
        }
        .padding(.horizontal, compact ? 10 : 12)
        .padding(.vertical, compact ? 6 : 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DataCard(fill: cardFill, stroke: cardStroke))
    }

    // MARK: - 顶部状态条

    private var statusBar: some View {
        HStack(spacing: 10) {
            Text(timeText)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(Color(red: 0.10, green: 0.07, blue: 0.02))
                .padding(.horizontal, 11)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color(red: 0.96, green: 0.65, blue: 0.14)))
            SignalBars(level: 4, color: .white)
            Text("5G")
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(.white)
            if loc.hasFix {
                Circle().fill(Color(red: 0.20, green: 0.82, blue: 0.48))
                    .frame(width: 7, height: 7)
            }
            if battery.level >= 0 {
                HStack(spacing: 3) {
                    Text("\(battery.level)%")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white)
                    Image(systemName: battery.charging ? "battery.100.bolt" : "battery.100")
                        .font(.system(size: 14))
                        .foregroundColor(.white)
                }
            }
            clearButton
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(DataCard(fill: cardFill, stroke: cardStroke))
    }

    private var timeText: String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: Date())
    }

    // MARK: - 底部巡航信息

    @ViewBuilder
    private var bottomInfo: some View {
        if let cam = cruise.camera {
            HStack(spacing: 12) {
                Image(systemName: "camera.fill")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(Color(red: 1.0, green: 0.62, blue: 0.18))
                VStack(alignment: .leading, spacing: 2) {
                    Text("前方 \(camDistance(cam.distance))")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white.opacity(0.75))
                    Text(cam.title)
                        .font(.system(size: 16, weight: .heavy))
                        .foregroundColor(.white)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 13).fill(Color.black.opacity(0.55)))
        } else if cruise.isOverSpeed {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                Text("超速 \(Int(loc.speedKmh)) · 限速 \(cruise.effectiveSpeedLimit ?? 0)")
                    .font(.system(size: 14, weight: .heavy)).monospacedDigit()
                Spacer(minLength: 0)
            }
            .foregroundColor(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 13).fill(Color.red.opacity(0.88)))
        } else if let congestion = cruise.congestionText {
            HStack(spacing: 8) {
                Image(systemName: "car.fill")
                Text(congestion)
                    .font(.system(size: 13, weight: .semibold))
                Spacer(minLength: 0)
            }
            .foregroundColor(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 13).fill(Color.black.opacity(0.55)))
        }
    }

    private func camDistance(_ m: Int) -> String {
        m < 1000 ? "\(m) 米" : String(format: "%.1f 公里", Double(m) / 1000.0)
    }
}

// MARK: - 单项数据

private struct StatItem: View {
    let title: String
    let value: String
    let unit: String
    let compact: Bool
    let fill: Color
    let stroke: Color

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 3 : 5) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(.system(size: compact ? 22 : 30, weight: .semibold))
                    .monospacedDigit()
                    .foregroundColor(.white)
                if !unit.isEmpty {
                    Text(unit)
                        .font(.system(size: compact ? 10 : 13, weight: .medium))
                        .foregroundColor(Color.white.opacity(0.66))
                }
            }
            Text(title)
                .font(.system(size: compact ? 10 : 11, weight: .medium))
                .foregroundColor(Color.white.opacity(0.62))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, compact ? 10 : 12)
        .padding(.vertical, compact ? 6 : 9)
        .background(DataCard(fill: fill, stroke: stroke))
    }
}

// MARK: - 数据卡片（实色深底 + 描边 + 阴影，日夜自适应；不依赖系统材质，iOS15 真机可靠）
private struct DataCard: View {
    let fill: Color
    let stroke: Color
    var body: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(fill)
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(stroke, lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.32), radius: 5, x: 0, y: 2)
    }
}

// MARK: - 信号格

private struct SignalBars: View {
    let level: Int
    let color: Color
    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(0..<4) { i in
                RoundedRectangle(cornerRadius: 1)
                    .fill(i < level ? color : Color.white.opacity(0.22))
                    .frame(width: 3, height: 5 + CGFloat(i) * 3.5)
            }
        }
        .frame(height: 16, alignment: .bottom)
    }
}

// MARK: - 米白表盘 + 红针（Canvas 绘制，0–240 对应 135°~405°）

private struct SpeedDialFace: View {
    let speed: Double
    let maxScale: Double
    let unit: String
    let size: CGFloat

    private let startDeg: Double = 135
    private let sweepDeg: Double = 270

    private let faceLight = Color(red: 0.985, green: 0.972, blue: 0.945)
    private let faceDark  = Color(red: 0.900, green: 0.874, blue: 0.816)
    private let ringLight = Color(red: 0.812, green: 0.780, blue: 0.714)
    private let ringDark  = Color(red: 0.659, green: 0.624, blue: 0.549)
    private let tickMajor = Color(red: 0.290, green: 0.267, blue: 0.231)
    private let tickMinor = Color(red: 0.725, green: 0.690, blue: 0.627)
    private let needleRed = Color(red: 0.839, green: 0.157, blue: 0.157)

    var body: some View {
        ZStack {
            // 外金属环 + 米白盘面：用稳定的 SwiftUI Shape fill，规避 Canvas gradient 签名差异（iOS 15）
            Circle()
                .fill(LinearGradient(gradient: Gradient(colors: [ringLight, ringDark]),
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.96, height: size * 0.96)
            Circle()
                .fill(RadialGradient(gradient: Gradient(colors: [faceLight, faceDark]),
                                     center: .init(x: 0.5, y: 0.42),
                                     startRadius: 0, endRadius: size * 0.52))
                .frame(width: size * 0.925, height: size * 0.925)
                .overlay(Circle().stroke(Color.white.opacity(0.55), lineWidth: size * 0.005)
                            .frame(width: size * 0.925, height: size * 0.925))

            Canvas { ctx, sz in
                let s = min(sz.width, sz.height)
                let k = s / 400
                let c = CGPoint(x: sz.width / 2, y: sz.height / 2)

                // 刻度：每 10 一细线，每 40 一粗线（纯色描边）
                for i in 0...24 {
                    let v = Double(i) * 10
                    let ang = startDeg + v / max(1, maxScale) * sweepDeg
                    let major = i % 4 == 0
                    let ro: CGFloat = major ? 92.5*k : 98*k
                    let ri: CGFloat = major ? 81.2*k : 90*k
                    var seg = Path()
                    seg.move(to: polar(c, ro, ang))
                    seg.addLine(to: polar(c, ri, ang))
                    ctx.stroke(seg,
                               with: .color(major ? tickMajor : tickMinor),
                               style: StrokeStyle(lineWidth: (major ? 3.2 : 1.7) * k, lineCap: .round))
                }

                // 指针（带轻微阴影）
                let frac = max(0, min(1, speed / max(1, maxScale)))
                let ang = startDeg + frac * sweepDeg
                var needle = Path()
                needle.move(to: polar(c, -14*k, ang))
                needle.addLine(to: polar(c, 150*k, ang))
                ctx.stroke(needle, with: .color(Color.black.opacity(0.22)),
                           style: StrokeStyle(lineWidth: 6*k, lineCap: .round))
                ctx.stroke(needle, with: .color(needleRed),
                           style: StrokeStyle(lineWidth: 3.6*k, lineCap: .round))

                // 中心轴帽
                let hubO = Path(ellipseIn: CGRect(x: c.x - 9*k, y: c.y - 9*k, width: 18*k, height: 18*k))
                ctx.fill(hubO, with: .color(needleRed))
                let hubI = Path(ellipseIn: CGRect(x: c.x - 4*k, y: c.y - 4*k, width: 8*k, height: 8*k))
                ctx.fill(hubI, with: .color(faceLight))
            }

            // 刻度数字（0/40/…/240 依 maxScale 比例）
            ForEach(0...6, id: \.self) { i in
                let ang = startDeg + Double(i) / 6 * sweepDeg
                let r = 128 * (size / 400)
                Text("\(Int(maxScale * Double(i) / 6))")
                    .font(.system(size: max(9, size * 0.055), weight: .semibold))
                    .foregroundColor(tickMajor)
                    .position(polar(CGPoint(x: size/2, y: size/2), r, ang))
            }

            // 中央大数字 + 单位（偏下，避开指针轴帽）
            VStack(spacing: 0) {
                Text(String(format: "%.0f", speed))
                    .font(.system(size: size * 0.205, weight: .bold))
                    .monospacedDigit()
                    .foregroundColor(Color(red: 0.086, green: 0.082, blue: 0.075))
                Text(unit)
                    .font(.system(size: max(8, size * 0.036), weight: .semibold))
                    .foregroundColor(Color(red: 0.54, green: 0.51, blue: 0.46))
            }
            .position(x: size / 2, y: size * 0.60)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.45), radius: 14, y: 8)
    }

    private func polar(_ c: CGPoint, _ r: CGFloat, _ deg: Double) -> CGPoint {
        let a = deg * .pi / 180
        return CGPoint(x: c.x + r * CGFloat(cos(a)), y: c.y + r * CGFloat(sin(a)))
    }
}
