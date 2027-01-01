import Foundation
import UIKit
import CoreLocation
import Combine
import CoreMotion

/// 【v2.18.25】GPS 信号等级：按水平精度(米)分级，供界面主动提示"信号弱"
enum GPSSignalLevel: String {
    case good    // 精度好
    case fair    // 一般
    case weak    // 弱
    case none    // 无定位/未授权
    case denied  // 权限被拒

    var label: String {
        switch self {
        case .good: return "GPS 良好"
        case .fair: return "GPS 一般"
        case .weak: return "GPS 弱"
        case .none: return "定位中…"
        case .denied: return "未授权定位"
        }
    }
    var symbol: String {
        switch self {
        case .good: return "location.fill"
        case .fair: return "location"
        case .weak: return "location.slash"
        case .none: return "location.slash"
        case .denied: return "location.slash"
        }
    }
    /// 是否需要提醒用户（弱/无/拒绝）
    var warns: Bool { self == .weak || self == .none || self == .denied }
}

/// 统一的定位服务：速度 / 航向 / 海拔 / 坐标
final class LocationService: NSObject, ObservableObject {

    static let shared = LocationService()

    @Published var speedKmh: Double = 0          // 平滑后的速度（已校准）
    @Published var rawSpeedKmh: Double = 0
    /// 【v2.18.25】校准前平滑速度，供校准向导对照车机自动算倍率
    @Published var uncalibratedSpeedKmh: Double = 0
    @Published var heading: Double = 0           // 0-360
    @Published var altitude: Double = 0
    @Published var latitude: Double = 0
    @Published var longitude: Double = 0
    @Published var accuracy: Double = 99
    @Published var hasFix = false
    @Published var authorized = false
    @Published var denied = false
    /// 【v2.18.25】GPS 信号等级（界面据此主动提示信号弱，解决"速度卡住不知为何"的困惑）
    @Published var signalLevel: GPSSignalLevel = .none
    /// 【v2.18.65】弱信号/隧道速度推算中：界面显示「推算中」，让用户知道当前读数来自衔接而非实时卫星
    @Published var isCompensating: Bool = false

    // MARK: - 【v2.18.62】权限与后台续航自检（全部读系统真实状态，无假接口）

