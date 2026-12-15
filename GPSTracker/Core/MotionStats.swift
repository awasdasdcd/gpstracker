import Foundation
import Combine
import UIKit

/// 行程统计：最高速度 / 平均速度 / 里程 / 用时
final class MotionStats: ObservableObject {

    static let shared = MotionStats()

    @Published var maxSpeed: Double = 0
    @Published var avgSpeed: Double = 0
    @Published var distanceKm: Double = 0
    @Published var duration: TimeInterval = 0
    @Published var moving = false

    /// 【v2.18.11】行车电脑 G-Force：由 CoreMotion userAcceleration 合成的水平加速度（单位 g）
    /// 由 LocationService 的 deviceMotion 回调写入，静止低速时归零避免抖动。
    @Published var gForce: Double = 0

    private var lastTick: Date?
    private var movingTime: TimeInterval = 0
    private var movingDistanceKm: Double = 0

    private init() {}

    func ingest(speedKmh: Double, deltaKm: Double) {
        let now = Date()
        let dt = lastTick.map { now.timeIntervalSince($0) } ?? 0
        lastTick = now

        // 只统计真实位移，避免静止时里程虚增
        if deltaKm > 0 && deltaKm < 2.0 {
            distanceKm += deltaKm
        }
        if speedKmh > 2 {
            movingTime += min(dt, 5)
            movingDistanceKm += (deltaKm > 0 && deltaKm < 2.0) ? deltaKm : 0
        }
        duration = movingTime
        maxSpeed = max(maxSpeed, speedKmh)
        avgSpeed = movingTime > 1 ? (movingDistanceKm / (movingTime / 3600.0)) : speedKmh
        moving = speedKmh > 2
    }

    func reset() {
        maxSpeed = 0
        avgSpeed = 0
        distanceKm = 0
        duration = 0
        movingTime = 0
        movingDistanceKm = 0
        lastTick = nil
    }
}

/// 电量监控
final class BatteryMonitor: ObservableObject {

    static let shared = BatteryMonitor()

    @Published var level: Int = -1
    @Published var charging = false

    private var timer: Timer?

    private init() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            self?.refresh()
        }
    }

    private func refresh() {
        let raw = UIDevice.current.batteryLevel
        let state = UIDevice.current.batteryState
        DispatchQueue.main.async {
            self.level = raw < 0 ? -1 : Int((raw * 100).rounded())
            self.charging = (state == .charging || state == .full)
        }
    }
}
