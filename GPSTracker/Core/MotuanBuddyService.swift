//
//  MotuanBuddyService.swift
//  GPSTracker
//
//  【v2.18.54】受立创开源项目「Motuan 车载机器人（ESP32-S3 + BMI270 驾驶行为反馈）」启发，
//  把其「驾驶行为识别 + 音乐律动」中可纯软件实现的部分移植进本 App，作为虚拟车载伙伴。
//  - 驾驶行为：融合 GPS 速度变化率 + 航向角速度 + CoreMotion 加速度冲击，
//    识别 平稳/加速/减速/急刹/左转/右转/左急转/右急转（对齐开源 BMI270 的 7 类状态）。
//  - 音乐律动：读取 NowPlayingService 播放状态，播放中输出节拍脉冲驱动伙伴摇摆。
//  - 纯视觉只读服务：绝不修改 LocationService / MotionStats 的任何测速与里程逻辑。
//  - 开源项目中的「双麦声源定位」「直流电机闭环驱动」依赖 ESP32 硬件，软件版不伪造。
//

import Foundation
import CoreMotion
import SwiftUI
import Combine

/// Motuan 驾驶行为状态（对齐开源 BMI270 的识别类别）
enum MotuanDriveState: Equatable {
    case parked      // 静止
    case steady      // 平稳
    case accel       // 加速
    case brake       // 减速
    case hardBrake   // 急刹
    case leftTurn    // 左转
    case rightTurn   // 右转
    case sharpLeft   // 左急转
    case sharpRight  // 右急转

    var label: String {
        switch self {
        case .parked:     return "待命"
        case .steady:     return "平稳行驶"
        case .accel:      return "加速中"
        case .brake:      return "减速中"
        case .hardBrake:  return "急刹车！"
        case .leftTurn:   return "左转"
        case .rightTurn:  return "右转"
        case .sharpLeft:  return "急左转！"
        case .sharpRight: return "急右转！"
        }
    }

    /// 伙伴气泡台词（对应开源的「驾驶行为反馈」）
    var bubble: String {
        switch self {
        case .parked:     return ["我在这儿陪你~", "出发的时候叫我哦", "今天去哪儿呀？"].randomElement() ?? "我在这儿"
        case .steady:     return ["稳稳的，很安心", "这车技赞~", "一路顺风♪"].randomElement() ?? "稳稳的"
        case .accel:      return ["冲呀——！", "动力满满！", "加速咯~"].randomElement() ?? "加速咯"
        case .brake:      return ["慢慢收油~", "要减速啦", "稳住稳住"].randomElement() ?? "减速啦"
        case .hardBrake:  return ["哇！抓稳啦！", "急刹！小心~", "呀——！"].randomElement() ?? "急刹！"
        case .leftTurn:   return ["向左转↩", "靠左咯~"].randomElement() ?? "左转"
        case .rightTurn:  return ["向右转↪", "靠右咯~"].randomElement() ?? "右转"
        case .sharpLeft:  return ["急左转！坐稳！", "哇哦，拐得好急~"].randomElement() ?? "急左转！"
        case .sharpRight: return ["急右转！坐稳！", "哇哦，拐得好急~"].randomElement() ?? "急右转！"
        }
    }

    /// 头部倾斜角度（度）：左右转时歪头，急转歪得更多
    var headTilt: Double {
        switch self {
        case .leftTurn:   return -12
        case .rightTurn:  return 12
        case .sharpLeft:  return -24
        case .sharpRight: return 24
        default:          return 0
        }
    }

    /// 身体前后俯仰（度）：加速前倾、刹车后仰
    var bodyPitch: Double {
        switch self {
        case .accel:     return -8
        case .brake:     return 7
        case .hardBrake: return 16
        default:         return 0
        }
    }
}

final class MotuanBuddyService: ObservableObject {
    static let shared = MotuanBuddyService()

    // MARK: - 对外状态（纯视觉）
    @Published private(set) var state: MotuanDriveState = .parked
    @Published private(set) var bubble: String = "我在这儿陪你~"
    @Published private(set) var bubbleStamp: Date = .distantPast
    /// 音乐律动脉冲 0...1（播放中按节拍脉动，驱动伙伴上下弹跳）
    @Published private(set) var musicPulse: Double = 0
    /// 是否处于音乐律动模式（正在播放）
    @Published private(set) var musicGroove: Bool = false