    var authorizationTitle: String {
        switch manager.authorizationStatus {
        case .authorizedAlways: return "始终允许"
        case .authorizedWhenInUse: return "仅使用期间"
        case .denied: return "已拒绝"
        case .restricted: return "受限制"
        case .notDetermined: return "未决定"
        @unknown default: return "未知"
        }
    }
    var isAlwaysAuthorized: Bool { manager.authorizationStatus == .authorizedAlways }
    /// 精确位置开关：关闭时系统把精度降到公里级，车速与里程会明显失真
    var isFullAccuracy: Bool {
        if #available(iOS 14.0, *) { return manager.accuracyAuthorization == .fullAccuracy }
        return true
    }
    /// 系统「后台 App 刷新」是否可用
    var isBackgroundRefreshAvailable: Bool {
        UIApplication.shared.backgroundRefreshStatus == .available
    }
    func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
    }

    private let manager = CLLocationManager()
    private var lastLocation: CLLocation?
    private var speedSample: CLLocation?
    private var smoothed: Double = 0
    // 位移算速的滑动窗口：连续几点求平均，抑制单点抖动（隧道/高楼跳点）
    private var speedWindow: [(t: TimeInterval, d: Double)] = []

    // 【v2.18.15 精度/稳定性优化】
    /// 速度跳变抑制：最近一次有效速度的时间戳，用于计算物理上合理的加减速上限
    private var lastSpeedTick: TimeInterval = 0

    // 【v2.18.52 旧系统流畅】主线程发布节流：GPS 全速档每秒可达 10~20 点，
    // 每点连续写 8+ 个 @Published 会触发整棵 SwiftUI 视图树重算，是旧系统卡顿主因。
    // 合并到 ~10Hz（流畅模式 ~7Hz），速度突变/静止翻转/首次 fix 立即放行。
    private var lastPublishTime: TimeInterval = 0
    private var lastPublishedSpeed: Double = -1
    private var lastPublishedStill = false
    private var lastHeadingPublish: TimeInterval = 0
    /// 节流期间暂存的里程，下次放行时一并喂给 MotionStats，确保零丢失
    private var pendingDeltaKm: Double = 0
    /// 节流期间暂存的最新位置/海拔/精度（GPS 无气压计时），放行时统一写入 @Published
    private var pendingAltitude: Double = 0
    /// 当前全速档定位精度：流畅模式用 Best，省去 BestForNavigation 的高频传感器融合开销
    private var fullAccuracy: CLLocationAccuracy {
        AppSettings.shared.smoothPerformanceEnabled
            ? kCLLocationAccuracyBest : kCLLocationAccuracyBestForNavigation
    }
    /// 海拔低通滤波状态（GPS 垂直精度噪声大，静态会 ±2~3m 乱跳）
    private var smoothedAltitude: Double = 0
    private var altitudeInit = false
    /// 精度显示 EMA 平滑（避免行车电脑 ±3m/±10m 数字狂跳）
    private var smoothedAccuracy: Double = 99
    private var accuracyInit = false

    // 【v2.11.7 方向精度根治】CoreMotion 融合罗盘：陀螺仪+加速度计+磁力计，
    // 提供 60Hz 平滑航向，比单纯 didUpdateHeading 更跟手、抗车载金属干扰。
    private let motionManager = CMMotionManager()
    private var lastHeadingUpdate: TimeInterval = 0
    private var lastHeading: Double = 0
    /// 【v2.18.11】G-Force 写入节流时间戳
    private var lastGForceWrite: TimeInterval = 0
    /// CoreMotion 融合航向已就绪时，忽略裸磁力计值（后者车内易跳变，会带飞箭头）
    private var motionHeadingActive = false
    // 【v2.1.0 静止锁定】连续 N 个 GPS 点位移低于阈值即判定静止，锁定速度为 0，
    // 杜绝原地蹦数字；只有累计位移明确超过阈值才解冻。彻底不依赖高德定位。
    private var stillCounter: Int = 0
    private var isStationary: Bool = false
    private var stationaryAnchor: CLLocation?
    /// 【v2.18.21】解冻连续确认：净位移需连续 N 帧超标才解冻，防随机漂移尖峰误解冻
    private var moveConfirm: Int = 0

    // 【v2.18.23 根治"定位一直偏移、每次偏移表盘跳速度"】位置窗口判静止：
    // 漂移 = 绕一点有界抖动；真实行驶 = 持续单向位移（越来越远离起点）。
    // 用窗口离散度 + 直线运动度判"原地"，比瞬时速度鲁棒：漂移时 Kalman 速度噪声
    // 常在 5~11km/h，旧的 sysLow<3 判据被尖峰反复清零，永远进不了静止 → 每次跳点都显速度。
    private var posWindow: [(t: TimeInterval, loc: CLLocation)] = []

    // 【v2.18.20 精准度优化④】IMU 起步感知：deviceMotion 检测到持续水平加速度，
    // 提前解冻静止锁定，消除红灯起步头 1~2 秒速度被压 0 的滞后。
    private var launchAccelFrames: Int = 0
    private var imuMoving: Bool = false
    private var lastImuWrite: TimeInterval = 0

    // 【v2.18.20 精准度优化②】气压计辅助海拔：CMAltimeter 给相对高度变化（快、稳），
    // GPS 绝对高度只用于慢速校正基准偏移，抵消天气气压漂移。
    private let altimeter = CMAltimeter()
    private var baroReady = false
    private var baroBaseAltitude: Double = 0   // 气压计启动瞬间的 GPS 绝对高度
    private var baroBaseRelative: Double = 0   // 气压计启动瞬间的相对高度
    private var baroAltitude: Double = 0       // 融合后的海拔

    // 【v2.18.20 精准度优化④】隧道/丢星里程补偿：最后有效速度，用于 dt>5s 时速度积分补里程
    private var lastValidSpeedKmh: Double = 0
    /// 【v2.18.61】已补偿到的 GPS 时间戳（纪元秒）：弱信号与恢复首点之间不重算、不漏算
    private var compensatedUntil: TimeInterval = 0
    /// 【v2.18.62】弱信号/隧道补偿进行中：记录起点与起始速度，供恢复时平滑衔接
    private var compensatingSince: TimeInterval = 0
    private var compensationBaseSpeedKmh: Double = 0
    /// 【v2.18.62】补偿统计（供高级与诊断面板查看）
    private(set) var compensationCount: Int = 0
    private(set) var lastCompensationSeconds: TimeInterval = 0

    private override init() {
        super.init()
        manager.delegate = self
        // 导航级精度 + 车载活动类型：让系统用 GPS+GLONASS+Wi-Fi+气压计融合，冷启动更快定位
        manager.desiredAccuracy = fullAccuracy
        manager.activityType = .automotiveNavigation
        // distanceFilter 设 kCLDistanceFilterNone 让每一次 GPS 原始点都送到，速度最跟手；
        // 系统导航模式本身会做合理节流，不会过耗电。
        manager.distanceFilter = kCLDistanceFilterNone
        manager.pausesLocationUpdatesAutomatically = false
        manager.allowsBackgroundLocationUpdates = false
        // headingFilter=1 度：车头转向时罗盘跟得更细；didUpdateHeading 内部再做平滑防抖
        manager.headingFilter = 1
    }

    /// 【v2.18.61】定位服务运行状态：防止授权回调在 stop 之后又把定位重启
    private var isRunning = false

    func start() {
        isRunning = true
        // 【v2.18.24】后台定位续里程：开关打开时请求 Always 权限并允许后台更新，
        // 锁屏/切 App 后继续记录里程；关闭时维持 WhenInUse，不耗后台电。
        applyBackgroundLocation()
        manager.startUpdatingLocation()
        if CLLocationManager.headingAvailable() {
            manager.startUpdatingHeading()
        }
        startMotionHeading()
        startBarometer()
    }

    /// 【v2.18.24】后台定位开关：开→请求 Always + 允许后台更新；关→保持前台定位。
    /// 注意 Info.plist 已声明 UIBackgroundModes=location 与 Always 权限描述。
    private func applyBackgroundLocation() {
        let enabled = AppSettings.shared.backgroundLocationEnabled
        if enabled {
            manager.requestAlwaysAuthorization()
            manager.allowsBackgroundLocationUpdates = true
            manager.pausesLocationUpdatesAutomatically = false
        } else {
            manager.requestWhenInUseAuthorization()
            manager.allowsBackgroundLocationUpdates = false
        }
    }

    /// 供设置页切换后台定位开关后即时生效（无需重启 App）。
    func refreshBackgroundLocation() {
        applyBackgroundLocation()
    }

    func stop() {
        isRunning = false
        manager.stopUpdatingLocation()
        manager.stopUpdatingHeading()
        motionManager.stopDeviceMotionUpdates()
        altimeter.stopRelativeAltitudeUpdates()
        motionHeadingActive = false
        baroReady = false
        posWindow.removeAll()
        speedWindow.removeAll()
        // 【v2.18.25 省电】停止时复位功耗档，下次 start 从全速开始
        lowPowerActive = false
        stationaryTicks = 0
        manager.desiredAccuracy = fullAccuracy
        // 【v2.18.59】停止时复位隧道补偿/IMU 状态，避免残留旧速度被误用
        lastValidSpeedKmh = 0
        compensatedUntil = 0
        compensatingSince = 0
        compensationBaseSpeedKmh = 0
        isCompensating = false
        imuMoving = false
        launchAccelFrames = 0
        lastLocation = nil
        speedSample = nil
    }

    /// 【v2.18.20 优化②】气压计：相对高度变化快且稳（不受 GPS 垂直噪声影响），
    /// 用它跟踪上下坡的海拔变化；绝对基准由 GPS 高度在首次定位时确定，之后慢速校正漂移。
    private func startBarometer() {
        guard CMAltimeter.isRelativeAltitudeAvailable() else { return }
        altimeter.startRelativeAltitudeUpdates(to: .main) { [weak self] data, _ in
            guard let self = self, let data = data else { return }
            let rel = data.relativeAltitude.doubleValue  // 米，相对启动时刻
            if !self.baroReady {
                self.baroBaseRelative = rel
                self.baroBaseAltitude = self.altitudeInit ? self.smoothedAltitude : 0
                self.baroReady = true
            }
            // 融合海拔 = GPS 绝对基准 + 气压计相对变化；轻度 EMA 抹平气压抖动
            let target = self.baroBaseAltitude + (rel - self.baroBaseRelative)
            if self.baroAltitude == 0 {
                self.baroAltitude = target
            } else {
                self.baroAltitude = self.baroAltitude * 0.7 + target * 0.3
            }
            DispatchQueue.main.async {
                self.altitude = self.baroAltitude
            }
        }
    }

    /// 【v2.11.7】CoreMotion 融合航向：deviceMotion.heading（0~360，真北）
    /// 由陀螺仪+加速度计+磁力计融合，30Hz 输出，转手机跟手且不易被车载金属干扰卡死。
    /// 关键：必须指定 xTrueNorthZVertical 参考系，heading 才有效（0~360）；
    /// 默认参考系下 heading 为负数表示无效。无效时不启用本源，继续用裸磁力计兜底。
    private func startMotionHeading() {
        guard motionManager.isDeviceMotionAvailable else { return }
        // 【v2.18.52 旧系统流畅】30Hz 航向回调每次写 @Published 都会重算整棵视图树，
        // 降到 20Hz（流畅模式 15Hz），配合 applyHeading 节流，转向跟手不受影响
        motionManager.deviceMotionUpdateInterval = AppSettings.shared.smoothPerformanceEnabled
            ? 1.0 / 15.0 : 1.0 / 20.0
        motionManager.startDeviceMotionUpdates(using: .xTrueNorthZVertical, to: .main) { [weak self] motion, _ in
            guard let self = self, let motion = motion else { return }

            // 【v2.18.11】行车电脑 G-Force：userAcceleration 已扣除重力，取三轴合成模长 / 9.81。
            // 30Hz 回调用时间戳节流到 ~10Hz 写 UI；速度很低时归零，避免静止抖动。
            let now = Date().timeIntervalSince1970
            if now - self.lastGForceWrite >= 0.1 {
                self.lastGForceWrite = now
                let a = motion.userAcceleration
                let raw = sqrt(a.x * a.x + a.y * a.y + a.z * a.z) / 9.80665
                let g = self.speedKmh < 2 ? 0 : min(2.0, raw)
                // 【v2.18.56】静止时 g 恒为 0，跳过重复 @Published 写入，避免 10Hz 无谓重绘
                if abs(MotionStats.shared.gForce - g) >= 0.02 {
                    MotionStats.shared.gForce = g
                }

                // 【v2.18.20 优化④】IMU 起步感知：静止中若连续多帧检测到明显水平加速度
                // （起步/给油），提前解冻静止锁，消除 GPS 判定滞后造成的起步头几秒压 0。
                // 用水平分量 sqrt(x²+y²) 并设较高阈值，避免手机被拿起/晃动误触发。
                if now - self.lastImuWrite >= 0.1 {
                    self.lastImuWrite = now
                    let horizontal = sqrt(a.x * a.x + a.y * a.y) / 9.80665
                    if self.isStationary {
                        // 【v2.18.21】起步解冻加严：原地漂移修复后，静止锁不再轻易打破，
                        // 这里同步提高加速度阈值与连续帧数（0.12→0.18g、4→6 帧≈0.6s），
                        // 避免手机被拿起/发动机怠速抖动误触发解冻，导致表盘蹦数字。
                        if horizontal > 0.18 {
                            self.launchAccelFrames += 1
                            if self.launchAccelFrames >= 6 {
                                self.isStationary = false
                                self.stillCounter = 0
                                self.moveConfirm = 0
                                self.stationaryAnchor = nil
                                self.imuMoving = true
                                self.launchAccelFrames = 0
                                // 【v2.18.25 省电 / v2.18.57】IMU 提前解冻时立即恢复全速定位/罗盘，
                                // 不等下一个 GPS 点/降档计数，提高起步首秒坐标与速度精度
                                self.restoreFullPower()
                            }
                        } else {
                            self.launchAccelFrames = 0
                            // 【v2.18.59】轻柔给油（0.05~0.18g）也保持运动标记，供 GPS 辅助解冻判断
                            self.imuMoving = horizontal > 0.05
                        }
                    } else {
                        // 运动中：持续无加速度则清标记（配合 GPS 速度判定）
                        self.imuMoving = horizontal > 0.05
                    }
                }
            }

            // 真北参考系下 heading∈[0,360]；负数/NaN/inf 表示无效（磁力计未校准）
            let h = motion.heading
            guard h >= 0, h < 360, h.isFinite else { return }
            self.motionHeadingActive = true   // 融合源可用，禁用裸磁力计，避免干扰跳变
            self.applyHeading(h)
        }
    }

    /// 【v2.18.62】连续自适应噪声地板：消除旧版 15km/h 处「1.2m→8m」阶跃，
    /// 速度 10→55km/h 平滑过渡；低速收紧保里程，高速按精度放大抗漂移。
    /// 里程累计与位移算速共用本函数，保证两者口径一致。
    private func adaptiveNoiseFloor(accuracy: Double, speedKmh: Double) -> Double {
        let ha = accuracy.isFinite ? max(0, accuracy) : 50
        let s = min(1.0, max(0.0, (speedKmh - 10.0) / 45.0))
        let coeff = 0.03 + 0.17 * s
        let cap = 1.2 + 6.8 * s
        return min(cap, max(0.45, ha * coeff))
    }

    /// 【v2.18.62】标记进入弱信号/隧道补偿，供速度衰减与恢复衔接使用（主线程调用）
    private func markCompensation(now: TimeInterval, speed: Double) {
        if compensatingSince == 0 {
            compensatingSince = now
            compensationBaseSpeedKmh = speed
            compensationCount += 1
            isCompensating = true
        }
        lastCompensationSeconds = max(lastCompensationSeconds, now - compensatingSince)
    }

    /// 上次定位到现在的位移（公里），用于累计里程
    /// 【v2.18.15】加噪声地板：静止时 GPS 每点 0.2~0.5m 漂移不再虚增里程
    func consumeDeltaKm(current: CLLocation) -> Double {
        defer { lastLocation = current }
        guard let prev = lastLocation else { return 0 }
        let dist = current.distance(from: prev)
        let dt = current.timestamp.timeIntervalSince(prev.timestamp)
        let vKmh = current.speed >= 0 ? current.speed * 3.6 : 0
        let noiseFloor = adaptiveNoiseFloor(accuracy: current.horizontalAccuracy, speedKmh: vKmh)

        // 【v2.18.20 优化④】隧道/丢星补偿：GPS 丢失 >5s 时系统旧逻辑直接丢弃，
        // 长隧道十几秒会少算里程。这里改用速度积分补：用丢星前后的平均速度 × 时长估算。
        // 【v2.18.59】延长到 120s（长隧道不再整段丢失），且出口仍丢星(v1<0)时按最后速度
        // 0.88 衰减估算；静止时不补（防停车后丢星把旧速度当里程）。
        // 【v2.18.61】弱信号段可能已按末速补过里程，用 compensatedUntil 对齐起点，
        // 保证「弱信号→恢复」整个过程只补一次，既不重复也不留空档。
        if dt > 5.0 {
            if !self.isStationary, lastValidSpeedKmh > 15 {
                markCompensation(now: current.timestamp.timeIntervalSince1970, speed: lastValidSpeedKmh)
            }
            let start = max(prev.timestamp.timeIntervalSince1970, compensatedUntil)
            let gap = current.timestamp.timeIntervalSince1970 - start
            let v0 = lastValidSpeedKmh
            let v1 = current.speed >= 0 ? current.speed * 3.6 : -1
            if !self.isStationary, gap > 5.0, gap <= 120.0, v0 > 15 {
                let avgKmh = v1 > 15 ? (v0 + v1) / 2.0 : v0 * 0.88
                compensatedUntil = current.timestamp.timeIntervalSince1970
                return min(avgKmh * gap / 3600.0, 3.0)  // 单段封顶 3km，防异常虚增
            }
            compensatedUntil = max(compensatedUntil, current.timestamp.timeIntervalSince1970)
            return 0
        }

        // 位移低于噪声地板（随精度放大）视为 0；时间跨度异常（>5s 已上面处理）丢弃，
        // 避免重新定位后把两次之间的直线距离错误累加。
        guard dt > 0, dt <= 5.0, dist > noiseFloor else { return 0 }
        return (dist - noiseFloor) / 1000.0
    }

    /// 【v2.18.61】精度 >=150m 的丢星点：不用它更新坐标/车速，但对长隧道/高架下的
    /// 连续弱信号段按末速做有限积分补里程，避免恢复定位后整段里程消失。
    /// 全部在主线程执行，与 consumeDeltaKm 共用 compensatedUntil，杜绝重复补偿。
    private func compensateWeakSignal(_ loc: CLLocation) {
        let now = loc.timestamp.timeIntervalSince1970
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            let fallback = self.lastLocation?.timestamp.timeIntervalSince1970 ?? now
            let start = max(fallback, self.compensatedUntil)
            let gap = now - start
            guard gap > 0 else { return }
            if !self.isStationary, self.lastValidSpeedKmh > 15 {
                self.markCompensation(now: now, speed: self.lastValidSpeedKmh)
                let decayed = max(0, self.compensationBaseSpeedKmh - max(0, now - self.compensatingSince) * 2.0)
                self.smoothed = min(self.smoothed, decayed)
            }
            if gap > 5.0, gap <= 120.0, !self.isStationary, self.lastValidSpeedKmh > 15 {
                let comp = min(self.lastValidSpeedKmh * 0.88 * gap / 3600.0, 3.0)
                self.compensatedUntil = now
                self.pendingDeltaKm += comp
                let pubNow = Date().timeIntervalSinceReferenceDate
                let elapsed = self.lastPublishTime > 0 ? pubNow - self.lastPublishTime : 0
                self.lastPublishTime = pubNow
                let batch = self.pendingDeltaKm
                self.pendingDeltaKm = 0
                MotionStats.shared.ingest(speedKmh: self.lastValidSpeedKmh, deltaKm: batch,
                                          elapsed: min(gap, 120))
            } else {
                self.compensatedUntil = max(self.compensatedUntil, now)
            }
        }
    }

    /// 【v2.18.25 省电】低功耗档开关状态（防止每帧重复设置）
    private var lowPowerActive = false
    /// 静止后进入低功耗的延迟计数：需连续静止约 20 秒（GPS 约 1Hz）才降档，
    /// 避免红灯短暂停车反复切换精度造成首次起步定位慢。
    private var stationaryTicks = 0

    /// 【v2.18.25 省电】根据静止状态切换定位功耗档。
    /// 静止持续 ~20s → 降 desiredAccuracy + 停 heading；移动/解冻 → 立即恢复全速。
    /// 不动 location updates、不动 deviceMotion（起步解冻）、不动速度/静止判定逻辑。
    private func applyPowerMode(isStationary stationary: Bool) {
        guard AppSettings.shared.lowPowerWhenStill else {
            // 开关关闭：确保在全速档
            if lowPowerActive { restoreFullPower() }
            stationaryTicks = 0
            return
        }
        if stationary {
            stationaryTicks += 1
            if stationaryTicks >= 20 && !lowPowerActive {
                lowPowerActive = true
                manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
                manager.stopUpdatingHeading()
            }
        } else {
            stationaryTicks = 0
            if lowPowerActive { restoreFullPower() }
        }
    }

    /// 恢复全速档（解冻/开关关闭时调用）。可从任意线程调用，统一切主线程操作 manager。
    private func restoreFullPower() {
        lowPowerActive = false
        stationaryTicks = 0
        let apply = { [weak self] in
            guard let self = self else { return }
            self.manager.desiredAccuracy = self.fullAccuracy
            if CLLocationManager.headingAvailable() { self.manager.startUpdatingHeading() }
        }
        if Thread.isMainThread { apply() } else { DispatchQueue.main.async(execute: apply) }
    }

    /// 【v2.18.58】设置页切换「旧系统流畅模式」后即时生效：更新定位精度与 CoreMotion 采样率，
    /// 不必重启 App；若正处于静止低功耗降档，则保持降档不动，等解冻再恢复全速。
    func refreshPerformanceMode() {
        let apply = { [weak self] in
            guard let self = self else { return }
            if !self.lowPowerActive {
                self.manager.desiredAccuracy = self.fullAccuracy
            }
            self.motionManager.deviceMotionUpdateInterval = AppSettings.shared.smoothPerformanceEnabled
                ? 1.0 / 15.0 : 1.0 / 20.0
            Diagnostics.shared.write("perf: smooth=\(AppSettings.shared.smoothPerformanceEnabled) accuracy=\(self.manager.desiredAccuracy) motionHz=\(1.0 / self.motionManager.deviceMotionUpdateInterval)")
        }
        if Thread.isMainThread { apply() } else { DispatchQueue.main.async(execute: apply) }
    }

    /// 【v2.18.25】更新 GPS 信号等级。轻度 EMA 平滑 + 升档需连续 2 帧，避免临界抖动频繁切换。
    private var signalAccuracyEMA: Double = 99
    private var signalGoodFrames: Int = 0
    private func updateSignalLevel(accuracy: Double, fix: Bool) {
        if self.denied {
            if self.signalLevel != .denied { self.signalLevel = .denied }
            return
        }
        guard fix, accuracy >= 0 else {
            self.signalGoodFrames = 0
            if self.signalLevel != .none { self.signalLevel = .none }
            return
        }
        // EMA 抹平单点精度跳变
        if signalAccuracyEMA >= 99 { signalAccuracyEMA = accuracy }
        else { signalAccuracyEMA = signalAccuracyEMA * 0.7 + accuracy * 0.3 }

        // 升档（变好）需连续 2 帧稳定，降档（变差）立即生效——保守提示
        let raw: GPSSignalLevel
        if signalAccuracyEMA < 20 { raw = .good }
        else if signalAccuracyEMA < 50 { raw = .fair }
        else { raw = .weak }

        let order: [GPSSignalLevel] = [.none, .weak, .fair, .good]
        let rawIdx = order.firstIndex(of: raw) ?? 0
        let curIdx = order.firstIndex(of: self.signalLevel) ?? 0
        if rawIdx > curIdx {
            signalGoodFrames += 1
            if signalGoodFrames >= 2 {
                self.signalLevel = raw
                signalGoodFrames = 0
            }
        } else {
            signalGoodFrames = 0
            if rawIdx != curIdx { self.signalLevel = raw }
        }
    }
}

