import SwiftUI

/// 【v2.18.14】Speed 行车电脑 HUD —— 用于地图页（tab == .map）
///
/// 数据分散贴到地图四周边缘，中间完全留给地图（去掉圆表盘）。
/// v2.18.14 改进（基于实机截图反馈）：
/// 1) 每个数据块套「毛玻璃卡片」——模糊底 + 细描边 + 投影，浅色地图上白字也清晰；
/// 2) 日夜模式：跟随 App 地图的日夜判断（本地时间/强制夜间），日间深色磨砂、夜间更透；
/// 3) 完整避让四边安全区，横屏刘海在左右两侧也避开（leading/trailing inset）；
/// 4) 纯 SwiftUI + Canvas，不引入 UIViewRepresentable，iOS 15 首帧不触发 swift_dynamicCast 崩溃。
struct SpeedComputerView: View {
    @EnvironmentObject var loc: LocationService
    @EnvironmentObject var stats: MotionStats
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var cruise: CruiseService
    @ObservedObject private var battery = BatteryMonitor.shared
    /// 一键清零后的短暂反馈
    @State private var showCleared = false

    /// 是否夜间：跟随 App 地图同一套判断（强制夜间 或 本地时间 18-6 点）
    private var isNight: Bool {
        if settings.forceNightMap { return true }
        let h = Calendar.current.component(.hour, from: Date())
        return h >= 18 || h < 6
    }

    /// 卡片配色（日夜自适应）——实色深色底，保证浅色地图上白字清晰
    private var cardFill: Color {
        isNight ? Color.black.opacity(0.55) : Color.black.opacity(0.62)
    }
    private var cardStroke: Color {
        isNight ? Color.white.opacity(0.22) : Color.white.opacity(0.28)
    }
    private var labelColor: Color { Color.white.opacity(0.62) }
    private var titleColor: Color { Color.white.opacity(0.92) }

