//
//  DynamicFxService.swift
//  GPSTracker
//
//  【v2.18.26】统一动态特效事件源：纯视觉层，只读速度/超速/移动状态，
//  绝不修改 LocationService 的速度/静止判定逻辑。所有动效层从这里取事件与强度。
//

import Foundation
import Combine

final class DynamicFxService: ObservableObject {
    static let shared = DynamicFxService()

    /// 车速强度 0...1（120km/h 封顶），供流光速度/亮度/粒子联动使用。
    @Published var speedIntensity: Double = 0
    /// 是否超速（视觉红边用，来自 CruiseService.isOverSpeed）。
    @Published var isOverspeed: Bool = false
    /// 起步脉冲：从静止转为移动的瞬间 +1，动效层用它触发一次性扫描加速。
    @Published var launchPulse: Int = 0
    /// 急刹脉冲：检测到速度骤降时 +1，动效层用它触发红色涟漪。
    @Published var brakePulse: Int = 0
    /// 超速脉冲：每从「未超速→超速」翻转一次 +1，触发一次红边闪烁。
    @Published var overspeedPulse: Int = 0

    private var lastSpeed: Double = 0
    private var lastMoving: Bool = false
    private var lastWasOverspeed: Bool = false
    private var brakeCooldown: Date = .distantPast

    /// 由 RootView.syncDrivingFeatures 调用（全局速度注入点，四个 tab 通用）。
    /// - Parameters:
    ///   - speed: 校准后的车速 km/h
    ///   - isOverSpeed: 巡航服务判定的是否超速
    ///   - moving: MotionStats 的移动/静止状态
    func update(speed: Double, isOverSpeed: Bool, moving: Bool) {
        // 强度：低速平滑起步，高速封顶
        let clamped = max(0, min(120, speed))
        let newIntensity = clamped / 120.0
        // 轻度平滑，避免表盘边界抖霓；【v2.18.56】变化极小则跳过 @Published 写入，减少无效重绘
        let smoothed = speedIntensity * 0.7 + newIntensity * 0.3
        if abs(smoothed - speedIntensity) >= 0.001 { speedIntensity = smoothed }

        // 超速状态 + 翻转脉冲（仅在状态真正翻转时写 @Published）
        if isOverspeed != isOverSpeed { isOverspeed = isOverSpeed }
        if isOverSpeed && !lastWasOverspeed {
            overspeedPulse += 1
        }
        lastWasOverspeed = isOverSpeed

        // 起步：静止 → 移动
        if moving && !lastMoving {
            launchPulse += 1
        }
        lastMoving = moving

        // 急刹：1.2km/h 采样下，速度骤降 >= 18km/h 视为急刹，带 3 秒冷却。
        // 仅在移动中判定，避免停车归零误触发。
        let drop = lastSpeed - speed
        let now = Date()
        if moving, drop >= 18, now.timeIntervalSince(brakeCooldown) > 3.0 {
            brakePulse += 1
            brakeCooldown = now
        }
        lastSpeed = speed
    }

    func reset() {
        speedIntensity = 0
        isOverspeed = false
        lastSpeed = 0
        lastMoving = false
        lastWasOverspeed = false
        brakeCooldown = .distantPast
    }
}