extension LocationService: CLLocationManagerDelegate {

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        // 用最新点；一次回调里可能有多个缓存点，取最后（时间戳最新）的
        guard let loc = locations.max(by: { $0.timestamp < $1.timestamp }) else { return }
        // 精度过滤分级：精度越差越不可信。>150m 直接丢；>60m 只更新位置不更新速度，
        // 避免高楼/隧道里跳点把速度带飞，但定位仍保住。
        guard loc.horizontalAccuracy >= 0, loc.horizontalAccuracy < 150 else {
            // 精度 >150m 的点仍告诉界面"信号弱"，不用它更新坐标/车速；
            // 但长丢星段按末速补里程，恢复定位后不会整段漏计
            self.updateSignalLevel(accuracy: loc.horizontalAccuracy, fix: false)
            self.compensateWeakSignal(loc)
            return
        }
        // 【v2.18.57】速度源精度门槛 60→50m：50m 以上点位速度噪声大，
        // 只保位置更新与弱信号提示，不参与车速融合，减少高楼/隧道跳速。
        let accuracyOK = loc.horizontalAccuracy < 50
        self.updateSignalLevel(accuracy: loc.horizontalAccuracy, fix: true)

        // 系统速度：iOS 内部已用 Kalman 滤波，静止最稳、加速也跟手，作为首选速度源。
        // CLLocation.speed 在低速/高楼区常返回 -1，那时才用下面的位移算速兜底。
        let gpsSpeed: Double = loc.speed >= 0 ? loc.speed * 3.6 : -1

