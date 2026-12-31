import SwiftUI
import UIKit

/// 【v2.18.65】挡风玻璃 HUD（参考 simpleHUD / Speedra / AeroDash）：
/// 纯黑底 + 单个超粗大字 + 水平镜像，放仪表台经前挡玻璃反射读数。
/// 按 Speedra 1.3 的实车经验去掉表盘弧线、单位与装饰 —— 夹层玻璃会双重反射，
/// 细线会产生重影，而宽厚大字能"吃掉"自身重影保持可读。
/// 进入时屏幕常亮 + 亮度拉满，退出恢复原值；iOS 15 全兼容。
struct WindshieldHUDView: View {
    @EnvironmentObject var loc: LocationService
    @EnvironmentObject var cruise: CruiseService
    @EnvironmentObject var settings: AppSettings

    var onExit: () -> Void

    @State private var savedBrightness: CGFloat = 0.5
    @State private var savedIdleTimer: Bool = false
    @State private var hasSaved = false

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

    var body: some View {
        GeometryReader { geo in
            let W = geo.size.width
            let H = geo.size.height
            let fontSize = min(W * 0.72, H * 0.78)

            ZStack {
                Color.black.ignoresSafeArea()

                // 镜像大字：水平翻转后经挡风玻璃反射即为正读
                Text(String(format: "%.0f", displaySpeed))
                    .font(.system(size: max(72, fontSize), weight: .heavy))
                    .monospacedDigit()
                    .foregroundColor(cruise.isOverSpeed ? Color(red: 1.0, green: 0.24, blue: 0.24) : .white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .scaleEffect(x: -1, y: 1)
                    .frame(width: W, height: H)
                    .allowsHitTesting(false)

                // 异常提示与退出按钮不镜像，避免重影
                VStack {
                    HStack {
                        Spacer()
                        Button(action: onExit) {
                            Text("退出 HUD")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.white.opacity(0.62))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(Color.white.opacity(0.10)))
                        }
                        .buttonStyle(.plain)
                        .padding(.trailing, 16)
                        .padding(.top, 10)
                    }
                    Spacer()
                    if !statusNote.isEmpty {
                        Text(statusNote)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.orange.opacity(0.9))
                            .padding(.bottom, 22)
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

    private func enterHUD() {
        if !hasSaved {
            savedBrightness = UIScreen.main.brightness
            savedIdleTimer = UIApplication.shared.isIdleTimerDisabled
            hasSaved = true
        }
        UIApplication.shared.isIdleTimerDisabled = true
        UIScreen.main.brightness = 1.0
    }

    private func leaveHUD() {
        UIApplication.shared.isIdleTimerDisabled = savedIdleTimer
        UIScreen.main.brightness = savedBrightness
        hasSaved = false
    }
}