    var body: some View {
        GeometryReader { geo in
            let W = geo.size.width
            let H = geo.size.height
            let landscape = W > H
            let st = geo.safeAreaInsets.top
            let sb = geo.safeAreaInsets.bottom
            // 横屏刘海在左右两侧，必须避让 leading/trailing
            let sl = geo.safeAreaInsets.leading
            let sr = geo.safeAreaInsets.trailing

            ZStack {
                // 顶部状态条：靠左，避开刘海与右上角「导航」悬浮按钮
                statusBar
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.leading, max(sl, landscape ? 16 : 14) + 8)
                    .padding(.top, st + 6)
                    .allowsHitTesting(false)

                if landscape {
                    landscapeLayout(W: W, H: H, top: st, bottom: sb, left: sl, right: sr)
                } else {
                    portraitLayout(W: W, H: H, top: st, bottom: sb, left: sl, right: sr)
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
                        .foregroundColor(titleColor)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(DataCard(fill: cardFill, stroke: cardStroke))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.leading, sl + 16)
                .padding(.trailing, sr + 16)
                .padding(.bottom, sb + (landscape ? 12 : 52))
                .allowsHitTesting(false)

                // 【v2.18.17】一键清零按钮：独立可点击，放在顶部状态条右侧、导航钮左边，
                // 避开右上角「导航」胶囊按钮。点击重置本次行程统计。
                clearButton
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .padding(.trailing, sr + (landscape ? 118 : 16))
                    .padding(.top, st + 6)
            }
            // 注意：不在最外层统一关闭 hitTesting，否则清零按钮也无法点击。
            // 改为各展示组件各自 .allowsHitTesting(false)，地图手势正常透传，仅按钮可点。
        }
    }

    // MARK: - 一键清零按钮（可点击，独立于 HUD 的触摸透传）

    private var clearButton: some View {
        Button {
            stats.reset()
            withAnimation(.easeOut(duration: 0.15)) { showCleared = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                withAnimation(.easeOut(duration: 0.2)) { showCleared = false }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: showCleared ? "checkmark.circle.fill" : "arrow.counterclockwise.circle.fill")
                    .font(.system(size: 15, weight: .semibold))
                Text(showCleared ? "已清零" : "清零")
                    .font(.system(size: 12, weight: .bold))
            }
            .foregroundColor(showCleared ? Color(red: 0.35, green: 0.9, blue: 0.6) : .white)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(DataCard(fill: cardFill, stroke: cardStroke))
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

    private var accuracyText: String {
        guard loc.hasFix else { return "--" }
        return String(format: "±%.0f m", min(999, max(0, loc.accuracy)))
    }

    private var coordText: String {
        guard loc.hasFix else { return "--" }
        return String(format: "%.4f, %.4f", loc.latitude, loc.longitude)
    }

    private var roadText: String {
        let r = cruise.currentRoad.trimmingCharacters(in: .whitespacesAndNewlines)
        return r.isEmpty ? "--" : r
    }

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

    // MARK: - 布局（四边安全区全避让）

    @ViewBuilder
    private func landscapeLayout(W: CGFloat, H: CGFloat, top: CGFloat, bottom: CGFloat, left: CGFloat, right: CGFloat) -> some View {
        // 【v2.18.17】横屏高度有限（~500px），必须用紧凑档：compact=true 小字 + 隐藏次要项，
        // 顶部给状态条留位，底部给标签栏留位；这样左右两列都能完整显示不被截断。
        let sidePad = max(left, 16) + 6
        let sidePadR = max(right, 16) + 6
        HStack(alignment: .top, spacing: 0) {
            leftColumn(compact: true, landscape: true)
                .frame(width: min(W * 0.29, 200), alignment: .leading)
            Spacer(minLength: 0)
            rightColumn(compact: true, landscape: true)
                .frame(width: min(W * 0.29, 200), alignment: .trailing)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.leading, sidePad)
        .padding(.trailing, sidePadR)
        .padding(.top, top + 44)
        .padding(.bottom, bottom + 8)
    }

    @ViewBuilder
    private func portraitLayout(W: CGFloat, H: CGFloat, top: CGFloat, bottom: CGFloat, left: CGFloat, right: CGFloat) -> some View {
        let sidePad = max(left, 12) + 4
        let sidePadR = max(right, 12) + 4
        HStack(alignment: .top, spacing: 0) {
            leftColumn(compact: true, landscape: false)
                .frame(width: (W - sidePad - sidePadR) * 0.47, alignment: .leading)
            Spacer(minLength: 0)
            rightColumn(compact: true, landscape: false)
                .frame(width: (W - sidePad - sidePadR) * 0.47, alignment: .trailing)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.leading, sidePad)
        .padding(.trailing, sidePadR)
        .padding(.top, top + 50)
        .padding(.bottom, bottom + 54)
    }

    // MARK: - 数据列

    private func leftColumn(compact: Bool, landscape: Bool) -> some View {
        VStack(alignment: .leading, spacing: landscape ? 7 : (compact ? 10 : 12)) {
            currentSpeed(compact: compact, landscape: landscape)
            groupLabel("TRIP 行车", compact: compact)
            StatItem(title: "Avg 平均速度", value: String(format: "%.0f", avgValue),
                     unit: settings.unit.short, compact: compact,
                     fill: cardFill, stroke: cardStroke, titleColor: titleColor, labelColor: labelColor)
            StatItem(title: "Max 最高速度", value: String(format: "%.0f", maxValue),
                     unit: settings.unit.short, compact: compact,
                     fill: cardFill, stroke: cardStroke, titleColor: titleColor, labelColor: labelColor)
            StatItem(title: "Distance 小计里程", value: String(format: "%.1f", distValue),
                     unit: settings.unit.distanceUnit, compact: compact,
                     fill: cardFill, stroke: cardStroke, titleColor: titleColor, labelColor: labelColor)
            // 行驶时长：横屏空间紧张时隐藏（次要项），竖屏保留
            if !landscape {
                StatItem(title: "Duration 行驶时长", value: durationText, unit: "", compact: compact,
                         fill: cardFill, stroke: cardStroke, titleColor: titleColor, labelColor: labelColor)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .allowsHitTesting(false)
    }

    private func rightColumn(compact: Bool, landscape: Bool) -> some View {
        VStack(alignment: compact ? .leading : .trailing, spacing: landscape ? 7 : (compact ? 10 : 12)) {
            limitChip(compact: compact)
            groupLabel("GPS 定位 · 环境", compact: compact, trailing: true)
            StatItem(title: "Altitude 海拔", value: String(format: "%.0f", loc.altitude),
                     unit: "m", compact: compact, alignTrailing: !compact,
                     fill: cardFill, stroke: cardStroke, titleColor: titleColor, labelColor: labelColor)
            StatItem(title: "Heading 航向", value: headingText, unit: "", compact: compact, alignTrailing: !compact,
                     fill: cardFill, stroke: cardStroke, titleColor: titleColor, labelColor: labelColor)
            // G-Force：横屏空间紧张时隐藏（次要项），竖屏保留
            if !landscape {
                StatItem(title: "G-Force 加速度", value: String(format: "%.2f", stats.gForce),
                         unit: "g", compact: compact, alignTrailing: !compact,
                         fill: cardFill, stroke: cardStroke, titleColor: titleColor, labelColor: labelColor)
            }
            gpsStat(compact: compact)
            StatItem(title: "Accuracy 定位精度", value: accuracyText, unit: "", compact: compact, alignTrailing: !compact,
                     fill: cardFill, stroke: cardStroke, titleColor: titleColor, labelColor: labelColor)
            // 坐标：仅竖屏显示（横屏已隐藏，避免溢出）
            if compact && !landscape {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Coordinates 坐标")
                        .font(.system(size: 9, weight: .medium)).foregroundColor(labelColor)
                    Text(coordText)
                        .font(.system(size: 11, weight: .medium)).monospacedDigit()
                        .foregroundColor(titleColor)
                }
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(DataCard(fill: cardFill, stroke: cardStroke))
            }
        }
        .frame(maxWidth: .infinity, alignment: compact ? .leading : .trailing)
        .allowsHitTesting(false)
    }

    private func currentSpeed(compact: Bool, landscape: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 2 : 4) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(String(format: "%.0f", speedValue))
                    .font(.system(size: landscape ? 40 : (compact ? 48 : 68), weight: .bold))
                    .monospacedDigit()
                    .foregroundColor(.white)
                Text(settings.unit.short)
                    .font(.system(size: landscape ? 12 : (compact ? 14 : 18), weight: .semibold))
                    .foregroundColor(Color.white.opacity(0.72))
            }
            Text("SPEED 当前车速")
                .font(.system(size: compact ? 10 : 12, weight: .semibold))
                .foregroundColor(Color(red: 1.0, green: 0.78, blue: 0.28))
        }
        .padding(.horizontal, landscape ? 10 : (compact ? 12 : 16))
        .padding(.vertical, landscape ? 6 : (compact ? 8 : 12))
        .background(DataCard(fill: isNight ? Color.black.opacity(0.6) : Color.black.opacity(0.68), stroke: cardStroke))
    }

    private func groupLabel(_ text: String, compact: Bool, trailing: Bool = false) -> some View {
        Text(text)
            .font(.system(size: compact ? 9 : 11, weight: .bold))
            .foregroundColor(Color(red: 0.45, green: 0.92, blue: 0.72))
            .kerning(1.2)
            .frame(maxWidth: .infinity, alignment: trailing ? .trailing : .leading)
            .padding(.horizontal, 4)
            .padding(.vertical, 3)
            .background(DataCard(fill: cardFill, stroke: cardStroke))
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
            .background(RoundedRectangle(cornerRadius: 11).fill(Color.red.opacity(0.86)))
            .overlay(RoundedRectangle(cornerRadius: 11).stroke(Color.white.opacity(0.25), lineWidth: 0.8))
        }
    }

    private func gpsStat(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 3 : 6) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(gpsText)
                    .font(.system(size: compact ? 20 : 25, weight: .semibold))
                    .foregroundColor(.white)
                SignalBars(level: gpsBars, color: Color(red: 0.45, green: 0.92, blue: 0.72))
            }
            Text("GPS 信号")
                .font(.system(size: compact ? 10 : 11, weight: .medium))
                .foregroundColor(labelColor)
        }
        .padding(.horizontal, compact ? 10 : 12)
        .padding(.vertical, compact ? 6 : 8)
        .background(DataCard(fill: cardFill, stroke: cardStroke))
    }

    // MARK: - 顶部状态条

    private var statusBar: some View {
        HStack(spacing: 8) {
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
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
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
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(DataCard(fill: cardFill, stroke: cardStroke))
        } else if cruise.isOverSpeed {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                Text("超速 \(Int(loc.speedKmh)) · 限速 \(cruise.speedLimit ?? 0)")
                    .font(.system(size: 14, weight: .heavy)).monospacedDigit()
                Spacer(minLength: 0)
            }
            .foregroundColor(.white)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 13).fill(Color.red.opacity(0.9)))
        } else if let congestion = cruise.congestionText {
            HStack(spacing: 8) {
                Image(systemName: "car.fill")
                Text(congestion)
                    .font(.system(size: 13, weight: .semibold))
                Spacer(minLength: 0)
            }
            .foregroundColor(.white)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(DataCard(fill: cardFill, stroke: cardStroke))
        }
    }

    private func camDistance(_ m: Int) -> String {
        m < 1000 ? "\(m) 米" : String(format: "%.1f 公里", Double(m) / 1000.0)
    }
}