        // —— 位移算速（兜底）——
        // 【乱跑根因】静止时 GPS 每点有 0.2~0.5m 漂移，旧逻辑把每段 dist 全累加，
        // 2.5 秒窗口攒下 1~2m → 算出 1.8km/h，越过 1.2 死区，表盘就乱跳。
        // 修法：设「噪声地板」——单段位移小于 max(0.6m, 精度*0.25) 直接当作 0，
        // 漂移不再累加；窗口跨度要求 >=0.8s，避免短突发抖动。
        var derivedSpeed: Double = -1
        if let prev = speedSample {
            let dt = loc.timestamp.timeIntervalSince(prev.timestamp)
            if dt >= 0.2 && dt <= 3.0 {
                let dist = loc.distance(from: prev)
                let refSpeed = gpsSpeed >= 0 ? gpsSpeed : self.smoothed
                let noiseFloor = adaptiveNoiseFloor(accuracy: loc.horizontalAccuracy, speedKmh: refSpeed)
                let effectiveDist = dist > noiseFloor ? (dist - noiseFloor) : 0
                if accuracyOK {
                    speedWindow.append((loc.timestamp.timeIntervalSince1970, effectiveDist))
                    let cutoff = loc.timestamp.timeIntervalSince1970 - 2.5
                    speedWindow.removeAll { $0.t < cutoff }
                    if speedWindow.count >= 2 {
                        let totalD = speedWindow.reduce(0) { $0 + $1.d }
                        let span = speedWindow.last!.t - speedWindow.first!.t
                        if span >= 0.8 {
                            derivedSpeed = totalD / span * 3.6
                        }
                    }
                }
            }
        }
        // —— 【v2.18.23 静止检测二次重构】根治"定位一直偏移、每次偏移表盘跳速度" ——
        // v2.18.21 缺陷：进入静止用「瞬时系统速度 <3km/h」，而漂移时 Kalman 速度噪声
        // 常在 5~11km/h，低速计数被尖峰反复 -2 清零 → 永远进不了静止 → 每次跳点都显速度。
        // 新判据：看「位置是否原地抖动」而非瞬时速度——
        //   漂移：6 秒窗口内首尾净位移≈0、点在小范围来回抖；
        //   真实行驶：净位移持续增大、轨迹单向。用位置即可稳定区分，不受速度噪声污染。
        // 完全不读高德定位/速度，只用本机 CLLocation + IMU。
        let haNow = loc.horizontalAccuracy
        let nowT = loc.timestamp.timeIntervalSince1970
        posWindow.append((nowT, loc))
        posWindow.removeAll { nowT - $0.t > 6.0 }

