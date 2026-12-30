import Foundation
import Combine

/// 应用配置（高德 Key 沿用原包里已内置的那个，Bundle ID 同为 luo.gpstracker 才有效）
enum AppConfig {
    static let amapKey = "fb1398e23ca6745174ba99df1f958b33"
    /// 天地图 key：仅用于「目的地关键字搜索」与坐标获取（不含红绿灯数据）
    static let tiandituKey = "f7cb41f77a011c2bd024e7074152a960"
    /// 【v2.18.61】直接读取实际构建版本，杜绝设置页显示过期版本号
    static var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "v\(v) (build \(b))"
    }
}

struct CameraAlert: Equatable {
    var distance: Int      // 米
    var title: String
}

/// 一条采集到的高德设施记录（设置页与诊断日志里可回看）
struct FacilityRecord: Identifiable, Equatable {
    var id: String { String(format: "%.2f-%d-%d", time.timeIntervalSinceReferenceDate, type, distance) }
    let time: Date
    let title: String
    let distance: Int
    let speedLimit: Int
    let type: Int
}

/// 高德智能巡航（电子狗）：只取数据做浮层，不渲染导航视图、不干扰地图。
/// 全部通过运行时反射调用，SDK 缺失时自动降级，不影响其它功能。
final class CruiseService: NSObject, ObservableObject {

    static let shared = CruiseService()

    @Published var sdkAvailable = false
    @Published var active = false
    @Published var statusText = "巡航未开启"
    @Published var lastError = ""
    @Published var speedLimit: Int?
    @Published var camera: CameraAlert?
    @Published var congestionText: String?
    @Published var cruiseKm: Double = 0
    @Published var cruiseMinutes: Int = 0
    /// 高德采集到的道路名（拿不到时由 RoadService 反查兜底）
    @Published var currentRoad: String = ""
    /// 车道建议（巡航模式通常不返回，有值时优先展示）
    @Published var laneText: String?
    /// 累计采集到的设施条数
    @Published var facilityCount: Int = 0
    /// 最近 30 条设施记录
    @Published var records: [FacilityRecord] = []

    /// 实时车速（由地图页注入），用于超速判断
    var currentSpeedKmh: Double = 0
    /// 是否超速（限速 +5 的容差）
    var isOverSpeed: Bool {
        guard let limit = effectiveSpeedLimit else { return false }
        return currentSpeedKmh > Double(limit) + 5
    }

    /// 【v2.18.60】生效限速：优先高德巡航识别到的限速；没有时回退到用户手动限速。
    /// 这样没有摄像头/巡航未开的普通路段也能按手动限速判断超速。
    var effectiveSpeedLimit: Int? {
        // 【v2.18.61】双重保险：除定时器清过期限速外，读取时再核一次时效
        if let l = speedLimit, l > 0,
           let t = lastLimitAt, Date().timeIntervalSince(t) <= 30 { return l }
        let s = AppSettings.shared
        if s.manualSpeedLimitEnabled, s.manualSpeedLimit > 0 { return s.manualSpeedLimit }
        return nil
    }

    private var manager: NSObject?
    private var configured = false
    private var clearTimer: Timer?
    /// 【v2.18.61】巡航限速最后更新时间与过期定时器：防止旧限速长期残留，手动兜底不生效
    private var lastLimitAt: Date?
    private var limitExpireTimer: Timer?

    // MARK: - 初始化

    /// 高德 SDK 的初始化顺序（顺序错了会静默失败）：
    /// 1. AMapServices.sharedServices.apiKey       —— 单例选择器是 sharedServices，不是 sharedInstance
    /// 2. AMapNaviManagerConfig.updatePrivacyShow / updatePrivacyAgree —— 实例方法，不在 AMapServices 上
    /// 3. AMapNaviDriveManager.sharedInstance + delegate
    func configureIfNeeded() {
        guard !configured else { return }
        configured = true

        guard AMapBridge.hasClass("AMapNaviDriveManager") else {
            sdkAvailable = false
            statusText = "未加载高德SDK"
            return
        }
        sdkAvailable = true

        // 1. Key（AMapServices 的单例叫 sharedServices）
        if let services = AMapBridge.sharedInstance("AMapServices", selectors: ["sharedServices", "sharedInstance"]) {
            AMapBridge.setProperty(services, "apiKey", AppConfig.amapKey)
            AMapBridge.setProperty(services, "enableHTTPS", true)
        } else {
            lastError = "AMapServices 不可用"
        }

        // 2. 隐私合规（AMapNaviManagerConfig 的实例方法）
        applyPrivacy()

        // 3. 巡航管理器
        manager = AMapBridge.sharedInstance("AMapNaviDriveManager", selectors: ["sharedInstance"])
        guard let m = manager else {
            statusText = "巡航初始化失败"
            lastError = "AMapNaviDriveManager 单例不可用"
            return
        }
        AMapBridge.setProperty(m, "delegate", self)
        AMapBridge.setProperty(m, "allowsBackgroundLocationUpdates", false)
        AMapBridge.setProperty(m, "pausesLocationUpdatesAutomatically", false)
        statusText = "巡航就绪"
    }

