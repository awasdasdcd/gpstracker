import Foundation
import Combine

/// 应用配置（高德 Key 沿用原包里已内置的那个，Bundle ID 同为 luo.gpstracker 才有效）
enum AppConfig {
    static let amapKey = "fb1398e23ca6745174ba99df1f958b33"
    static let appVersion = "1.0.0"
}

struct CameraAlert: Equatable {
    var distance: Int      // 米
    var title: String
}

/// 高德智能巡航（电子狗）：只取数据做浮层，不渲染导航视图、不干扰地图。
/// 全部通过运行时反射调用，SDK 缺失时自动降级，不影响其它功能。
final class CruiseService: NSObject, ObservableObject {

    static let shared = CruiseService()

    @Published var sdkAvailable = false
    @Published var active = false
    @Published var statusText = "巡航未开启"
    @Published var speedLimit: Int?
    @Published var camera: CameraAlert?
    @Published var congestionText: String?
    @Published var cruiseKm: Double = 0
    @Published var cruiseMinutes: Int = 0

    private var manager: NSObject?
    private var configured = false
    private var clearTimer: Timer?

    // MARK: - 初始化

    func configureIfNeeded() {
        guard !configured else { return }
        configured = true

        // 高德合规接口（必须在 SDK 任何功能之前调用）
        AMapBridge.callClass("AMapServices", "updatePrivacyShow:privacyInfo:", [1, 1])
        AMapBridge.callClass("AMapServices", "updatePrivacyAgree:", [1])

        guard AMapBridge.hasClass("AMapNaviDriveManager") else {
            sdkAvailable = false
            statusText = "未加载高德SDK"
            return
        }
        sdkAvailable = true

        if let services = AMapBridge.sharedInstance("AMapServices") {
            AMapBridge.setProperty(services, "apiKey", AppConfig.amapKey)
            AMapBridge.setProperty(services, "enableHTTPS", true)
        }

        manager = AMapBridge.sharedInstance("AMapNaviDriveManager")
        if let m = manager {
            AMapBridge.setProperty(m, "delegate", self)
            AMapBridge.setProperty(m, "allowsBackgroundLocationUpdates", false)
            AMapBridge.setProperty(m, "pausesLocationUpdatesAutomatically", false)
            statusText = "就绪"
        } else {
            statusText = "巡航初始化失败"
        }
    }

    // MARK: - 开关

    func start() {
        configureIfNeeded()
        guard let m = manager else { return }
        // AMapNaviDetectedModeCamera = 1：巡航时推送电子眼
        if AMapBridge.setProperty(m, "detectedMode", 1) {
            active = true
            statusText = "巡航中"
            scheduleClear()
        } else {
            statusText = "无法开启巡航"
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
        clearTimer?.invalidate()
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
                self.speedLimit = limit
            }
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
        // 巡航车辆位置：地图使用系统定位，这里不重复处理
    }

    private func handleFacilities(_ list: [NSObject]) {
        guard let first = list.first else {
            camera = nil
            return
        }
        let distance = AMapBridge.intProperty(first, "distance") ?? 0
        let type = AMapBridge.intProperty(first, "type") ?? 0
        guard distance > 0 else { return }
        camera = CameraAlert(distance: distance, title: Self.cameraName(type))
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