        // 窗口首尾净位移 + 最大离散度
        let posNet = posWindow.first.map { loc.distance(from: $0.loc) } ?? 0
        let posSpread = posWindow.reduce(0.0) { m, p in max(m, loc.distance(from: p.loc)) }
        // 原地位移上限：随精度放大（差精度漂移幅度更大），好精度 8m、最多 26m。
        // 真实行驶 6 秒即使 5km/h 也有 8m+ 单向位移，不会被误判为原地。
        let posStillLimit = min(26.0, max(8.0, haNow * 0.45))
        // 窗口需攒够 ~2.5 秒、至少 3 个点才可信，避免刚启动误判。
        let posStill = posWindow.count >= 3
            && (nowT - (posWindow.first?.t ?? nowT)) >= 2.5
            && posNet < posStillLimit
            && posSpread < posStillLimit * 1.6

        let netDist = loc.distance(from: stationaryAnchor ?? loc)
        // 解冻门槛加严：净位移明显超出 + 系统速度持续偏高，防漂移尖峰误解冻。
        // 真起步由 IMU 提前解冻，这里慢一点无妨。
        let moveDist = max(20.0, haNow * 0.75)

        if isStationary {
            // 静止中：锚点固定不跟随漂移。只有净位移持续变大且系统速度持续偏高才解冻。
            // 【v2.18.59】完成解冻时清掉旧的 lastValidSpeedKmh，避免静止后丢星误补里程
            // 【v2.18.59】IMU 辅助解冻：IMU 也感知到水平加速度（轻柔给油）时，放宽到
            // 0.6 倍净位移 + 4km/h 且 3 帧确认，让地下车库/高架下起步更跟得上；
            // 静止漂移时 imuMoving=false，不会误解冻。
            let normalMove = netDist > moveDist && gpsSpeed > 8.0
            let imuAssist = imuMoving && netDist > moveDist * 0.6 && gpsSpeed > 4.0
            if normalMove || imuAssist {
                moveConfirm += 1
                let need = (imuAssist && !normalMove) ? 3 : 5
                if moveConfirm >= need {
                    isStationary = false
                    moveConfirm = 0
                    stillCounter = 0
                    stationaryAnchor = loc
                    speedWindow.removeAll()
                    lastValidSpeedKmh = 0
                }
            } else {
                moveConfirm = max(0, moveConfirm - 1)
            }
        } else {
            // 运动中：用「位置原地」累计，而非瞬时速度。偶发跳点只衰减 1、不清零。
            if posStill {
                stillCounter += 1
            } else {
                stillCounter = max(0, stillCounter - 1)
            }
            if stillCounter >= 5 {
                isStationary = true
                stillCounter = 0
                moveConfirm = 0
                stationaryAnchor = loc   // 锁定净位移基准，静止期间不再跟随漂移
                speedWindow.removeAll()
                lastValidSpeedKmh = 0    // 【v2.18.59】静止即清，防止旧速度被隧道补偿误用
                imuMoving = false        // 【v2.18.59】静止时清 IMU 运动标记，起步后再由回调更新
            }
        }