    /// 隐私合规：AMapNaviManagerConfig 没有单例时，用 alloc+init 拿实例；
    /// 再兜底 MAMapView / AMapServices 上的类方法（不同版本放在不同类上）。
    private func applyPrivacy() {
        var done = false

        for cls in ["AMapNaviManagerConfig", "AMapNaviCompositeUserConfig"] {
            if let cfg = AMapBridge.sharedInstance(cls, selectors: ["sharedInstance", "sharedServices"])
                ?? AMapBridge.makeInstance(cls) {
                let a = AMapBridge.callInstance(cfg, "updatePrivacyShow:privacyInfo:", [1, 1])
                let b = AMapBridge.callInstance(cfg, "updatePrivacyAgree:", [1])
                if a || b { done = true }
                if a && b { break }
            }
        }

        if !done {
            // 兜底：MAMapView 的类方法版本
            let a = AMapBridge.callClass("MAMapView", "updatePrivacyShow:privacyInfo:", [1, 1])
            let b = AMapBridge.callClass("MAMapView", "updatePrivacyAgree:", [1])
            if a || b { done = true }
        }
        if !done { lastError = "隐私合规接口未找到" }
    }

    // MARK: - 开关

    func start() {
        configureIfNeeded()
        guard let m = manager else { return }
        // 0=关闭 1=电子眼 2=特殊道路 3=两者都要
        let ok = AMapBridge.setProperty(m, "detectedMode", 3)
            || AMapBridge.setProperty(m, "detectedMode", 1)
        if ok {
            let mode = AMapBridge.intProperty(m, "detectedMode") ?? 0
            if mode != 0 {
                active = true
                statusText = "巡航中"
                lastError = ""
                scheduleClear()
            } else {
                statusText = "巡航未生效"
                lastError = "detectedMode 被重置为 0（通常是 Key 未绑定该 Bundle ID 或隐私未同意）"
            }
        } else {
            statusText = "无法开启巡航"
            lastError = lastError.isEmpty ? "detectedMode 设置失败" : lastError
        }
    }

    func stop() {
        guard let m = manager else { return }
        AMapBridge.setProperty(m, "detectedMode", 0)
        active = false
        statusText = "巡航已停止"
        speedLimit = nil
        camera = nil
        congestionText = nil
        laneText = nil
        clearTimer?.invalidate()
        limitExpireTimer?.invalidate()
        limitExpireTimer = nil
        lastLimitAt = nil
    }

    func toggle() {
        if active { stop() } else { start() }
    }

    private func scheduleClear() {
        clearTimer?.invalidate()
        clearTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: false) { [weak self] _ in
            guard let self = self else { return }
            if self.active { self.camera = nil }
        }
    }
}

// MARK: - 高德回调（选择器名必须与 SDK 完全一致）

extension CruiseService {

