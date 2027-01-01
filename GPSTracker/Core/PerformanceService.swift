//
//  PerformanceService.swift
//  GPSTracker
//
//  【v2.18.71】纯仪表加速数据：0–100 km/h（英制 0–60 mph）自动计时 + 峰值 G。
//  完全旁路只读：由 LocationService 在速度发布后喂数，绝不参与速度/静止/里程判定，
//  不改变任何仪表布局或定位链路。iOS 15 兼容。
//

import Foundation

final class PerformanceService: ObservableObject {

    enum Phase: Equatable {
        case ready      // 待起步
        case running    // 计时中
        case finished   // 已出成绩（保留显示）
    }

    static let shared = PerformanceService()

    @Published private(set) var phase: Phase = .ready
    @Published private(set) var elapsed: Double = 0
    /// 最近一次有效成绩（秒）
    @Published private(set) var lastResult: Double?
    /// 历史最佳成绩（秒，按单位分别持久化）
    @Published private(set) var bestResult: Double?
    /// 本次加速过程中的峰值 G（只读 MotionStats.gForce）
    @Published private(set) var peakG: Double = 0

    private var startTime: Date = .distantPast
    private var resultUntil: Date = .distantPast
    private var lastDisplay: Double = 0
    private var lastSampleTime: Date = .distantPast

    private let bestKmhKey = "gpstracker.perfBest0to100"
    private let bestMphKey = "gpstracker.perfBest0to60"
    private let maxRunSeconds: Double = 30

    /// 当前显示单位下的目标速度：公制 100 km/h，英制 60 mph
    static var targetDisplay: Double {
        AppSettings.shared.unit == .mph ? 60 : 100
    }
    static var runTitle: String {
        AppSettings.shared.unit == .mph ? "0–60 mph" : "0–100 km/h"
    }
    private var bestKey: String { Self.targetDisplay == 60 ? bestMphKey : bestKmhKey }

    private init() {
        bestResult = UserDefaults.standard.object(forKey: bestKey) as? Double
    }

    /// 单位切换时重新读对应最佳成绩
    func refreshUnit() {
        bestResult = UserDefaults.standard.object(forKey: bestKey) as? Double
        resetRun()
    }

    /// 由 LocationService 在真实 GPS 速度发布后调用（只读旁路）
    func ingest(speedKmh: Double, gForce: Double, now: Date = Date()) {
        let display = AppSettings.shared.unit.value(fromKmh: speedKmh)
        let dt = lastSampleTime == .distantPast ? 0 : now.timeIntervalSince(lastSampleTime)
        let slope = dt > 0.005 ? (display - lastDisplay) / dt : 0

        switch phase {
        case .ready:
            peakG = 0
            elapsed = 0
            // 起步确认：从静止/低速明显加速，避免 GPS 慢漂或单点噪点误触发
            let slopeGate = Self.targetDisplay == 60 ? 1.5 : 2.5
            if display >= 2 && slope >= slopeGate {
                // 线性回推到 2 的起始时刻，减小首帧跳变带来的计时误差
                let back = min(0.4, max(0, (display - 2) / max(0.1, slope)))
                startTime = now.addingTimeInterval(-back)
                phase = .running
                elapsed = now.timeIntervalSince(startTime)
                peakG = gForce
            }

        case .running:
            elapsed = max(0, now.timeIntervalSince(startTime))
            if gForce > peakG { peakG = gForce }
            if display >= Self.targetDisplay {
                phase = .finished
                lastResult = elapsed
                resultUntil = now.addingTimeInterval(12)
                if let prev = bestResult {
                    if elapsed < prev {
                        bestResult = elapsed
                        UserDefaults.standard.set(elapsed, forKey: bestKey)
                    }
                } else {
                    bestResult = elapsed
                    UserDefaults.standard.set(elapsed, forKey: bestKey)
                }
            } else if elapsed > maxRunSeconds || display < 1.5 {
                // 超时或中途停车：本次作废，不写成绩
                resetRun()
            }

        case .finished:
            if display < 1.5 || now > resultUntil {
                resetRun()
            }
        }

        lastDisplay = display
        lastSampleTime = now
    }

    /// 只重置当前这一轮，保留最近与最佳成绩
    func resetRun() {
        phase = .ready
        elapsed = 0
        peakG = 0
    }

    /// 清除成绩（行车电脑手动清零时调用）
    func clearRecords() {
        resetRun()
        lastResult = nil
        bestResult = nil
        UserDefaults.standard.removeObject(forKey: bestKmhKey)
        UserDefaults.standard.removeObject(forKey: bestMphKey)
    }

    /// 主盘低速摘要用的极简成绩（空=无记录）
    var shortSummary: String {
        let title = Self.targetDisplay == 60 ? "0–60" : "0–100"
        if phase == .running { return String(format: "%@ %.2fs", title, elapsed) }
        if phase == .finished, let r = lastResult { return String(format: "%@ %.2fs", title, r) }
        if let b = bestResult { return String(format: "%@ 最佳 %.2fs", title, b) }
        return ""
    }

    /// 行车电脑卡片底部的一行摘要
    var summaryText: String {
        let title = Self.targetDisplay == 60 ? "0–60" : "0–100"
        if phase == .running {
            return String(format: "%@ 计时中 %.2f s · 峰值 G %.2f", title, elapsed, peakG)
        }
        if phase == .finished, let r = lastResult {
            return String(format: "%@ %.2f s · 峰值 G %.2f", title, r, peakG)
        }
        if let b = bestResult {
            return String(format: "%@ 最佳 %.2f s", title, b)
        }
        return String(format: "%@ 待起步", title)
    }
}