        speedSample = loc

        // 【v2.18.25 省电】静止判定完成后，按需切换低功耗/全速档。
        // 关键：绝不停止 location updates（否则没有回调无法解冻，速度永久冻结）；
        // 只降 desiredAccuracy、停 heading（静止不需要罗盘高频），保留 deviceMotion
        // （起步 IMU 解冻）与气压计回调（极省电）。解冻立即恢复全速，不影响精准度。
        self.applyPowerMode(isStationary: self.isStationary)

        DispatchQueue.main.async {
            // 【v2.18.62】补偿期间遇到精度不足的点：速度按 2km/h/s 缓慢衰减，避免长时间冻结旧速
            if self.compensatingSince > 0 && !accuracyOK {
                let gap = max(0, loc.timestamp.timeIntervalSince1970 - self.compensatingSince)
                let decayed = max(0, self.compensationBaseSpeedKmh - gap * 2.0)
                self.smoothed = self.isStationary ? 0 : min(self.smoothed, decayed)
            }
            // 【v2.18.15】精度 EMA 平滑：精度好时跟得快、差时稳住，避免数字狂跳
            let ha = loc.horizontalAccuracy
            if !self.accuracyInit {
                self.smoothedAccuracy = ha
                self.accuracyInit = true
            } else {
                let a = ha < self.smoothedAccuracy ? 0.4 : 0.15  // 变好快速反映，变差缓慢跟随
                self.smoothedAccuracy = self.smoothedAccuracy * (1 - a) + ha * a
            }
            // 【v2.18.20 优化②】海拔融合：
            //  - 气压计就绪：GPS 绝对高度只慢速校正气压计基准（抵消天气漂移），
            //    海拔值由气压计回调写入（相对变化快、无 GPS 垂直噪声）。
            //  - 气压计不可用：回退到原来的纯 GPS EMA 低通。
            if loc.verticalAccuracy >= 0 {
                if !self.altitudeInit {
                    self.smoothedAltitude = loc.altitude
                    self.altitudeInit = true
                } else {
                    let va = loc.verticalAccuracy
                    let a = va < 5 ? 0.25 : (va < 15 ? 0.15 : 0.08)  // 垂直精度越好跟得越快
                    self.smoothedAltitude = self.smoothedAltitude * (1 - a) + loc.altitude * a
                }
                if self.baroReady {
                    // 慢速把气压计基准拉向 GPS 绝对高度（0.05 系数，避免 GPS 噪声带飞）
                    self.baroBaseAltitude = self.baroBaseAltitude * 0.95 + self.smoothedAltitude * 0.05
                } else {
                    self.pendingAltitude = self.smoothedAltitude
                }
            }

            // 【实时准确】优先用系统 Kalman 速度；系统速度不可用（-1）才用位移算速兜底。
            // 【v2.18.15】速度源权重按精度动态分配：精度越好越信系统 Kalman（稳态准），
            // 精度变差时逐步提高位移算速占比（位移受单点云污染更小），两者互补更稳。
            var kmh: Double
            if gpsSpeed >= 0, accuracyOK {
                if derivedSpeed >= 0 {
                    // 【v2.18.20 优化①】速度源权重优先用 speedAccuracy（速度专用精度，m/s）：
                    // 它直接反映速度不确定度，比水平位置精度 ha 更贴合"该信哪个速度源"。
                    // speedAccuracy 越小越可信 → 越信系统 Kalman；越大 → 越信位移算速。
                    // iOS 15.4+ 才有该字段（本项目最低 iOS15，需 available 判断），
                    // 老系统回退到原来的 ha 方案。
                    let trust: Double
                    if #available(iOS 15.4, *), loc.speedAccuracy >= 0 {
                        let sa = loc.speedAccuracy
                        // sa 0.3m/s→0.92，sa 2m/s→0.62，sa 4m/s→0.40
                        trust = max(0.35, min(0.92, 0.98 - sa * 0.15))
                    } else {
                        trust = max(0.55, min(0.90, 0.95 - ha / 120.0))
                    }
                    kmh = gpsSpeed * trust + derivedSpeed * (1 - trust)
                } else {
                    kmh = gpsSpeed
                }
            } else if derivedSpeed >= 0 {
                kmh = derivedSpeed
            } else if gpsSpeed >= 0 {
                kmh = gpsSpeed
            } else {
                kmh = self.smoothed                 // 精度差且无有效速度：保持上一值，不乱跳
            }
            // 【v2.18.23 第二道保险】差精度放大死区 + 位置静止归零。
            // 漂移速度的幅度随 GPS 精度放大：精度越差，死区越大。
            // 旧上限仅 6km/h，挡不住 Fair 精度下 8~11km/h 的漂移尖峰；放大到 11。
            let deadZone = min(11.0, 2.0 + ha * 0.13)
            if kmh < deadZone { kmh = 0 }
            // 位置窗口判定"原地抖动"但还没进静止锁（计数未攒够）时，低速段直接归零——
            // 这样刚停下、静止锁尚未建立的 2~3 秒内，漂移尖峰也不会显示成速度。
            if posStill, kmh < 13.0 { kmh = 0 }
            // 低速段（<12km/h）若位移算速也证实"几乎没动"，说明是原地漂移，强制归零。
            // derivedSpeed<0 表示窗口数据不足（如刚起步），此时不误杀，交给静止锁处理。
            if kmh > 0, kmh < 12.0, derivedSpeed >= 0, derivedSpeed < 1.5 {
                kmh = 0
            }
            // 【v2.1.0】判定静止时无条件归零——即使系统 speed 有残余噪声也不显示
            if self.isStationary { kmh = 0 }
            if kmh > 260 { kmh = 260 }               // 异常跳点封顶