    // MARK: - 驾驶行为统计（本次行程累计，可清零）
    @Published private(set) var hardBrakeCount: Int = 0
    @Published private(set) var sharpTurnCount: Int = 0
    @Published private(set) var accelCount: Int = 0

    /// 灵敏度档位：0=柔和 1=标准 2=灵敏
    @Published var sensitivity: Int {
        didSet { UserDefaults.standard.set(sensitivity, forKey: "gpstracker.motuanSens") }
    }

    // MARK: - 拖动位置（归一化 0...1，相对整屏；nil=用默认角落）
    @Published private(set) var displayPosX: Double? = nil
    @Published private(set) var displayPosY: Double? = nil
    private let kPosX = "gpstracker.motuanPosX"
    private let kPosY = "gpstracker.motuanPosY"
    var hasCustomPos: Bool { displayPosX != nil && displayPosY != nil }

    // MARK: - 输入缓存（由 RootView 注入）
    private var speedKmh: Double = 0
    private var headingDeg: Double = 0
    private var hasHeading: Bool = false
    private var lastSpeed: Double = 0
    private var lastHeading: Double = 0
    private var lastSampleAt: Date = Date()
    private var lastImpulseAt: Date = .distantPast
    private var stateHoldUntil: Date = .distantPast
    private var lastEventStamp: Int = 0          // 用于气泡刷新令牌
    private var groovePhase: Double = 0
    private var cancellables = Set<AnyCancellable>()

    // CoreMotion：补充检测冲击/急刹瞬态（不参与测速）
    private let motion = CMMotionManager()
    private var motionQueue: OperationQueue {
        let q = OperationQueue()
        q.name = "motuan.motion"
        q.maxConcurrentOperationCount = 1
        return q
    }
    private var accelImpact: Double = 0          // 最近一次加速度冲击幅值(g)，带衰减

    private let kSens = "gpstracker.motuanSens"

    private init() {
        sensitivity = (UserDefaults.standard.object(forKey: kSens) as? Int) ?? 1
        let ud = UserDefaults.standard
        if let px = ud.object(forKey: kPosX) as? Double,
           let py = ud.object(forKey: kPosY) as? Double {
            displayPosX = px; displayPosY = py
        }
        // 订阅正在播放状态：播放中才进入律动模式
        NowPlayingService.shared.$playing
            .receive(on: DispatchQueue.main)
            .sink { [weak self] playing in
                self?.musicGroove = playing
                if !playing { self?.musicPulse = 0 }
            }
            .store(in: &cancellables)
    }

    /// 总开关由设置页控制，开启时启动运动采样
    func setEnabled(_ on: Bool) {
        if on {
            startMotion()
        } else {
            stopMotion()
            state = .parked
            musicPulse = 0
        }
    }

    private func startMotion() {
        guard motion.isDeviceMotionAvailable else { return }
        guard !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 1.0 / 15.0   // 15Hz，旧系统也流畅
        motion.startDeviceMotionUpdates(to: motionQueue) { [weak self] dm, _ in
            guard let dm = dm else { return }
            let a = dm.userAcceleration
            let mag = sqrt(a.x * a.x + a.y * a.y + a.z * a.z)
            DispatchQueue.main.async {
                // 保留较大冲击并快速衰减，作为急刹/颠簸的辅助判据
                self?.accelImpact = max((self?.accelImpact ?? 0) * 0.55, mag)
            }
        }
    }

    private func stopMotion() {
        if motion.isDeviceMotionActive { motion.stopDeviceMotionUpdates() }
        accelImpact = 0
    }

    /// 由 RootView 注入实时车速与航向（只读副本）
    func feed(speed: Double, heading: Double) {
        speedKmh = max(0, speed)
        if heading.isFinite { headingDeg = heading; hasHeading = true }
    }