// MARK: - 数据卡片（实色深色磨砂底 + 描边 + 投影，日夜自适应）
//
// 【v2.18.16】修复"真机透明、没效果"：
// 旧版用 .fill(.ultraThinMaterial) 打底，iOS15 真机上叠在地图(UIKit)视图上时材质渲染不可靠，
// 深色 overlay 被冲淡成全透明，白字直接压在浅色地图上看不清。
// 改为纯实色半透明深色底——不依赖任何系统材质，任何系统版本都 100% 可见。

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
            .shadow(color: .black.opacity(0.35), radius: 5, x: 0, y: 2)
    }
}

// MARK: - 单项数据

private struct StatItem: View {
    let title: String
    let value: String
    let unit: String
    let compact: Bool
    var alignTrailing: Bool = false
    let fill: Color
    let stroke: Color
    let titleColor: Color
    let labelColor: Color

    var body: some View {
        VStack(alignment: alignTrailing ? .trailing : .leading, spacing: compact ? 2 : 4) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(.system(size: compact ? 21 : 25, weight: .semibold))
                    .monospacedDigit()
                    .foregroundColor(titleColor)
                if !unit.isEmpty {
                    Text(unit)
                        .font(.system(size: compact ? 10 : 12, weight: .medium))
                        .foregroundColor(labelColor)
                }
            }
            Text(title)
                .font(.system(size: compact ? 10 : 11, weight: .medium))
                .foregroundColor(labelColor)
        }
        .frame(maxWidth: .infinity, alignment: alignTrailing ? .trailing : .leading)
        .padding(.horizontal, compact ? 10 : 12)
        .padding(.vertical, compact ? 6 : 8)
        .background(DataCard(fill: fill, stroke: stroke))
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
                    .fill(i < level ? color : Color.white.opacity(0.28))
                    .frame(width: 3, height: 5 + CGFloat(i) * 3.5)
            }
        }
        .frame(height: 16, alignment: .bottom)
    }
}
