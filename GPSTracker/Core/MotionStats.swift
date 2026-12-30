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
    /// 【v2.18.17】尖峰抑制：连续确认计数。单点噪点不写 max，需连续 2 帧都更高才认可
    private var maxCandidate: Double = 0
    private var maxConfirmCount: Int = 0
    /// 上一次移动状态，用于检测"刚起步/刚停车"的边界
    private var wasMoving = false

    private init() {}

    /// 【v2.18.17 彻底消除静止数据漂移】
    /// 根因：旧逻辑每帧 `maxSpeed = max(maxSpeed, speedKmh)` 把单点 GPS 噪点（停车瞬间
    /// 系统 speed 残留的 4~12km/h）永久锁死为最高速；avg 在 movingTime<=1 时用瞬时速度覆盖，
    /// 停车后最后一帧把 avg 写成跳变值；静止漂移还在累加里程。
    /// 修法：
    /// 1) 车速 ≤ 静止阈值(2km/h) 时，完全冻结统计——max/avg/duration/distance 一律不动；
    /// 2) 最高速需连续 2 帧确认，抑制单点尖峰；
    /// 3) 平均速度只在移动中按真实里程/时长算，停车保持最后有效值；
    /// 4) 里程噪声地板收紧，静止微漂移不累加。
    /// elapsed：距上一次发布的真实时隔（UI 节流期间的累计时长）。不传则回退用墙上时钟。
    /// 【v2.18.59】由定位服务传入 GPS 发布间隔，后台/稀疏回调时移动时长不再少算，平均速度更准。
    func ingest(speedKmh: Double, deltaKm: Double, elapsed: TimeInterval? = nil) {
        let now = Date()
        let dt = elapsed ?? (lastTick.map { now.timeIntervalSince($0) } ?? 0)
        lastTick = now

        let movingNow = speedKmh > 2.0
        // —— 静止：冻结全部统计，彻底杜绝原地蹦数字 ——
        guard movingNow else {
            wasMoving = false
            maxConfirmCount = 0
            maxCandidate = 0
            moving = false
            return
        }

        // —— 移动中：才累加里程/时长/更新统计 ——
        wasMoving = true
        // 【v2.18.61】上限与 LocationService 隧道补偿单段 3km 对齐，避免长隧道补算被截断
        if deltaKm > 0.005 && deltaKm <= 3.2 {
            distanceKm += deltaKm
            movingDistanceKm += deltaKm
        }
        // 【v2.18.61】后台稀疏 GPS 回调时移动时长不再被 10s 腰斩（会让平均速度虚高）；
        // 超过 120s 视为定位中断，不计入移动时长，防后台挂起后虚高
        if dt > 0, dt <= 120 {
            movingTime += dt
        }
        duration = movingTime

        // 平均速度：用真实移动里程 / 移动时长，停车时因 guard 已 return，保持最后值不跳
        if movingTime > 0.5 {
            avgSpeed = movingDistanceKm / (movingTime / 3600.0)
        }

        // 最高速：连续 2 帧超过当前 max 才写入，抑制单点尖峰
        if speedKmh > maxSpeed {
            if speedKmh > maxCandidate {
                maxCandidate = speedKmh
                maxConfirmCount = 1
            } else if speedKmh >= maxCandidate - 0.5 {
                maxConfirmCount += 1
            } else {
                maxCandidate = speedKmh
                maxConfirmCount = 1
            }
            if maxConfirmCount >= 2 {
                maxSpeed = maxCandidate
            }
        } else {
            // 速度回落，清空候选，避免旧候选残留
            maxCandidate = 0
            maxConfirmCount = 0
        }

        moving = true
    }

    func reset() {
        maxSpeed = 0
        avgSpeed = 0
        distanceKm = 0
        duration = 0
        movingTime = 0
        movingDistanceKm = 0
        maxCandidate = 0
        maxConfirmCount = 0
        wasMoving = false
        lastTick = nil
        moving = false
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
