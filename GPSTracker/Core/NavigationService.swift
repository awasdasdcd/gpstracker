import Foundation
import Combine
import CoreLocation
import UIKit

/// 导航阶段
enum NaviPhase: Equatable {
    case idle
    case calculating
    case ready
    case navigating
    case failed
}

/// 真·驾车导航：高德算路 + 官方 AMapNaviDriveView 渲染。
///
/// 为什么用官方 DriveView：
/// 高德 iOS SDK **不对外暴露红绿灯倒计时数据**（delegate / DataRepresentable 里都没有），
/// 只在 AMapNaviDriveView 内部绘制。因此要让红绿灯倒计时、车道级指引、路口放大图
/// 一起出现，唯一可行方式就是把 DriveView 作为子视图承载。
///
/// 全程反射调用：SDK 缺失或版本差异时优雅降级，不影响仪表盘与地图。
final class NavigationService: NSObject, ObservableObject {

    static let shared = NavigationService()

    @Published var phase: NaviPhase = .idle
    @Published var results: [POIItem] = []
    @Published var errorText: String = ""
    @Published var routeDistance: Int = 0      // 米
    @Published var routeSeconds: Int = 0
    @Published var destName: String = ""
    @Published var trafficLightEnabled = false

    // MARK: 导航中实时数据（来自 updateNaviInfo / 车道回调）
    @Published var currentRoad: String = ""
    @Published var nextRoad: String = ""
    @Published var remainDistance: Int = 0      // 米
    @Published var remainSeconds: Int = 0
    @Published var remainLightCount: Int = 0    // 当前路径剩余红绿灯数
    @Published var laneBack: String = ""        // 例如 "1|0|0|4"
    @Published var laneSelect: String = ""      // 例如 "255|0|0|0"
    @Published var laneVisible = false
    @Published var laneKey: Int = 0             // 用于判断车道是否变化，避免无谓重绘

    private var manager: NSObject?
    private var driveView: NSObject?
    private var configured = false
    private var endCoord: CLLocationCoordinate2D?

    // MARK: - 配置

    func configure() {
        guard !configured else { return }
        configured = true

        guard AMapBridge.hasClass("AMapNaviDriveManager") else {
            errorText = "未加载高德导航 SDK"
            return
        }
        manager = AMapBridge.sharedInstance("AMapNaviDriveManager", selectors: ["sharedInstance"])
        guard let m = manager else {
            errorText = "导航管理器不可用"
            return
        }

        // 用 addEventListener 而不是 delegate，避免把 CruiseService 的代理顶掉。
        // 算路成功回调（driveManagerOnCalculateRouteSuccess:）已验证通过它正常收到。
        // didStartNavi 即使收不到也无妨：startNavi() 里会主动把 phase 切到 .navigating。
        AMapBridge.callInstanceObject(m, "addEventListener:", self)
        // 注册为"数据代表"，才能收到车道信息 / 导航信息 / 路况等实时数据
        AMapBridge.callInstanceObject(m, "addDataRepresentative:", self)
        AMapBridge.setProperty(m, "updateTrafficInfo", true)
        AMapBridge.setProperty(m, "allowsBackgroundLocationUpdates", false)

        // 【闪退修复】高德 iOS SDK 没有公开的 setIsOpenTrafficLight: 方法。
        // 之前反射调用它的 IMP，签名不匹配（参数个数/类型不符）会在真机上直接崩溃。
        // 红绿灯倒计时由官方 AMapNaviDriveView 在导航时自动绘制，不需要也不能手动开关。
        trafficLightEnabled = true

        // 【闪退修复】DriveView 不在进页面时创建，推迟到真正点击「开始导航」时再建，
        // 避免搜索页还没点导航就因裸创建 AMapNaviDriveView 崩溃。
        Diagnostics.shared.write("navi: configured sdk=\(AMapBridge.hasClass("AMapNaviDriveView"))")
    }