    @objc func driveManager(_ dm: NSObject, error: NSError) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            let desc = "\(error.domain)(\(error.code)) \(error.localizedDescription)"
            self.lastError = desc
            self.statusText = "巡航异常"
            self.active = false
        }
    }

    @objc func driveManager(_ dm: NSObject, updateTrafficFacilities facilities: [NSObject]) {
        DispatchQueue.main.async { [weak self] in
            self?.handleFacilities(facilities)
        }
    }

    @objc func driveManager(_ dm: NSObject, updateCruiseElecCameraInfos infos: [NSObject]) {
        DispatchQueue.main.async { [weak self] in
            self?.handleFacilities(infos)
        }
    }

    @objc func driveManager(_ dm: NSObject, updateCruiseInfo info: NSObject) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if let d = AMapBridge.doubleProperty(info, "distance") {
                self.cruiseKm = d / 1000.0
            }
            if let seconds = AMapBridge.doubleProperty(info, "duration") {
                self.cruiseMinutes = Int(seconds / 60)
            }
            if let limit = AMapBridge.intProperty(info, "speedLimit"), limit > 0, limit < 200 {
                self.setSpeedLimit(limit)
            }
        }
    }

    /// 【v2.18.61】写入限速并设 30 秒过期：巡航不再回调时清空，让手动限速兜底接管
    private func setSpeedLimit(_ limit: Int) {
        speedLimit = limit
        lastLimitAt = Date()
        limitExpireTimer?.invalidate()
        limitExpireTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: false) { [weak self] _ in
            guard let self = self, self.active else { return }
            self.speedLimit = nil
            self.lastLimitAt = nil
            Diagnostics.shared.write("cruise: 限速已过期清空，回退手动限速")
        }
    }

    @objc func driveManager(_ dm: NSObject, updateCruiseCongestionInfo info: NSObject) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            guard let level = AMapBridge.intProperty(info, "status")
                ?? AMapBridge.intProperty(info, "congestionStatus") else { return }
            switch level {
            case 0: self.congestionText = nil
            case 1: self.congestionText = "前方畅通"
            case 2: self.congestionText = "前方缓行"
            case 3: self.congestionText = "前方拥堵"
            case 4: self.congestionText = "前方严重拥堵"
            default: self.congestionText = nil
            }
        }
    }

    @objc func driveManager(_ dm: NSObject, updateNaviLocation location: NSObject) {
        // 地图仍用系统定位，这里只采集高德匹配到的道路信息
        var road = ""
        for key in ["roadName", "road", "streetName", "street"] {
            if let v = AMapBridge.getProperty(location, key) as? String, !v.isEmpty {
                road = v
                break
            }
        }
        if !road.isEmpty {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.currentRoad != road else { return }
                self.currentRoad = road
                Diagnostics.shared.write("amap: road=\(road)")
            }
        }
    }

    /// 车道级提示。巡航模式多数版本不回调，拿不到就保持 nil，UI 自动隐藏。
    @objc func driveManager(_ dm: NSObject, updateNaviLaneInfo laneInfo: NSObject) {
        var parts: [String] = []
        if let lanes = AMapBridge.getProperty(laneInfo, "lanes") as? [NSObject] {
            for lane in lanes {
                let text = (AMapBridge.getProperty(lane, "text") as? String)
                    ?? (AMapBridge.getProperty(lane, "laneText") as? String)
                    ?? ""
                guard !text.isEmpty else { continue }
                let recommended = (AMapBridge.intProperty(lane, "isRecommended") ?? 0) == 1
                parts.append(recommended ? "【\(text)】" : text)
            }
        }
        let joined = parts.joined(separator: " ")
        guard !joined.isEmpty else { return }
        DispatchQueue.main.async { [weak self] in self?.laneText = joined }
    }

    private func handleFacilities(_ list: [NSObject]) {
        guard let first = list.first else {
            camera = nil
            return
        }
        let distance = AMapBridge.intProperty(first, "distance") ?? 0
        let type = AMapBridge.intProperty(first, "type") ?? 0
        guard distance > 0 else { return }
        let limit = AMapBridge.intProperty(first, "speedLimit")
            ?? AMapBridge.intProperty(first, "limitSpeed") ?? 0
        camera = CameraAlert(distance: distance, title: Self.cameraName(type))

        // 采集明细：保留最近 30 条，并写入诊断日志
        facilityCount += list.count
        for f in list {
            let d = AMapBridge.intProperty(f, "distance") ?? 0
            let t = AMapBridge.intProperty(f, "type") ?? 0
            let sl = AMapBridge.intProperty(f, "speedLimit")
                ?? AMapBridge.intProperty(f, "limitSpeed") ?? 0
            let rec = FacilityRecord(time: Date(), title: Self.cameraName(t),
                                     distance: d, speedLimit: sl, type: t)
            records.insert(rec, at: 0)
            if records.count > 30 { records.removeLast() }
        }
        Diagnostics.shared.write("amap: facility=\(Self.cameraName(type)) dist=\(distance) limit=\(limit) total=\(facilityCount)")
        scheduleClear()
    }

    private static func cameraName(_ type: Int) -> String {
        switch type {
        case 1: return "测速拍照"
        case 2: return "闯红灯拍照"
        case 3: return "违章拍照"
        case 4: return "公交车道"
        case 5: return "应急车道"
        case 6: return "区间测速"
        default: return "电子眼"
        }
    }
}
