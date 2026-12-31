//
//  DynamicFxOverlay.swift
//  GPSTracker
//
//  【v2.18.26】动态特效叠加层：铺在双盘之上、触摸穿透。
//  A 车速联动：转速流光环随车速加快/变亮；高速时盘缘泛光。
//  E 触发反馈：起步扫描脉冲、急刹红涟漪、超速红边闪烁。
//  全部只读 DynamicFxService 的事件与强度，绝不触碰速度/静止判定。
//  iOS 15 兼容：只用 TimelineView / Canvas / 基础动画，无 iOS16-only API。
//

import SwiftUI

struct DynamicFxOverlay: View {
    @ObservedObject var fx: DynamicFxService
    var center: CGPoint
    var radius: CGFloat
    /// 皮肤 triggerFx 开关：0/off/false = 关触发动效
    var triggerEnabled: Bool = true
    /// 皮肤 speedReactive 开关
    var speedReactiveEnabled: Bool = true

    var body: some View {
        GeometryReader { _ in
            ZStack {
                // A-1 车速联动流光环：转速与亮度随 speedIntensity
                if speedReactiveEnabled {
                    SpeedFlowRing(center: center, radius: radius,
                                  intensity: fx.speedIntensity)
                }
                // E-1 起步扫描脉冲
                if triggerEnabled {
                    PulseRing(center: center, radius: radius, pulse: fx.launchPulse,
                              color: Color(red: 0.20, green: 0.90, blue: 0.85))
                    // E-2 急刹红涟漪
                    PulseRing(center: center, radius: radius, pulse: fx.brakePulse,
                              color: Color(red: 1.0, green: 0.32, blue: 0.28))
                    // E-3 超速红边
                    OverspeedEdge(active: fx.isOverspeed, pulse: fx.overspeedPulse)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - A 车速联动流光环

private struct SpeedFlowRing: View {
    let center: CGPoint
    let radius: CGFloat
    let intensity: Double

    var body: some View {
        TimelineView(.animation(minimumInterval: AppSettings.effectFrameInterval)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            // 转速：底速 6s/圈 → 高速 1.4s/圈
            let period = 6.0 - intensity * 4.6
            let angle = (t.truncatingRemainder(dividingBy: period) / period) * 360
            // 亮度：低速几乎不可见，高速显现
            let opacity = intensity > 0.06 ? min(0.85, intensity * 0.9) : 0
            ZStack {
                // 外缘流光弧（渐变拖尾）
                Circle()
                    .trim(from: 0.0, to: 0.22)
                    .stroke(
                        AngularGradient(gradient: Gradient(colors: [
                            Color.clear,
                            Color(red: 0.18, green: 0.85, blue: 0.95).opacity(opacity * 0.35),
                            Color(red: 0.35, green: 1.0, blue: 0.85).opacity(opacity)
                        ]), center: .center, startAngle: .degrees(0), endAngle: .degrees(360)),
                        style: StrokeStyle(lineWidth: max(2, radius * 0.028), lineCap: .round)
                    )
                    .frame(width: radius * 2.08, height: radius * 2.08)
                    .rotationEffect(.degrees(angle))
                // 高速时盘缘泛光晕
                if intensity > 0.45 {
                    Circle()
                        .stroke(Color(red: 0.25, green: 0.95, blue: 0.80).opacity((intensity - 0.45) * 0.5),
                                lineWidth: radius * 0.06)
                        .frame(width: radius * 2.02, height: radius * 2.02)
                        .blur(radius: radius * 0.05)
                }
            }
            .position(center)
        }
    }
}

// MARK: - E 触发脉冲环（起步 / 急刹共用）

private struct PulseRing: View {
    let center: CGPoint
    let radius: CGFloat
    let pulse: Int
    let color: Color

    @State private var animating = false

    var body: some View {
        ZStack {
            if animating {
                Circle()
                    .stroke(color.opacity(0.75), lineWidth: max(2, radius * 0.035))
                    .frame(width: radius * 2.0, height: radius * 2.0)
                    .scaleEffect(animating ? 1.28 : 0.92)
                    .opacity(animating ? 0 : 0.9)
                    .animation(.easeOut(duration: 0.75), value: animating)
            }
        }
        .position(center)
        .onChange(of: pulse) { _ in
            animating = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) {
                withAnimation(.easeOut(duration: 0.75)) { animating = true }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) {
                animating = false
            }
        }
    }
}

// MARK: - E 超速红边

private struct OverspeedEdge: View {
    let active: Bool
    let pulse: Int

    @State private var flash = false

    var body: some View {
        ZStack {
            if active {
                RoundedRectangle(cornerRadius: 18)
                    .stroke(Color(red: 1.0, green: 0.28, blue: 0.24).opacity(flash ? 0.75 : 0.32),
                            lineWidth: flash ? 4 : 2)
                    .shadow(color: Color(red: 1.0, green: 0.28, blue: 0.24).opacity(0.5),
                            radius: flash ? 16 : 6)
                    .animation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true), value: flash)
                    .onAppear { flash = true }
                    .onDisappear { flash = false }
            }
        }
        .onChange(of: pulse) { _ in
            flash = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { flash = true }
        }
    }
}