    private func prepareDriveView() {
        guard driveView == nil, let m = manager else { return }
        guard AMapBridge.hasClass("AMapNaviDriveView") else {
            Diagnostics.shared.write("navi: 缺少 AMapNaviDriveView（降级为纯算路）")
            return
        }
        let frame = UIScreen.main.bounds
        if let v = AMapBridge.makeView("AMapNaviDriveView", frame: frame) {
            driveView = v
            AMapBridge.callInstanceObject(m, "addDataRepresentative:", v)
            configureDriveViewUI(v)
            Diagnostics.shared.write("navi: DriveView 已创建并精简 UI")
        }
    }

    /// 精简高德导航视图的原生控件：本 App 用 SwiftUI 自绘了双表盘、车道条、HUD。
    /// 关掉与自定义层重复/遮挡的控件，避免"图标错乱"；保留路线/车标/电子眼/转向/红绿灯。
    private func configureDriveViewUI(_ v: NSObject) {
        // 只关掉与 SwiftUI 层重复的辅助控件；转向箭头/车道/电子眼/红绿灯/车标/路线全部保留，
        // 不用 showUIElements 总开关（那会把导航引导一起关掉）。
        AMapBridge.setProperty(v, "showCompass", false)        // 我们有底部方位尺
        AMapBridge.setProperty(v, "showScale", false)          // 比例尺可选，先关
        AMapBridge.setProperty(v, "showTrafficButton", false)  // 路况按钮
        AMapBridge.setProperty(v, "showMoreButton", false)     // 更多设置
        AMapBridge.setProperty(v, "showRefreshButton", false)  // 刷新
        AMapBridge.setProperty(v, "showBrowseRouteButton", false) // 浏览路线
        AMapBridge.setProperty(v, "mapShowTraffic", true)      // 路况直接上色到路线，不靠按钮

        // 【取消中间的灰色箭头框】高德原生的车道引导条(深灰圆角框 + 灰/青箭头)压在车标上，
        // 与底部 SwiftUI 自绘的 LaneGuideBar 重复、且挡住车标。关掉原生这条，
        // 车道引导仍由 SwiftUI 版在底部提供，不会丢失车道级功能。
        AMapBridge.setProperty(v, "showLaneInfoView", false)

        // 【3D 镜头 / 镜头拉低】高德导航视图锁车态俯仰角默认 30°(偏平)，
        // 调大让镜头更低、视角更倾斜立体，突出道路与建筑细节(cameraDegree 范围 0~45)。
        AMapBridge.setProperty(v, "cameraDegree", NSNumber(value: 42.0))
        applyInnerMap3D(v)
        // DriveView 刚创建时内部 MAMapView 可能还没挂上，延迟再补一次，确保 3D 建筑生效
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.applyInnerMap3D(v)
        }
        Diagnostics.shared.write("navi: DriveView UI精简 + 3D镜头(42) + 关原生车道条")
    }

    /// 递归找到 DriveView 内部嵌入的 MAMapView，打开 3D 建筑并同步俯仰角。
    /// SDK 未公开 mapView 属性，遍历 subviews 是安全做法；不要用 KVC value(forKey:"mapView")（键不存在会崩）。
    private func applyInnerMap3D(_ v: NSObject) {
        guard let view = v as? UIView, let inner = Self.findMapView(view) else { return }
        AMapBridge.setProperty(inner, "showsBuildings", true)
        AMapBridge.setProperty(inner, "cameraDegree", NSNumber(value: 42.0))
    }

    private static func findMapView(_ root: UIView) -> NSObject? {
        if let cls = NSClassFromString("MAMapView"), root.isKind(of: cls) { return root }
        for sub in root.subviews {
            if let found = findMapView(sub) { return found }
        }
        return nil
    }

    var driveViewObject: UIView? { driveView as? UIView }

    // MARK: - 搜索

    func search(keyword: String, near: CLLocationCoordinate2D?) {
        let kw = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !kw.isEmpty else { return }
        errorText = ""
        results = []
        TiandituSearch.search(keyword: kw, near: near) { [weak self] items in
            guard let self = self else { return }
            self.results = items
            if items.isEmpty {
                self.errorText = "没搜到「\(kw)」，换个关键词或靠近城区再试"
            }
        }
    }

    func clearResults() {
        results = []
        errorText = ""
    }

    // MARK: - 算路

    func calculateRoute(from: CLLocationCoordinate2D, to poi: POIItem) {
        configure()
        guard let m = manager else { return }
        // 算路阶段不需要 DriveView，不再在这里创建（推迟到 startNavi）

        destName = poi.name
        endCoord = poi.coordinate
        phase = .calculating
        errorText = ""

        guard let sp = AMapBridge.classDouble2("AMapNaviPoint",
                                               "locationWithLatitude:longitude:",
                                               from.latitude, from.longitude),
              let ep = AMapBridge.classDouble2("AMapNaviPoint",
                                               "locationWithLatitude:longitude:",
                                               endCoord!.latitude, endCoord!.longitude) else {
            phase = .failed
            errorText = "坐标构造失败（AMapNaviPoint 不可用）"
            return
        }

        // drivingStrategy 0 = 单路径默认
        let ok = AMapBridge.callInstanceMix(m,
                                            "calculateDriveRouteWithStartPoints:endPoints:wayPoints:drivingStrategy:",
                                            [sp] as NSArray, [ep] as NSArray, nil, 0)
        if !ok {
            phase = .failed
            errorText = "算路调用失败（接口名不匹配）"
        }
    }

    // MARK: - 导航开关

    func startNavi() {
        guard let m = manager else { return }
        // 到真正开始导航时才创建 DriveView，且用 try 保护，避免裸创建崩溃
        prepareDriveView()
        // 导航与巡航互斥：关掉电子狗巡航播报
        AMapBridge.setProperty(m, "detectedMode", 0)

        // 【闪退/无反应修复】高德 AMapNaviDriveManager 没有 startNavi: 方法（IPA 符号确认），
        // 官方启动实时导航的方法是无参 startGPSNavi。之前调 startNavi: 静默失败，
        // 导航根本没启动、didStartNavi 也不会回调，表现为「点了没反应」。
        let started = AMapBridge.callInstance(m, "startGPSNavi", [])
        Diagnostics.shared.write("navi: startGPSNavi call=\(started)")

        // 保险：不单纯依赖 didStartNavi 回调（delegate 可能被巡航占用/回调丢失），
        // 主动切到导航态，确保界面一定进入导航视图。高德若真失败会走 error 回调再回退。
        DispatchQueue.main.async { [weak self] in
            self?.phase = .navigating
        }
    }

    func stopNavi() {
        guard let m = manager else { return }
        AMapBridge.callInstance(m, "stopNavi", [])
        DispatchQueue.main.async { [weak self] in
            self?.phase = .ready
        }
    }

    func reset() {
        if phase == .navigating { stopNavi() }
        phase = .idle
        results = []
        errorText = ""
        destName = ""
        routeDistance = 0
        routeSeconds = 0
        endCoord = nil
    }

    // MARK: - 格式化

    var routeDistanceText: String {
        routeDistance >= 1000
            ? String(format: "%.1f 公里", Double(routeDistance) / 1000.0)
            : "\(routeDistance) 米"
    }

    var routeTimeText: String {
        let mins = max(1, routeSeconds / 60)
        if mins >= 60 {
            return "\(mins / 60) 小时 \(mins % 60) 分"
        }
        return "\(mins) 分钟"
    }

    /// 导航中的剩余距离
    var naviRemainText: String {
        if remainDistance >= 1000 {
            return String(format: "%.1f 公里", Double(remainDistance) / 1000.0)
        }
        return "\(max(0, remainDistance)) 米"
    }

    /// 导航中的剩余时间
    var naviTimeText: String {
        let mins = max(0, remainSeconds / 60)
        if mins >= 60 {
            return "\(mins / 60) 小时 \(mins % 60) 分"
        }
        return "\(mins) 分钟"
    }
}