            // 【v2.18.62】定位衔接：弱信号/隧道补偿期间速度按 2km/h/s 缓慢衰减，
            // 不再长时间冻结旧速；GPS 恢复时以衰减后的补偿速度为起点、收紧首帧跳变，
            // 2~3 秒内平滑追上实测速度，消除出隧道/高架下瞬间跳速。
            let spdT = loc.timestamp.timeIntervalSince1970
            var recovering = false
            if self.compensatingSince > 0 {
                let gap = max(0, spdT - self.compensatingSince)
                let decayed = max(0, self.compensationBaseSpeedKmh - gap * 2.0)
                if self.isStationary || kmh == 0 {
                    self.smoothed = 0
                } else {
                    self.smoothed = min(self.smoothed, decayed)
                }
                recovering = gap <= 10.0
                self.compensatingSince = 0
                self.compensationBaseSpeedKmh = 0
                self.isCompensating = false
            }
            // 【v2.18.57】跳变抑制放宽：原上限 12km/h/s 会误伤大马力车真实急加速
            // （0-100km/h 约 3s ≈ 33km/h/s），提到 20km/h/s；减速 28km/h/s 仍留足急刹余量。
            // 恢复首帧额外收紧并以固定 dt=0.4 计算，避免补偿数十秒后跳过抑制猛跳。
            if !self.isStationary, kmh > 0, self.smoothed > 0, self.lastSpeedTick > 0 {
                let rawDt = spdT - self.lastSpeedTick
                let dt = recovering ? 0.4 : rawDt
                if dt > 0 && dt < 2.0 {
                    let riseCap = (recovering ? 14.0 : 20.0) * dt + 4.0
                    let fallCap = (recovering ? 18.0 : 28.0) * dt + (recovering ? 4.0 : 6.0)
                    if kmh > self.smoothed + riseCap { kmh = self.smoothed + riseCap }
                    if kmh < self.smoothed - fallCap { kmh = max(0, self.smoothed - fallCap) }
                }
            }
            self.lastSpeedTick = spdT
            // 【v2.18.20 优化④】记录最近一次有效速度，供隧道丢星段做速度积分补里程
            if !self.isStationary, kmh > 15 {
                self.lastValidSpeedKmh = kmh
            }

            // 【v2.18.56】自适应指数平滑：静止立即归零；低速段（<25km/h）启停更跟手，
            // 高速段保持平稳抑制颠簸抖动，兼顾"跟脚"与"不跳数"。
            if kmh == 0 {
                self.smoothed = 0
            } else if self.smoothed == 0 {
                self.smoothed = kmh
            } else {
                let w: Double
                if kmh > self.smoothed {
                    w = kmh < 25 ? 0.92 : 0.82
                } else {
                    w = kmh < 25 ? 0.80 : 0.60
                }
                self.smoothed = self.smoothed * (1 - w) + kmh * w
            }

            // 【v2.18.5】速度校准在源头生效（作用在平滑后的值上）：
            // 表盘/顶部状态栏/超速提醒/行程统计/地图全部读取同一个校准后速度，保持一致。
            // 用户可调倍率+偏移补偿 GPS 地速与车机轮速的系统性偏差；未开启时原样透传。
            let displaySpeed = AppSettings.shared.calibratedSpeed(self.smoothed)