    /// 由 RootView 的 1Hz 心跳驱动：计算速度/航向变化率，分类驾驶行为
    /// 同时用 0.2s 子步推进音乐律动脉冲，动画顺滑
    func tick() {
        let now = Date()
        let dt = max(0.05, min(1.5, now.timeIntervalSince(lastSampleAt)))
        let dv = (speedKmh - lastSpeed) / 3.6 / dt          // m/s²
        var turnRate: Double = 0                            // °/s
        if hasHeading {
            var diff = headingDeg - lastHeading
            while diff > 180 { diff -= 360 }
            while diff < -180 { diff += 360 }
            turnRate = diff / dt
        }
        lastSpeed = speedKmh
        lastHeading = headingDeg
        lastSampleAt = now

        // 灵敏度阈值
        let brakeHard: Double = sensitivity == 0 ? -5.0 : (sensitivity == 2 ? -2.6 : -3.5)
        let brakeSoft: Double = sensitivity == 0 ? -2.0 : (sensitivity == 2 ? -0.9 : -1.3)
        let accelThr:  Double = sensitivity == 0 ?  2.0 : (sensitivity == 2 ?  0.9 :  1.4)
        let turnSharp: Double = sensitivity == 0 ?  70  : (sensitivity == 2 ?  35  :  50)
        let turnSoft:  Double = sensitivity == 0 ?  26  : (sensitivity == 2 ?  13  :  19)

        let moving = speedKmh > 6
        var next: MotuanDriveState = speedKmh < 2 ? .parked : .steady
        var isEvent = false

        if moving {
            if dv < brakeHard || (dv < brakeSoft - 0.8 && accelImpact > 0.42) {
                next = .hardBrake; isEvent = true
            } else if abs(turnRate) > turnSharp {
                next = turnRate > 0 ? .sharpRight : .sharpLeft; isEvent = true
            } else if dv < brakeSoft {
                next = .brake
            } else if dv > accelThr {
                next = .accel
            } else if turnRate > turnSoft {
                next = .rightTurn
            } else if turnRate < -turnSoft {
                next = .leftTurn
            }
        }

        // 防抖：事件类状态保持至少 0.75s，避免一帧抖动就反复切表情
        let hold: TimeInterval = isEvent ? 0.75 : 0.35
        if isEvent || now >= stateHoldUntil {
            if next != state {
                state = next
                if isEvent, state != .parked {
                    recordEvent(next)
                }
            }
            if next != .parked {
                bubble = next.bubble
                bubbleStamp = now
                lastEventStamp += 1
            }
            stateHoldUntil = now.addingTimeInterval(hold)
        }
    }

    /// 连续高频驱动律动动画（由视图的 Timer 每 0.16s 调用，只更新 pulse，不改驾驶状态）
    func grooveTick() {
        guard musicGroove else {
            if musicPulse != 0 { musicPulse = 0 }
            return
        }
        groovePhase += 0.16 * (112.0 / 60.0) * 2.0 * .pi
        let s = (sin(groovePhase) + 1) * 0.5
        musicPulse = 0.25 + 0.75 * (s * s)
    }

    private func recordEvent(_ s: MotuanDriveState) {
        // 同类事件 1.2s 内不重复计数
        guard Date().timeIntervalSince(lastImpulseAt) > 1.2 else { return }
        lastImpulseAt = Date()
        switch s {
        case .hardBrake:          hardBrakeCount += 1
        case .sharpLeft, .sharpRight: sharpTurnCount += 1
        case .accel:              accelCount += 1
        default:                  break
        }
    }

    /// 设置页清零统计
    func resetStats() {
        hardBrakeCount = 0
        sharpTurnCount = 0
        accelCount = 0
    }

    /// 点击伙伴互动
    func poke() {
        bubble = ["嘿嘿~", "我在我在！", "一起出发吧♪", "摸摸头~"].randomElement() ?? "嘿嘿~"
        bubbleStamp = Date()
    }

    /// 拖动到归一化坐标并记忆
    func moveTo(nx: Double, ny: Double, screen: CGSize) {
        let half = 46.0 / max(1.0, screen.width)
        displayPosX = min(1 - half, max(half, nx))
        displayPosY = min(0.92, max(0.10, ny))
        let ud = UserDefaults.standard
        ud.set(displayPosX, forKey: kPosX)
        ud.set(displayPosY, forKey: kPosY)
    }

    /// 复位到默认左下角
    func resetPos() {
        displayPosX = nil; displayPosY = nil
        let ud = UserDefaults.standard
        ud.removeObject(forKey: kPosX)
        ud.removeObject(forKey: kPosY)
        poke()
    }

    /// 平稳驾驶评分（0~100，按急刹/急转扣分）
    var driveScore: Int {
        max(40, 100 - hardBrakeCount * 6 - sharpTurnCount * 4)
    }
}
