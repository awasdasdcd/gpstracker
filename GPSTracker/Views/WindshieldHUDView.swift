import SwiftUI
import UIKit

/// 【v2.18.65 / v2.18.66】挡风玻璃 HUD（参考 simpleHUD / Speedra / AeroDash）：
/// 纯黑底 + 单个超粗大字，放仪表台经前挡玻璃反射读数。
/// 按 Speedra 1.3 的实车经验去掉表盘弧线、单位与装饰 —— 夹层玻璃会双重反射，
/// 细线会产生重影，而宽厚大字能"吃掉"自身重影保持可读。
/// v2.18.66 增加：镜像/正读切换、琥珀/冷绿夜间配色、字号与垂直位置、可选限速角标、
/// 亮度持久化恢复（进程被系统杀掉后下次打开不会一直满屏亮）。
/// 进入时屏幕常亮 + 亮度拉满，退出恢复原值；iOS 15 全兼容。
struct WindshieldHUDView: View {
    @EnvironmentObject var loc: LocationService
    @EnvironmentObject var cruise: CruiseService
    @EnvironmentObject var settings: AppSettings

    var onExit: () -> Void

    @State private var savedBrightness: CGFloat = 0.5
    @State private var savedIdleTimer: Bool = false
    @State private var hasSaved = false

    private static let brightnessKey = "gpstracker.hudSavedBrightness"

    private var displaySpeed: Double {
        settings.unit.value(fromKmh: loc.speedKmh)
    }

    /// 只在异常/弱信号时给一行小字，正常行驶零干扰（异常前置）
    private var statusNote: String {
        if loc.isCompensating { return "弱信号 · 速度推算中" }
        if !loc.hasFix || loc.signalLevel == .none { return "搜索卫星中…" }
        if loc.signalLevel == .weak { return "GPS 弱 · 精度 ±\(Int(loc.accuracy)) m" }
        return ""
    }

    /// 超速强制红色；否则按用户配色（纯白/琥珀/冷绿）
    private var numberColor: Color {
        cruise.isOverSpeed ? Color(red: 1.0, green: 0.24, blue: 0.24) : settings.hudPrimaryColor
    }

    var body: some View {
        GeometryReader { geo in
            let W = geo.size.width
            let H = geo.size.height
            let sizeFactor: CGFloat = [0.82, 1.0, 1.18][min(max(settings.hudSizeStep, 0), 2)]
            let fontSize = min(W * 0.72, H * 0.78) * sizeFactor

            ZStack {
                Color.black.ignoresSafeArea()

                // 大字：镜像模式水平翻转，经挡风玻璃反射即为正读；
                // 支架竖立直视时关镜像，避免自己看反。
                Text(String(format: "%.0f", displaySpeed))
                    .font(.system(size: max(64, fontSize), weight: .heavy))
                    .monospacedDigit()
                    .foregroundColor(numberColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.35)
                    .scaleEffect(x: settings.hudMirrorText ? -1 : 1, y: 1)
                    .frame(width: W, height: H)
                    .offset(y: H * CGFloat(settings.hudVerticalOffset))
                    .allowsHitTesting(false)

                // 顶部轻量控制条与提示不镜像，避免重影
                VStack {
                    HStack(spacing: 6) {
                        // 限速小角标默认关；开启后超速前置红字
                        if settings.hudShowLimit, let limit = cruise.effectiveSpeedLimit, limit > 0 {
                            Text(cruise.isOverSpeed
                                 ? "超速 · 限 \(limit)"
                                 : "限 \(limit)")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(cruise.isOverSpeed
                                                 ? Color(red: 1.0, green: 0.32, blue: 0.32)
                                                 : Color.white.opacity(0.60))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(Color.white.opacity(0.09)))
                        }
                        Spacer()
                        hudButton(settings.hudMirrorText ? "已镜像" : "正读") {
                            settings.hudMirrorText.toggle()
                        }
                        hudButton(hudColorLabel) {
                            settings.hudColorMode = (settings.hudColorMode + 1) % 3
                        }
                        hudButton(["标准", "大", "特大"][min(max(settings.hudSizeStep, 0), 2)]) {
                            settings.hudSizeStep = (settings.hudSizeStep + 1) % 3
                        }
                        hudButton("退出") { onExit() }
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 10)

                    Spacer()
                    if !statusNote.isEmpty {
                        Text(statusNote)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.orange.opacity(0.9))
                            .padding(.bottom, 20)
                    }
                }
            }
        }
        .ignoresSafeArea()
        .onAppear(perform: enterHUD)
        .onDisappear(perform: leaveHUD)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            UIApplication.shared.isIdleTimerDisabled = true
            UIScreen.main.brightness = 1.0
        }
    }

    private var hudColorLabel: String {
        switch settings.hudColorMode {
        case 1: return "琥珀"
        case 2: return "冷绿"
        default: return "纯白"
        }
    }

    private func hudButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.white.opacity(0.62))
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.white.opacity(0.10)))
        }
        .buttonStyle(.plain)
    }

    private func enterHUD() {
        if !hasSaved {
            savedBrightness = UIScreen.main.brightness
            savedIdleTimer = UIApplication.shared.isIdleTimerDisabled
            hasSaved = true
            // 落盘原亮度：若 App 在 HUD 中被系统杀掉，下次启动 RootView 可恢复
            UserDefaults.standard.set(Double(savedBrightness), forKey: Self.brightnessKey)
            UserDefaults.standard.set(true, forKey: "gpstracker.hudWasActive")
        }
        UIApplication.shared.isIdleTimerDisabled = true
        UIScreen.main.brightness = 1.0
    }

    private func leaveHUD() {
        if hasSaved {
            UIApplication.shared.isIdleTimerDisabled = savedIdleTimer
            UIScreen.main.brightness = savedBrightness
            UserDefaults.standard.removeObject(forKey: Self.brightnessKey)
            UserDefaults.standard.set(false, forKey: "gpstracker.hudWasActive")
            hasSaved = false
        }
    }

    /// 进程异常退出后的亮度兜底恢复（供 RootView.onAppear 调用）
    static func recoverIfInterrupted(settings: AppSettings) {
        let d = UserDefaults.standard
        guard d.bool(forKey: "gpstracker.hudWasActive") else { return }
        if let b = d.object(forKey: brightnessKey) as? Double {
            UIScreen.main.brightness = CGFloat(min(max(b, 0.05), 1.0))
            d.removeObject(forKey: brightnessKey)
        }
        d.set(false, forKey: "gpstracker.hudWasActive")
        settings.hudMirrorEnabled = false
    }
}