            // 里程逐点累加：consumeDeltaKm 内含 defer{lastLocation=current}，
            // 绝不能随 UI 节流跳过，否则跨点位移/隧道补偿/行程里程都会失真。
            let delta = self.consumeDeltaKm(current: loc)
            self.pendingDeltaKm += delta
            // 道路名反查（服务内部每 50m 一次），供仪表内车道级显示
            RoadService.shared.update(loc)

            // 【v2.18.52 旧系统流畅】只节流「UI 发布」：GPS 每秒 10~20 点，每点连续写
            // 8+ 个 @Published 会触发整棵 SwiftUI 视图树重算，是旧设备卡顿主因。
            // 限到 ~11Hz（流畅模式 ~7Hz）；速度突变≥3 / 静止翻转 / 首次 fix 立即放行。
            // 里程/统计在上面已逐点处理，节流绝不影响数据准确性。
            let pubNow = Date().timeIntervalSinceReferenceDate
            // 【v2.18.59】距上次发布的真实间隔（含被节流合并的时段），供 MotionStats 精确累计移动时长
            let publishElapsed = self.lastPublishTime > 0 ? pubNow - self.lastPublishTime : 0
            // 【v2.18.56】提速响应：标准档 ~12.5Hz、流畅档 ~8Hz；速度变化 ≥1.5km/h 立即放行，
            // 让急加速/急刹首帧更快上屏，稳态抖动仍被节流压制。
            let minGap: TimeInterval = AppSettings.shared.smoothPerformanceEnabled ? 0.12 : 0.08
            let bigJump = abs(displaySpeed - self.lastPublishedSpeed) >= 1.5
            let stateFlip = self.isStationary != self.lastPublishedStill
            guard !self.hasFix || (pubNow - self.lastPublishTime) >= minGap || bigJump || stateFlip else {
                return
            }
            self.lastPublishTime = pubNow
            self.lastPublishedSpeed = displaySpeed
            self.lastPublishedStill = self.isStationary

            self.hasFix = true
            self.accuracy = self.smoothedAccuracy
            self.latitude = loc.coordinate.latitude
            self.longitude = loc.coordinate.longitude
            if !self.baroReady { self.altitude = self.pendingAltitude }
            self.rawSpeedKmh = kmh
            self.speedKmh = displaySpeed
            self.uncalibratedSpeedKmh = self.smoothed

            // 把节流期间累计的里程一次性喂给统计（含 moving/maxSpeed/时长判定）
            let batchDelta = self.pendingDeltaKm
            self.pendingDeltaKm = 0
            MotionStats.shared.ingest(speedKmh: displaySpeed, deltaKm: batchDelta, elapsed: publishElapsed)
            // 【v2.18.71】纯仪表加速计时（0–100 / 0–60）与峰值 G：只读旁路，不参与任何测速/里程判定
            PerformanceService.shared.ingest(speedKmh: displaySpeed, gForce: MotionStats.shared.gForce)
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        // 【v2.11.7】CoreMotion 融合航向为主源：系统已用陀螺仪+加速度计+磁力计校准，
        // 稳且跟手。裸磁力计在车内金属干扰下会突然跳变，融合源就绪后直接忽略，
        // 避免箭头乱跳。仅在 CoreMotion 不可用（老设备/未授权）时才用裸磁力计兜底。
        guard !motionHeadingActive else { return }
        // 兜底仍放宽过滤：不再因 accuracy>40 一票否决导致箭头卡死不转。
        let raw = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        guard raw >= 0, raw.isFinite else { return }
        self.applyHeading(raw)
    }

    /// 【v2.11.7】统一航向平滑：
    /// - 环形差值处理 359°→1° 跨零
    /// - 自适应系数：转得快（diff 大）跟手，微抖（diff 小）强抑制，彻底消除滞后与抖动
    /// - 主更新源是 CoreMotion(30Hz)，didUpdateHeading 作为补充，天然去重
    private func applyHeading(_ raw: Double) {
        // didUpdateHeading 可能来自后台线程，@Published 必须在主线程更新
        if !Thread.isMainThread {
            DispatchQueue.main.async { self.applyHeading(raw) }
            return
        }
        var target = raw.truncatingRemainder(dividingBy: 360)
        if target < 0 { target += 360 }

        var diff = target - self.lastHeading
        if diff > 180 { diff -= 360 }
        if diff < -180 { diff += 360 }

        // 【v2.18.52 旧系统流畅】合并高频航向发布：~15Hz（流畅模式 ~10Hz），
        // 转角 ≥8° 立即放行保证转向跟手
        let nowT = Date().timeIntervalSince1970
        let minGap: TimeInterval = AppSettings.shared.smoothPerformanceEnabled ? 0.10 : 0.065
        if abs(diff) < 8.0, (nowT - self.lastHeadingPublish) < minGap { return }
        self.lastHeadingPublish = nowT

        let a: Double
        switch abs(diff) {
        case 25...:  a = 0.95   // 大幅转向：几乎立即跟手
        case 6..<25: a = 0.75   // 中幅：快速跟随
        case 1..<6:  a = 0.45   // 微调：适度平滑
        default:     a = 0.25   // 静止抖动：强抑制，不乱转
        }

        let smoothed = self.lastHeading + diff * a
        self.lastHeading = (smoothed + 360).truncatingRemainder(dividingBy: 360)
        // 【v2.18.56】亚 0.06° 微调不可见，跳过 @Published 写入减轻地图重绘压力
        if abs(diff) >= 0.06 { self.heading = self.lastHeading }
        self.lastHeadingUpdate = Date().timeIntervalSince1970
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        DispatchQueue.main.async {
            switch status {
            case .authorizedWhenInUse, .authorizedAlways:
                self.authorized = true
                self.denied = false
                // 【v2.18.61】只在服务已启动时随授权变化重启，避免 stop 后被系统回调复活
                guard self.isRunning else { return }
                manager.startUpdatingLocation()
                if CLLocationManager.headingAvailable() { manager.startUpdatingHeading() }
                self.startMotionHeading()
            case .denied, .restricted:
                self.authorized = false
                self.denied = true
                self.signalLevel = .denied
            default:
                self.authorized = false
                self.signalLevel = .none
            }
            // 精确位置开关变化不会改变 authorized，主动通知 UI 重算自检状态
            self.objectWillChange.send()
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // 忽略瞬时失败，定位会自动恢复
    }
}
