import SwiftUI

/// 【v2.18.12】Speed 行车电脑 HUD —— 用于地图页（tab == .map）
///
/// 数据分散贴到地图四周边缘，中间完全留给地图（去掉了圆表盘）。
/// 设计要点：
/// 1) 全屏 GeometryReader，用 safeAreaInsets.top/bottom 避开刘海与底部 Home 区；
/// 2) 当前车速放大置于左上，其余数据左右分列贴边，中间留空给地图；
/// 3) 顶部状态条靠左、底部电子眼居中，避开导航悬浮钮/缩放控件/标签栏；
/// 4) 纯 SwiftUI 绘制，不引入 UIViewRepresentable，iOS 15 上不会触发
///    PlatformViewHost.updateEnvironment 的 swift_dynamicCast 崩溃。
struct SpeedComputerView: View {
    @EnvironmentObject var loc: LocationService
    @EnvironmentObject var stats: MotionStats
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var cruise: CruiseService
    @ObservedObject private var battery = BatteryMonitor.shared

    var body: some View {
        GeometryReader { geo in
            let W = geo.size.width
            let H = geo.size.height
            let landscape = W > H
            let st = geo.safeAreaInsets.top
            let sb = geo.safeAreaInsets.bottom

            ZStack {
                // 顶部状态条：靠左，避开 RootView 右上角的「导航」悬浮按钮
                statusBar
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.leading, landscape ? 20 : 16)
                    .padding(.top, st + 4)

                if landscape {
                    landscapeLayout(W: W, H: H, top: st, bottom: sb)
                } else {
                    portraitLayout(W: W, H: H, top: st, bottom: sb)
                }

                // 底部：当前道路 + 巡航提示（电子眼/超速/拥堵）
                VStack(spacing: 6) {
                    bottomInfo
                    if cruise.currentRoad.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false {
                        HStack(spacing: 5) {
                            Image(systemName: "map.fill")
                                .font(.system(size: 11))
                            Text(roadText)
                                .font(.system(size: 12, weight: .semibold))
                            Spacer(minLength: 0)
                        }
                        .foregroundColor(Color.white.opacity(0.92))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.5)))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.horizontal, 16)
                .padding(.bottom, sb + (landscape ? 10 : 52))
            }
            // 【不遮挡】HUD 全部为展示信息，触摸透传给底层地图（拖动/缩放手势照常可用），
            // 且不与 RootView 的导航/设置悬浮按钮争抢触摸。
            .allowsHitTesting(false)
        }
    }

    // MARK: - 数据（均来自现有服务，无新增传感器副作用）

    private var speedValue: Double { settings.unit.value(fromKmh: loc.speedKmh) }
    private var maxScale: Double { settings.unit == .kmh ? 240 : 150 }
    private var avgValue: Double { settings.unit.value(fromKmh: stats.avgSpeed) }
    private var maxValue: Double { settings.unit.value(fromKmh: stats.maxSpeed) }
    private var distValue: Double { settings.unit.distance(fromKm: stats.distanceKm) }

    private var durationText: String {
        let t = Int(max(0, stats.duration))
        if t >= 3600 { return String(format: "%d:%02d:%02d", t / 3600, (t / 60) % 60, t % 60) }
        return String(format: "%d:%02d", t / 60, t % 60)
    }

    /// 航向：度数 + 八方位缩写，静止时锁零显示 --
    private var headingText: String {
        guard loc.speedKmh > 1 else { return "--" }
        let names = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        let h = ((loc.heading.truncatingRemainder(dividingBy: 360)) + 360).truncatingRemainder(dividingBy: 360)
        let dir = names[Int((h / 45).rounded()) % 8]
        return String(format: "%.0f°", h) + " " + dir
    }

    /// 定位精度（水平误差半径，米）；无定位时 --
    private var accuracyText: String {
        guard loc.hasFix else { return "--" }
        return String(format: "±%.0f m", min(999, max(0, loc.accuracy)))
    }

    /// 经纬度坐标（6 位小数约 0.1m，取 4 位约 11m 足够显示）
    private var coordText: String {
        guard loc.hasFix else { return "--" }
        return String(format: "%.4f, %.4f", loc.latitude, loc.longitude)
    }

    /// 当前道路（巡航服务提供，未开启时为空）
    private var roadText: String {
        let r = cruise.currentRoad.trimmingCharacters(in: .whitespacesAndNewlines)
        return r.isEmpty ? "--" : r
    }

    /// 限速值（巡航服务提供）
    private var speedLimitText: String {
        guard let l = cruise.speedLimit, l > 0 else { return "--" }
        return "\(l)"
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
        // 数据分散到左右边缘，中间完全留给地图；右侧底部给缩放/设置控件留位
        HStack(alignment: .top, spacing: 0) {
            leftColumn(compact: false)
                .frame(width: min(W * 0.30, 210), alignment: .leading)
            Spacer(minLength: 0)
            rightColumn(compact: false)
                .frame(width: min(W * 0.30, 210), alignment: .trailing)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.leading, 18)
        .padding(.trailing, 18)
        .padding(.top, top + 48)
        // 右侧数据贴右后下移，避免与右上角导航悬浮按钮重叠
        .padding(.bottom, bottom + 8)
    }

    @ViewBuilder
    private func portraitLayout(W: CGFloat, H: CGFloat, top: CGFloat, bottom: CGFloat) -> some View {
        // 竖屏：数据贴左右两侧边缘，中间留给地图
        HStack(alignment: .top, spacing: 0) {
            leftColumn(compact: true)
                .frame(width: (W - 36) * 0.46, alignment: .leading)
            Spacer(minLength: 0)
            rightColumn(compact: true)
                .frame(width: (W - 36) * 0.46, alignment: .trailing)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.horizontal, 18)
        .padding(.top, top + 52)
        .padding(.bottom, bottom + 54)
    }

    // MARK: - 数据列

    private func leftColumn(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 12 : 14) {
            // 当前车速：去表盘后作为主数据显示，左上角醒目大号
            currentSpeed(compact: compact)
            // 行车数据组
            groupLabel("TRIP 行车", compact: compact)
            StatItem(title: "Avg 平均速度",
                     value: String(format: "%.0f", avgValue),
                     unit: settings.unit.short, compact: compact)
            StatItem(title: "Max 最高速度",
                     value: String(format: "%.0f", maxValue),
                     unit: settings.unit.short, compact: compact)
            StatItem(title: "Distance 小计里程",
                     value: String(format: "%.1f", distValue),
                     unit: settings.unit.distanceUnit, compact: compact)
            StatItem(title: "Duration 行驶时长",
                     value: durationText, unit: "", compact: compact)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func rightColumn(compact: Bool) -> some View {
        VStack(alignment: compact ? .leading : .trailing, spacing: compact ? 12 : 14) {
            // 限速醒目（有数据时）
            limitChip(compact: compact)
            // 定位/环境数据组
            groupLabel("GPS 定位 · 环境", compact: compact, trailing: true)
            StatItem(title: "Altitude 海拔",
                     value: String(format: "%.0f", loc.altitude),
                     unit: "m", compact: compact)
            StatItem(title: "Heading 航向",
                     value: headingText, unit: "", compact: compact)
            StatItem(title: "G-Force 加速度",
                     value: String(format: "%.2f", stats.gForce),
                     unit: "g", compact: compact)
            gpsStat(compact: compact)
            StatItem(title: "Accuracy 定位精度",
                     value: accuracyText, unit: "", compact: compact)
            // 经纬度小字：竖屏空间充足时显示，横屏隐藏避免溢出/贴底
            if compact {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Coordinates 坐标")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(Color.white.opacity(0.45))
                    Text(coordText)
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundColor(Color.white.opacity(0.82))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: compact ? .leading : .trailing)
    }

    private func currentSpeed(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 2 : 4) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(String(format: "%.0f", speedValue))
                    .font(.system(size: compact ? 52 : 76, weight: .bold))
                    .monospacedDigit()
                    .foregroundColor(.white)
                Text(settings.unit.short)
                    .font(.system(size: compact ? 15 : 20, weight: .semibold))
                    .foregroundColor(Color.white.opacity(0.7))
            }
            Text("SPEED 当前车速")
                .font(.system(size: compact ? 11 : 13, weight: .medium))
                .foregroundColor(Color(red: 0.96, green: 0.65, blue: 0.14))
        }
        .shadow(color: .black.opacity(0.7), radius: 6, y: 2)
    }

    private func groupLabel(_ text: String, compact: Bool, trailing: Bool = false) -> some View {
        Text(text)
            .font(.system(size: compact ? 9 : 11, weight: .bold))
            .foregroundColor(Color(red: 0.37, green: 0.82, blue: 0.65).opacity(0.9))
            .kerning(1.2)
            .frame(maxWidth: .infinity, alignment: trailing ? .trailing : .leading)
            .padding(.top, 2)
    }

    @ViewBuilder
    private func limitChip(compact: Bool) -> some View {
        if let l = cruise.speedLimit, l > 0 {
            HStack(spacing: 8) {
                Image(systemName: "speedometer")
                    .font(.system(size: compact ? 16 : 20, weight: .bold))
                Text("限速 \(speedLimitText)")
                    .font(.system(size: compact ? 16 : 22, weight: .heavy))
                    .monospacedDigit()
                Spacer(minLength: 0)
            }
            .foregroundColor(.white)
            .padding(.horizontal, compact ? 10 : 14)
            .padding(.vertical, compact ? 6 : 9)
            .background(RoundedRectangle(cornerRadius: 11).fill(Color.red.opacity(0.82)))
        }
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
                .foregroundColor(Color.white.opacity(0.45))
        }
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
        }
        .shadow(color: .black.opacity(0.6), radius: 4, y: 1)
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
                Text("超速 \(Int(loc.speedKmh)) · 限速 \(cruise.speedLimit ?? 0)")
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

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 3 : 6) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(.system(size: compact ? 22 : 27, weight: .semibold))
                    .monospacedDigit()
                    .foregroundColor(.white)
                if !unit.isEmpty {
                    Text(unit)
                        .font(.system(size: compact ? 10 : 12, weight: .medium))
                        .foregroundColor(Color.white.opacity(0.58))
                }
            }
            Text(title)
                .font(.system(size: compact ? 10 : 11, weight: .medium))
                .foregroundColor(Color.white.opacity(0.45))
        }
        .shadow(color: .black.opacity(0.65), radius: 4, y: 1)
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