// MARK: - 高德回调（选择器必须与 SDK 完全一致）

extension NavigationService {

    @objc func driveManagerOnCalculateRouteSuccess(_ dm: NSObject) {
        var dist = 0
        var secs = 0
        if let route = AMapBridge.getProperty(dm, "naviRoute") as? NSObject {
            dist = AMapBridge.intProperty(route, "routeLength")
                ?? AMapBridge.intProperty(route, "length") ?? 0
            secs = AMapBridge.intProperty(route, "routeTime")
                ?? AMapBridge.intProperty(route, "time") ?? 0
        }
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.routeDistance = dist
            self.routeSeconds = secs
            self.phase = .ready
            Diagnostics.shared.write("navi: route ok dist=\(dist) secs=\(secs)")
        }
    }

    @objc func driveManager(_ dm: NSObject, onCalculateRouteFailure error: NSError) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.phase = .failed
            self.errorText = "算路失败：\(error.localizedDescription)"
            Diagnostics.shared.write("navi: route fail \(error.code) \(error.localizedDescription)")
        }
    }

    @objc func driveManager(_ dm: NSObject, didStartNavi naviMode: Int) {
        DispatchQueue.main.async { [weak self] in
            self?.phase = .navigating
        }
    }

    @objc func driveManager(_ dm: NSObject, didStopNavi stopped: Bool) {
        // 【防自动消失】GPS 信号抖动/偏航重算时高德会短暂回调 stop，随后立即恢复。
        // 立即把 phase 打回 ready 会让导航画面"闪一下就没了"。延迟复查 naviMode：
        // 仍在导航(1=GPS/2=模拟)就保持；确实归 0 才回退。
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self = self, self.phase == .navigating else { return }
            let mode = AMapBridge.intProperty(dm, "naviMode") ?? 0
            if mode == 0 {
                self.phase = .ready
                Diagnostics.shared.write("navi: didStopNavi 确认停止 naviMode=0")
            } else {
                Diagnostics.shared.write("navi: didStopNavi 抖动忽略 naviMode=\(mode)")
            }
        }
    }

    @objc func driveManagerOnArrivedDestination(_ dm: NSObject) {
        DispatchQueue.main.async { [weak self] in
            self?.phase = .ready
        }
    }

    // MARK: - 实时导航数据（AMapNaviDriveDataRepresentable）

    /// 导航信息：当前道路 / 下条道路 / 剩余距离时间 / 剩余红绿灯数
    /// 注意：SDK 声明该参数 nullable，必须用可选类型接，否则传 nil 会崩
    @objc func driveManager(_ dm: NSObject, updateNaviInfo info: NSObject?) {
        guard let info = info else { return }
        let road = AMapBridge.stringProperty(info, "currentRoadName") ?? ""
        let next = AMapBridge.stringProperty(info, "nextRoadName") ?? ""
        let dist = AMapBridge.intProperty(info, "routeRemainDistance") ?? 0
        let secs = AMapBridge.intProperty(info, "routeRemainTime") ?? 0
        let lights = AMapBridge.intProperty(info, "routeRemainTrafficLightCount") ?? 0

        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            // 逐个比对，值没变就不赋值，避免每秒多次重绘把 DriveView 拖卡
            if self.currentRoad != road { self.currentRoad = road }
            if self.nextRoad != next { self.nextRoad = next }
            if self.remainDistance != dist { self.remainDistance = dist }
            if self.remainSeconds != secs { self.remainSeconds = secs }
            if self.remainLightCount != lights { self.remainLightCount = lights }
        }
    }

    /// 车道信息：laneBackInfo "1|0|0|4"，laneSelectInfo "255|0|0|0"
    @objc func driveManager(_ dm: NSObject, showLaneBackInfo back: String?, laneSelectInfo sel: String?) {
        guard let back = back, let sel = sel else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if self.laneBack != back || self.laneSelect != sel {
                self.laneBack = back
                self.laneSelect = sel
                self.laneKey &+= 1
            }
            if !self.laneVisible { self.laneVisible = true }
        }
    }

    @objc func driveManagerHideLaneInfo(_ dm: NSObject) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if self.laneVisible { self.laneVisible = false }
        }
    }
}
